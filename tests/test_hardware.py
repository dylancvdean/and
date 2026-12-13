import hashlib
import io
import json
import os
from pathlib import Path
import sys
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import MagicMock, patch
import zipfile

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from inference.hardware import GIB, GPU, Host, MODELS, RUNTIMES, TIERS, catalog, vulkan_gpus
from inference.launcher import Controller, launch_options, launch_runtime, main
from inference.provision import fetch, runtime


class LauncherTest(unittest.TestCase):
    def test_launcher_option_prefixes_keep_argparse_behavior(self):
        _, args, forwarded = launch_options(["--creative", "--cach=/models", "--cach-other", "--", "--cach=/game"])
        self.assertEqual(args.cache, Path("/models"))
        self.assertEqual(forwarded, ["--creative", "--cach-other", "--cach=/game"])
        with patch("sys.stderr", new_callable=io.StringIO) as stderr:
            with self.assertRaises(SystemExit) as error:
                launch_options(["--l", "--creative"])
            self.assertEqual(error.exception.code, 2)
            self.assertIn("ambiguous option: --l", stderr.getvalue())

    def test_preserves_game_options_with_or_without_separator(self):
        game = ["--creative", '--story={"title":"A place"}', "--notes=private notes", "--strict",
                "--profile=north", "--live"]
        for separator in ([], ["--"]):
            _, args, forwarded = launch_options(["--tier", "cpu", *separator, *game])
            self.assertEqual(args.tier, "cpu")
            self.assertEqual(forwarded, game)
        _, _, forwarded = launch_options(["--host", "--", "--port=7135", "--backend=vulkan"])
        self.assertEqual(forwarded, ["--host", "--port=7135", "--backend=vulkan"])

    @patch("inference.launcher.detect", side_effect=OSError("hardware probing unavailable"))
    @patch("inference.launcher.Controller", side_effect=OSError("model setup unavailable"))
    @patch("inference.launcher.subprocess.call", return_value=0)
    def test_join_never_starts_model_setup(self, call, controller, detect):
        game = ["--join=127.0.0.1", "--profile=north"]
        for separator in ([], ["--"]):
            with patch.object(sys, "argv", ["launcher", "--godot", "fake-godot", "--tier", "gpu-48", *separator, *game]), \
                    patch.dict(os.environ, {"AND_MODEL_CONTROL": "old-manager"}):
                self.assertEqual(main(), 0)
            self.assertEqual(call.call_args.args[0][-3:], ["--", *game])
            self.assertNotIn("AND_MODEL_CONTROL", call.call_args.kwargs["env"])
        controller.assert_not_called()
        detect.assert_not_called()


class HardwareTest(unittest.TestCase):
    def test_vulkan_device_local_heaps_with_and_without_budget(self):
        report = """GPU0:
    vendorID = 0x1002
    deviceType = PHYSICAL_DEVICE_TYPE_DISCRETE_GPU
VkPhysicalDeviceMemoryProperties:
    memoryHeaps: count = 3
        memoryHeaps[0]:
            size   = 34359738368 (32.00 GiB)
            flags: count = 0
        memoryHeaps[1]:
            size   = 12884901888 (12.00 GiB)
            budget = 10737418240 (10.00 GiB)
            usage  = 1073741824 (1.00 GiB)
            flags: count = 2
                MEMORY_HEAP_MULTI_INSTANCE_BIT
                MEMORY_HEAP_DEVICE_LOCAL_BIT
        memoryHeaps[2]:
            size   = 268435456 (256.00 MiB)
            flags: count = 1
                MEMORY_HEAP_DEVICE_LOCAL_BIT
    memoryTypes: count = 3
GPU1:
    vendorID = 0x8086
    deviceType = PHYSICAL_DEVICE_TYPE_DISCRETE_GPU
    memoryHeaps: count = 1
        memoryHeaps[0]:
            size = 8589934592 (8.00 GiB)
            flags: count = 1
                MEMORY_HEAP_DEVICE_LOCAL_BIT
"""
        gpus = tuple(vulkan_gpus(report))
        self.assertEqual(gpus, (GPU("amd", 12 * GIB), GPU("intel", 8 * GIB)))
        result = catalog(Host("linux", "x64", 32 * GIB, gpus))
        self.assertEqual((result["backend"], result["recommended"]), ("vulkan", "gpu-12"))

    def test_apple(self):
        for size in (8, 16, 24, 32, 64, 128, 192):
            with self.subTest(size=size):
                host = Host("darwin", "arm64", size * GIB)
                result = catalog(host)
                self.assertEqual(result["backend"], "mlx")
                self.assertEqual(result["recommended"], f"apple-{min(size, 128)}")
                self.assertEqual({row["id"] for row in result["tiers"]}, {
                    key for key in TIERS if key.startswith("apple-")})
        rows = catalog(Host("darwin", "arm64", 8 * GIB))["tiers"]
        self.assertEqual(next(r["fit"] for r in rows if r["id"] == "apple-128"), "too big")

    def test_discrete_and_shared(self):
        for system in ("linux", "windows"):
            for vendor in ("nvidia", "amd", "intel"):
                for size in (6, 8, 12, 16, 24, 32, 48, 80):
                    with self.subTest(system=system, vendor=vendor, size=size):
                        host = Host(system, "x64", 128 * GIB, (GPU(vendor, dedicated=size * GIB),))
                        result = catalog(host)
                        self.assertEqual(result["recommended"], f"gpu-{6 if size == 8 else size}")
                        self.assertEqual(result["backend"], "cuda" if vendor == "nvidia" else "vulkan")
            for size in (32, 64, 128):
                gpus = (GPU("amd", shared=size * GIB * 3 // 4, name="Strix Halo"),)
                host = Host(system, "x64", size * GIB, gpus)
                self.assertEqual(catalog(host)["recommended"], f"uma-{size}")
                self.assertEqual(catalog(host, "rocm")["backend"], "rocm")
            capped = catalog(Host(system, "x64", 128 * GIB, (GPU("amd", shared=8 * GIB),)))
            self.assertEqual(capped["recommended"], "cpu")
            unknown = catalog(Host(system, "x64", 128 * GIB, (GPU("amd"),)))
            self.assertEqual(unknown["recommended"], "cpu")

    def test_manifest(self):
        self.assertFalse(TIERS["cpu"][5])
        self.assertFalse(TIERS["apple-8"][5])
        self.assertEqual(TIERS["apple-128"][2:4], ["ink-base", "ink-it"])
        for tier, (kind, _, base, instruct, ctx, loom, slots, layers, _) in TIERS.items():
            with self.subTest(tier=tier):
                self.assertEqual(slots, 2)
                self.assertIn(loom, (0, 3))
                self.assertGreaterEqual(ctx, 3072)
                self.assertEqual(layers == "0", kind == "cpu")
                for key in (base, instruct):
                    asset = MODELS[key]
                    self.assertRegex(asset["repo"], r"^[\w.-]+/[\w.-]+$")
                    self.assertRegex(asset["revision"], r"^[0-9a-f]{40}$")
                    suffix = ".safetensors" if kind == "apple" else ".gguf"
                    self.assertTrue(any(name.endswith(suffix) for name in asset["files"]))
                    for name, (size, sha) in asset["files"].items():
                        self.assertNotIn("..", Path(name).parts)
                        self.assertGreater(size, 0)
                        self.assertRegex(sha, r"^[0-9a-f]{64}$")
        for os in ("linux", "windows"):
            for backend in ("cpu", "cuda", "vulkan", "rocm"):
                assets = RUNTIMES["assets"][f"{os}/x64/{backend}"]
                self.assertEqual(len(assets), 2 if backend == "cuda" else 1)
                for sha in assets.values():
                    self.assertRegex(sha, r"^[0-9a-f]{64}$")


class DownloadTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.file = self.root / "weights.gguf"
        self.part = self.file.with_suffix(".gguf.partial")
        self.contents = b"verified-weights"
        self.sha = hashlib.sha256(self.contents).hexdigest()

    def response(self, data, status, **headers):
        response = io.BytesIO(data)
        response.status = status
        response.headers = headers
        return response

    @patch("inference.provision.urlopen")
    def test_partial_then_resume_and_cache(self, request):
        size = len(self.contents)
        self.part.write_bytes(self.contents[:4])
        request.return_value = self.response(self.contents[4:], 206, **{"Content-Range": f"bytes 4-{size-1}/{size}"})
        events = []
        fetch("https://host/weights", self.file, size, self.sha, lambda n, total: events.append((n,total)))
        self.assertEqual(request.call_args.args[0].headers["Range"], "bytes=4-")
        self.assertEqual(events[0], (4, size))
        self.assertEqual(events[-1], (size, size))
        self.assertFalse(self.part.exists())
        self.assertEqual(self.file.read_bytes(), self.contents)
        fetch("https://host/weights", self.file, size, self.sha)
        self.assertEqual(request.call_count, 1)

    @patch("inference.provision.urlopen")
    def test_rejects_corrupt_files_and_handles_full_reply(self, request):
        self.part.write_bytes(b"old")
        request.return_value = self.response(b"x" * len(self.contents), 200)
        with self.assertRaisesRegex(OSError, "Checksum mismatch"):
            fetch("https://host/weights", self.file, len(self.contents), self.sha)
        self.assertFalse(self.part.exists())
        self.assertFalse(self.file.exists())
        request.return_value = self.response(self.contents, 200)
        fetch("https://host/weights", self.file, len(self.contents), self.sha)
        self.assertEqual(self.file.read_bytes(), self.contents)

    @patch("inference.provision.fetch")
    def test_windows_runtime_installs_pinned_pair(self, download):
        host = Host("windows", "x64", 32 * GIB)
        source = self.root / "runtime.zip"
        with zipfile.ZipFile(source, "w") as archive:
            archive.writestr("llama-server.exe", "binary")
        download.return_value = source
        binary, _ = runtime(self.root, host, "cuda", None, lambda *args: None)
        self.assertTrue(binary.is_file())
        assets = RUNTIMES["assets"]["windows/x64/cuda"]
        self.assertEqual([call.args[3] for call in download.call_args_list], list(assets.values()))
        self.assertEqual([call.args[0].split("/")[-1] for call in download.call_args_list], list(assets))
        runtime(self.root, host, "cuda", None, lambda *args: None)
        self.assertEqual(download.call_count, 2)

    @patch("inference.launcher.runtime")
    @patch("inference.launcher.model")
    def test_both_gguf_workers_and_cpu_layers(self, model, runtime):
        host = Host("linux", "x64", 32 * GIB)
        model.side_effect = [Path("/models/narrate.gguf"), Path("/models/rules.gguf")]
        runtime.return_value = (Path("/runtime/llama-server"), ())
        argv, _ = launch_runtime(host, self.root, "cpu", "cpu", None, 8123, lambda *args: None)
        self.assertIn("--preload", argv)
        for flag, value in {"--slots":"2", "--base-file":"/models/narrate.gguf", "--instruct-file":"/models/rules.gguf",
                            "--base-layers":"0", "--instruct-layers":"0", "--base-ctx":"4096"}.items():
            self.assertEqual(argv[argv.index(flag)+1], value)
        self.assertEqual(runtime.call_args.args[2], "cpu")

    @patch("inference.launcher.launch_runtime", return_value=(["python"], {}))
    @patch("inference.launcher.subprocess.Popen")
    @patch("inference.launcher.urlopen")
    def test_setup_persists_after_health_and_requires_confirmation(self, health, popen, launch):
        host = Host("linux", "x64", 16 * GIB, (GPU("nvidia", dedicated=6 * GIB),))
        controller = Controller(host, self.root, None, None, 8123)
        self.addCleanup(controller.close)
        with self.assertRaisesRegex(ValueError, "confirm"):
            controller.select("gpu-48")
        process = MagicMock()
        process.poll.return_value = None
        popen.return_value = process
        health.return_value.__enter__.return_value = SimpleNamespace(status=204)
        controller.select("gpu-6")
        controller.thread.join(timeout=2)
        self.assertEqual(controller.info()["active"], "gpu-6")
        self.assertEqual(controller.info()["loom"], 0)
        self.assertEqual(json.loads(controller.saved.read_text()), {"tier": "gpu-6", "oversize": None})
        self.assertEqual(Controller(host, self.root, None, None, 8124).preference, "gpu-6")

    @patch("inference.launcher.launch_runtime", return_value=(["python"], {}))
    @patch("inference.launcher.subprocess.Popen")
    @patch("inference.launcher.urlopen")
    def test_reuse_oversize_consent_only_for_same_fit(self, health, popen, launch):
        host = Host("linux", "x64", 32 * GIB, (GPU("nvidia", dedicated=8 * GIB),))
        controller = Controller(host, self.root, None, None, 8123)
        self.addCleanup(controller.close)
        controller.saved.write_text(json.dumps("gpu-48"))
        legacy = Controller(host, self.root, None, None, 8124)
        legacy.select_startup("gpu-48", False, True)
        self.assertEqual(legacy.info()["stage"], "confirmation")
        self.assertEqual(legacy.info()["tier"], "gpu-48")
        self.assertIn("GiB available", legacy.info()["message"])
        with self.assertRaisesRegex(ValueError, r"Local Models.*--allow-oversize"):
            legacy.select_startup("gpu-48", False, False)
        launch.assert_not_called()

        popen.return_value.poll.return_value = None
        health.return_value.__enter__.return_value = SimpleNamespace(status=204)
        controller.select_startup("gpu-48", True, False)
        controller.thread.join(timeout=2)
        self.assertEqual(controller.info()["active"], "gpu-48")
        resumed = Controller(host, self.root, None, None, 8125)
        self.addCleanup(resumed.close)
        resumed.select_startup(resumed.preference, False, False)
        resumed.thread.join(timeout=2)
        self.assertEqual(resumed.info()["active"], "gpu-48")

        smaller = Host("linux", "x64", 32 * GIB, (GPU("nvidia", dedicated=6 * GIB),))
        changed = Controller(smaller, self.root, None, None, 8126)
        changed.select_startup(changed.preference, False, True)
        self.assertEqual(changed.info()["stage"], "confirmation")
        self.assertIsNone(changed.thread)

    @patch("inference.launcher.launch_runtime")
    @patch("inference.launcher.subprocess.call", return_value=0)
    def test_oversized_startup_opens_menu_but_refuses_direct_launch(self, call, launch):
        host = Host("linux", "x64", 32 * GIB, (GPU("nvidia", dedicated=8 * GIB),))
        (self.root / "tier.json").write_text(json.dumps("gpu-48"), encoding="utf-8")
        command = ["launcher", "--godot", "fake-godot", "--cache", str(self.root)]
        with patch("inference.launcher.detect", return_value=host), patch.dict(os.environ, {"AND_TIER": ""}):
            with patch.object(sys, "argv", [*command, "--menu", "--creative"]):
                self.assertEqual(main(), 0)
                self.assertEqual(call.call_args.args[0][-3:], ["--", "--menu", "--creative"])
            call.reset_mock()
            with patch.object(sys, "argv", [*command, "--slot=direct"]), patch("sys.stderr", new_callable=io.StringIO) as stderr:
                self.assertEqual(main(), 1)
                self.assertIn("--allow-oversize", stderr.getvalue())
        call.assert_not_called()
        launch.assert_not_called()
