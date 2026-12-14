"""Launch And with a supported local model pair, or set one up from Home."""
import argparse
from http.client import HTTPException
import importlib.util
import json
import os
from pathlib import Path
import secrets
import shutil
import signal
import socket
import subprocess
import sys
import threading
import time
from tarfile import TarError
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.request import urlopen
from zipfile import BadZipFile

if __package__:
    from .hardware import GIB, HERE, TIERS, catalog, detect
    from .provision import is_model_cached, model, runtime
else:
    from hardware import GIB, HERE, TIERS, catalog, detect
    from provision import is_model_cached, model, runtime

BASE, RULES = "and/base", "and/instruct"
OVERSIZE_HELP = "Choose a smaller preset, or confirm in Home → Local Models or with --allow-oversize."


def free_port():
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def launch_runtime(host, cache, tier, backend, override, port, publish):
    _, _, base, instruct, ctx, _, slots, layers, _ = TIERS[tier]
    if host.apple and importlib.util.find_spec("mlx") is None:
        raise OSError("Install the Apple MLX environment with ./setup.sh")
    env = os.environ.copy()
    worker_args = ["--base", BASE, "--instruct", RULES, "--slots", str(slots),
                   "--port", str(port), "--preload", "--max-request-kib",
                   os.environ.get("MAX_REQUEST_KIB", "4096")]
    if not host.apple:
        if layers != "0" and backend == "cpu":
            raise OSError("No suitable GPU detected for this preset; choose CPU only")
        backend = "cpu" if layers == "0" else backend
        binary, libraries = runtime(cache, host, backend, override, publish)
        for key in ("PATH", "LD_LIBRARY_PATH"):
            env[key] = os.pathsep.join([*map(str, libraries), *([env[key]] if env.get(key) else [])])
        worker_args += ["--server", str(binary), "--instruct-reasoning", "off", "--timeout", "300"]
    paths = [model(cache, key, publish) for key in (base, instruct)]
    if host.apple:
        script = "serve.py"
        worker_args += ["--ctx", str(ctx), "--base-path", str(paths[0]), "--instruct-path", str(paths[1])]
        if os.environ.get("BUDGET_GIB"):
            worker_args += ["--budget-gib", os.environ["BUDGET_GIB"]]
        if instruct == "ink-it":
            worker_args.append("--inkling-chat")
    else:
        script = "gguf.py"
        for role, path in zip(("base", "instruct"), paths):
            worker_args += [f"--{role}-file", str(path), f"--{role}-ctx", str(ctx), f"--{role}-layers", layers]
    return [sys.executable, str(HERE / script), *worker_args], env


class Controller:
    def __init__(self, host, cache, backend, override, port):
        self.host, self.cache, self.override, self.port = host, cache, override, port
        self.catalog = catalog(host, backend)
        self.rows = {row["id"]: row for row in self.catalog["tiers"]}
        self.token = secrets.token_urlsafe(32)
        self.status = {"stage": "idle", "message": "", "active": "", "tier": ""}
        self.lock = threading.Lock()
        self.stop = threading.Event()
        self.thread = None
        self.child = None
        self.saved = cache / "tier.json"
        self.preference = ""
        self.oversize = None
        try:
            value = json.loads(self.saved.read_text(encoding="utf-8"))
            if isinstance(value, str):
                value = {"tier": value}
            if isinstance(value, dict) and value.get("tier") in self.rows:
                self.preference = value["tier"]
                self.oversize = value.get("oversize")
        except (OSError, ValueError, TypeError):
            pass

    def fit_details(self, tier):
        row = self.rows[tier]
        return {"backend": self.catalog["backend"], "available": row["available"], "need": row["need"]}

    def select_startup(self, tier, allow_oversize, desktop):
        if tier in self.rows and self.rows[tier]["fit"] == "too big":
            confirmed = tier == self.preference and self.oversize == self.fit_details(tier)
            if not (allow_oversize or confirmed):
                row = self.rows[tier]
                message = (f"{row['title']} is too big for this machine: "
                           f"{row['need'] / GIB:.1f} GiB needed / "
                           f"{row['available'] / GIB:.1f} GiB available.")
                if desktop:
                    self.update(stage="confirmation", tier=tier, message=message + " Confirm here or choose another preset.")
                    return
                raise ValueError(f"{message} {OVERSIZE_HELP}")
        self.select(tier, confirm=True)

    def cached_tier(self):
        order = [self.catalog.get("recommended", ""), *self.rows.keys()]
        seen = set()
        for tid in order:
            if not tid or tid in seen or tid not in self.rows:
                continue
            seen.add(tid)
            _, _, base, instruct, *_ = TIERS[tid]
            if is_model_cached(self.cache, base) and is_model_cached(self.cache, instruct):
                return tid
        return ""

    def info(self):
        with self.lock:
            status = self.status.copy()
            if status["active"] and (not self.child or self.child.poll() is not None):
                status.update(stage="error", message="Local runtime stopped", active="")
            active = status["active"]
            return {**self.catalog, **status, "preference": self.preference,
                    "has_cached_model": bool(self.preference or self.cached_tier()),
                    "loom": TIERS[active][5] if active else 0}

    def update(self, **fields):
        with self.lock:
            self.status.update(fields)

    def progress(self, message, received, total):
        if self.stop.is_set():
            raise OSError("Setup cancelled; partial downloads kept")
        self.update(message=message, received=received, total=total)

    def select(self, tier, confirm=False):
        with self.lock:
            if tier not in self.rows:
                raise ValueError("Unknown or unsupported preset")
            if self.rows[tier]["fit"] == "too big" and not confirm:
                raise ValueError("This preset exceeds available memory; confirm to continue")
            if self.thread and self.thread.is_alive():
                raise ValueError("Setup is already running")
            if self.status["active"] == tier and self.child and self.child.poll() is None:
                return
            self.status.update(stage="downloading", message="Preparing local models", tier=tier, received=0, total=None)
            self.thread = threading.Thread(target=self.prepare, args=(tier,))
            self.thread.start()

    def clear_child(self):
        if self.child and self.child.poll() is None:
            if os.name == "nt":
                self.child.send_signal(signal.CTRL_BREAK_EVENT)
            else:
                self.child.terminate()
            try:
                self.child.wait(timeout=15)
            except subprocess.TimeoutExpired:
                self.child.kill()
                self.child.wait()
        self.child = None

    def prepare(self, tier):
        try:
            command, env = launch_runtime(self.host, self.cache, tier, self.catalog["backend"],
                                          self.override, self.port, self.progress)
            self.progress("Loading both models into memory", 0, None)
            self.update(stage="loading", active="")
            self.clear_child()
            flags = subprocess.CREATE_NEW_PROCESS_GROUP if os.name == "nt" else 0
            self.child = subprocess.Popen(command, env=env, creationflags=flags, stdin=subprocess.DEVNULL)
            deadline = time.monotonic() + 620
            while self.child.poll() is None and time.monotonic() < deadline and not self.stop.is_set():
                try:
                    with urlopen(f"http://127.0.0.1:{self.port}/v1/health", timeout=0.5) as response:
                        if response.status == 204:
                            break
                except OSError:
                    pass
                self.stop.wait(0.2)
            else:
                raise OSError("Local runtime did not start; see launcher logs")
            oversize = self.fit_details(tier) if self.rows[tier]["fit"] == "too big" else None
            self.saved.parent.mkdir(parents=True, exist_ok=True)
            pending = self.saved.with_suffix(".partial")
            pending.write_text(json.dumps({"tier": tier, "oversize": oversize}), encoding="utf-8")
            pending.replace(self.saved)
            with self.lock:
                self.preference = tier
                self.oversize = oversize
                self.status.update(stage="ready", active=tier, message="Both models ready")
        except (OSError, RuntimeError, ValueError, HTTPException, TarError, BadZipFile) as exc:
            if self.status["stage"] == "loading":
                self.clear_child()
            self.update(stage="error", message=str(exc))
            print(f"Model setup: {exc}", file=sys.stderr, flush=True)

    def close(self):
        self.stop.set()
        if self.thread:
            self.thread.join()
        self.clear_child()


class Handler(BaseHTTPRequestHandler):
    timeout = 3

    def log_message(self, *_):
        pass

    def authorized(self):
        if self.headers.get("Origin") or not secrets.compare_digest(
                self.headers.get("Authorization", "").encode(), self.server.controller.token.encode()):
            self.send_error(403)
            return False
        return True

    def respond(self, status, value):
        body = json.dumps(value).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.authorized():
            if self.path == "/tiers":
                return self.respond(200, self.server.controller.info())
            self.send_error(404)

    def do_POST(self):
        if not self.authorized():
            return
        if self.path != "/tiers":
            return self.send_error(404)
        try:
            count = int(self.headers.get("Content-Length", "0"))
            if not 0 < count <= 4096 or self.headers.get_content_type() != "application/json":
                raise ValueError("Expected a small JSON request")
            value = json.loads(self.rfile.read(count))
            if not isinstance(value, dict) or not isinstance(value.get("tier"), str):
                raise ValueError("Expected a tier ID")
            self.server.controller.select(value["tier"], value.get("confirm") is True)
        except (ValueError, RecursionError) as exc:
            return self.respond(400, {"message": str(exc)})
        self.respond(202, self.server.controller.info())


def default_cache(host):
    if host.os == "windows":
        return Path(os.environ.get("LOCALAPPDATA", Path.home() / "AppData" / "Local")) / "And"
    if host.os == "darwin":
        return Path.home() / "Library" / "Caches" / "And"
    return Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "and"


def launch_options(argv):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--tier", default=os.environ.get("AND_TIER"))
    parser.add_argument("--backend", choices=("cuda", "vulkan", "rocm", "cpu"), default=os.environ.get("AND_BACKEND"))
    parser.add_argument("--llama-server", default=os.environ.get("LLAMA_SERVER"))
    parser.add_argument("--godot", default=os.environ.get("GODOT"))
    parser.add_argument("--cache", type=Path, default=os.environ.get("AND_MODEL_CACHE"))
    parser.add_argument("--allow-oversize", action="store_true")
    parser.add_argument("--list-tiers", action="store_true")
    boundary = argv.index("--") if "--" in argv else len(argv)
    args, legacy = parser.parse_known_args(argv[:boundary])
    return parser, args, legacy + argv[boundary + 1:]


def main():
    parser, args, game = launch_options(sys.argv[1:])
    if args.list_tiers:
        print(json.dumps(catalog(detect(), args.backend), indent=2))
        return 0
    godot = args.godot or shutil.which("godot") or shutil.which("godot4")
    if not godot and sys.platform == "darwin":
        godot = "/Applications/Godot.app/Contents/MacOS/Godot"
    if not godot:
        parser.error("Specify the Godot executable with --godot PATH or GODOT")
    argv = [godot, "--path", str(HERE.parent)]
    if "--server" in game:
        argv.append("--headless")
    argv.append("--")
    env = os.environ.copy()
    if any(arg.startswith("--join=") and arg != "--join=" for arg in game):
        env.pop("AND_MODEL_CONTROL", None)
        env.pop("AND_MODEL_TOKEN", None)
        try:
            return subprocess.call([*argv, *game], env=env)
        except OSError as exc:
            print(exc, file=sys.stderr)
            return 1
    host = detect()
    cache = (args.cache or default_cache(host)).expanduser().resolve()
    controller = Controller(host, cache, args.backend, args.llama_server, free_port())
    desktop = not game or ("--menu" in game and "--server" not in game) or game == ["--live"]
    url = f"http://127.0.0.1:{controller.port}/v1"
    env.update(BASE_URL=url, INSTRUCT_URL=url, BASE_MODEL=BASE, INSTRUCT_MODEL=RULES)
    with ThreadingHTTPServer(("127.0.0.1", 0), Handler) as control:
        control.controller = controller
        env["AND_MODEL_CONTROL"] = f"http://127.0.0.1:{control.server_port}/tiers"
        env["AND_MODEL_TOKEN"] = controller.token
        thread = threading.Thread(target=control.serve_forever, daemon=True)
        thread.start()
        try:
            tier = args.tier or controller.preference or controller.cached_tier() or ("" if desktop else controller.catalog["recommended"])
            if tier:
                controller.select_startup(tier, args.allow_oversize, desktop)
            if not desktop and controller.thread:
                controller.thread.join()
                if controller.info()["stage"] != "ready":
                    return 1
                env["AND_LOOM_BRANCHES"] = str(controller.info()["loom"])
            if desktop:
                argv += game or ["--menu"]
            else:
                argv += game if "--live" in game else ["--live", *game]
            return subprocess.call(argv, env=env)
        except (OSError, ValueError) as exc:
            print(exc, file=sys.stderr)
            return 1
        finally:
            controller.close()
            control.shutdown()


if __name__ == "__main__":
    sys.exit(main())
