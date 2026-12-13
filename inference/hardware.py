"""Hardware probes and fit policy for the local two-model launcher."""
import ctypes
import json
import os
from pathlib import Path
import platform
import re
import subprocess
import uuid
from dataclasses import dataclass

GIB = 1 << 30
HERE = Path(__file__).resolve().parent
MODELS = json.loads((HERE / "model-assets.json").read_text(encoding="utf-8"))
RUNTIMES = json.loads((HERE / "runtime-assets.json").read_text(encoding="utf-8"))
TIERS = json.loads((HERE / "tiers.json").read_text(encoding="utf-8"))
VENDORS = {0x10de: "nvidia", 0x1002: "amd", 0x8086: "intel"}


@dataclass(frozen=True)
class GPU:
    vendor: str
    dedicated: int = 0
    shared: int = 0
    name: str = ""


@dataclass(frozen=True)
class Host:
    os: str
    arch: str
    ram: int
    gpus: tuple = ()

    @property
    def apple(self):
        return self.os == "darwin" and self.arch == "arm64"


def command(*args):
    try:
        result = subprocess.run(args, capture_output=True, text=True, timeout=5)
        return result.stdout if result.returncode == 0 else ""
    except (OSError, subprocess.TimeoutExpired):
        return ""


def integer(path):
    try:
        return int(path.read_text().strip(), 0)
    except (OSError, ValueError):
        return 0


def linux_gpus(root=Path("/sys/class/drm")):
    for card in sorted(root.glob("card*")):
        device = card / "device"
        vendor = VENDORS.get(integer(device / "vendor"))
        if not vendor or not re.fullmatch(r"card\d+", card.name):
            continue
        # Strix Halo's firmware VRAM carveout and its GTT limit are not additive.
        dedicated = integer(device / "mem_info_vram_total")
        gtt = integer(device / "mem_info_gtt_total")
        if vendor == "amd" and integer(device / "device") == 0x1586:
            yield GPU(vendor, shared=max(dedicated, gtt), name="Strix Halo")
        else:
            total = 0
            for tile in device.glob("tile*/gt*/mem_vram/physical_size_byte"):
                total += integer(tile)
            yield GPU(vendor, max(dedicated, total))


def vulkan_gpus(report):
    # vulkaninfo's device-local heaps provide sizes for drivers without sysfs VRAM.
    for block in re.split(r"(?m)^GPU\d+:\s*$", report)[1:]:
        vendor_id = re.search(r"vendorID\s*=\s*(0x[0-9a-fA-F]+)", block)
        if not vendor_id or (vendor := VENDORS.get(int(vendor_id[1], 16))) is None:
            continue
        if "PHYSICAL_DEVICE_TYPE_DISCRETE_GPU" in block:
            heaps = []
            memory = re.split(r"(?m)^[ \t]*memoryTypes:", block, maxsplit=1)[0]
            for heap in re.split(r"(?m)^[ \t]*memoryHeaps\[\d+\]:[^\n]*", memory)[1:]:
                size = re.search(r"(?m)^[ \t]*size[ \t]*=[ \t]*(\d+)", heap)
                if size and re.search(r"\bMEMORY_HEAP_DEVICE_LOCAL_BIT\b", heap):
                    heaps.append(int(size[1]))
            if heaps:
                yield GPU(vendor, max(heaps))


def windows_gpus():
    # DXGI adapter descriptions use SIZE_T (WMI AdapterRAM is only 32 bits).
    class Desc(ctypes.Structure):
        _fields_ = [("name", ctypes.c_wchar * 128), ("vendor", ctypes.c_uint),
                    ("device", ctypes.c_uint), ("subsys", ctypes.c_uint), ("rev", ctypes.c_uint),
                    ("vram", ctypes.c_size_t), ("system", ctypes.c_size_t), ("shared", ctypes.c_size_t),
                    ("luid", ctypes.c_longlong), ("flags", ctypes.c_uint)]

    pointer = ctypes.c_void_p
    hr = ctypes.c_long

    def call(obj, index, result, *parameters):
        table = ctypes.cast(obj, ctypes.POINTER(ctypes.POINTER(pointer)))[0]
        return ctypes.WINFUNCTYPE(result, pointer, *parameters)(table[index])

    factory = pointer()
    iid = ctypes.create_string_buffer(uuid.UUID("770aae78-f26f-4dba-a829-253c83d1b387").bytes_le)
    if ctypes.windll.dxgi.CreateDXGIFactory1(iid, ctypes.byref(factory)) != 0:
        return
    try:
        for index in range(32):
            adapter = pointer()
            if call(factory, 12, hr, ctypes.c_uint, ctypes.POINTER(pointer))(factory, index, ctypes.byref(adapter)) != 0:
                break
            try:
                info = Desc()
                if call(adapter, 10, hr, ctypes.POINTER(Desc))(adapter, ctypes.byref(info)) != 0:
                    continue
                vendor = VENDORS.get(info.vendor)
                if not vendor or info.flags & 2:
                    continue
                if vendor == "amd" and (info.device == 0x1586 or re.search(r"Radeon 80[56]0S", info.name, re.I)):
                    yield GPU(vendor, shared=max(info.vram, info.shared), name=info.name)
                else:
                    yield GPU(vendor, dedicated=info.vram, name=info.name)
            finally:
                call(adapter, 2, ctypes.c_ulong)(adapter)
    finally:
        call(factory, 2, ctypes.c_ulong)(factory)


def detect():
    system = platform.system().lower()
    machine = platform.machine().lower()
    arch = {"aarch64": "arm64", "amd64": "x64", "x86_64": "x64"}.get(machine, machine)
    if system == "darwin":
        arm = command("sysctl", "-n", "hw.optional.arm64").strip()
        total = command("sysctl", "-n", "hw.memsize").strip()
        return Host(system, "arm64" if arm == "1" else arch, int(total or 0))
    if system == "windows":
        memory = ctypes.c_ulonglong()
        ctypes.windll.kernel32.GetPhysicallyInstalledSystemMemory(ctypes.byref(memory))
        ram = memory.value * 1024
        gpus = list(windows_gpus())
    else:
        ram = os.sysconf("SC_PAGE_SIZE") * os.sysconf("SC_PHYS_PAGES")
        gpus = list(linux_gpus())
        if any(g.vendor != "nvidia" and not g.dedicated and not g.shared for g in gpus):
            gpus.extend(vulkan_gpus(command("vulkaninfo")))
    for v in command("nvidia-smi", "--query-gpu=memory.total", "--format=csv,noheader,nounits").splitlines():
        if v.strip().isdecimal():
            gpus.append(GPU("nvidia", int(v) << 20))
    return Host(system, arch, ram, tuple(gpus))


def accelerator(host):
    # Choose one placement budget; never add system and device RAM.
    dedicated = [g for g in host.gpus if g.dedicated >= 5 * GIB]
    if dedicated:
        return max(dedicated, key=lambda g: g.dedicated)
    return max((g for g in host.gpus if g.shared), key=lambda g: g.shared, default=None)


def backend_for(host, backend=None):
    gpu = accelerator(host)
    if host.apple:
        return "mlx"
    return backend or ("cuda" if gpu and gpu.vendor == "nvidia" else "vulkan" if gpu else "cpu")


def catalog(host, backend=None):
    gpu = accelerator(host)
    backend = backend_for(host, backend)
    group = ("apple" if host.apple else "cpu" if backend == "cpu" or not gpu else
             "gpu" if gpu.dedicated else "uma")
    rows = []
    recommendation = ""
    for key, (kind, minimum, base, rules, ctx, loom, workers, layers, title) in TIERS.items():
        if host.apple != (kind == "apple"):
            continue
        total = sum(size for model in (base, rules) for size, _ in MODELS[model]["files"].values())
        if kind == "apple" or kind == "cpu":
            limit = host.ram * (0.8 if kind == "apple" else 0.75)
        elif gpu and backend != "cpu":
            limit = min(host.ram * 0.75, gpu.shared) if gpu.shared else gpu.dedicated * 0.94
        else:
            limit = 0
        need = total * 1.12 + (ctx / 8192) * 1.5 * GIB
        fit = "too big" if need > limit else "tight" if need > limit * 0.9 else "fits"
        rows.append(dict(id=key, title=title, base=MODELS[base]["repo"], rules=MODELS[rules]["repo"],
                         download=total, need=round(need), available=int(limit), fit=fit))
        # Small vendor reporting differences (e.g. 7,936 MiB) shouldn't drop a tier.
        nominal = gpu.dedicated if group == "gpu" else host.ram
        if kind == group and nominal >= minimum * GIB * 0.97 and fit != "too big":
            recommendation = key
    if not recommendation:
        recommendation = "apple-8-qwen" if host.apple else "cpu"
    return dict(tiers=rows, recommended=recommendation, backend=backend)
