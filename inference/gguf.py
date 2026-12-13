"""Local two-role llama.cpp bridge. See docs/gguf.md for setup and limits."""
import argparse
import http.client
import json
import os
from pathlib import Path
import secrets
import shutil
import signal
import socket
import subprocess
import time
from collections import OrderedDict
from dataclasses import dataclass
from http.server import BaseHTTPRequestHandler, HTTPServer

HOST = "127.0.0.1"
RAW = "/v1/completions"
CHAT = "/v1/chat/completions"
LIMIT = 1 << 20

# Shared with the MLX adapter. Keep this module standard-library only.
CONTEXT = 512 * 1024
REQUEST_BYTES = 4 * 1024 * 1024


class ContextFull(Exception):
    pass


def check_context(prompt_tokens, output_tokens, capacity=CONTEXT):
    if prompt_tokens + output_tokens > min(capacity, CONTEXT):
        raise ContextFull


def request_limit(parser):
    parser.add_argument("--max-request-kib", type=int, default=REQUEST_BYTES // 1024)
    args = parser.parse_args()
    if args.max_request_kib < 1:
        parser.error("Expected a positive request size")
    return args


@dataclass(frozen=True)
class Role:
    alias: str
    file: Path
    ctx: int = 8192
    layers: str = "auto"
    reasoning: str | None = None


class Worker:
    """One llama-server process per occupied slot, with a fresh private port."""

    def __init__(self, command, role, timeout):
        with socket.socket() as reservation:
            reservation.bind((HOST, 0))
            self.port = reservation.getsockname()[1]
        self.key = secrets.token_hex(24)
        argv = [*command, "--host", HOST, "--port", str(self.port),
                "--model", str(role.file), "--alias", role.alias,
                "--ctx-size", str(role.ctx), "--gpu-layers", role.layers,
                "--parallel", "1"]
        if role.reasoning:
            argv.extend(["--reasoning", role.reasoning])
        # Do not let ambient llama-server flags override the selected local files.
        env = {k: v for k, v in os.environ.items() if not k.startswith("LLAMA_ARG_")}
        env["LLAMA_API_KEY"] = self.key
        self.proc = subprocess.Popen(argv, env=env, stdin=subprocess.DEVNULL)
        try:
            deadline = time.monotonic() + timeout
            while time.monotonic() < deadline:
                if self.proc.poll() is not None:
                    raise RuntimeError(f"{role.alias} exited during load")
                try:
                    status, _ = self.request("/health", None, 1)
                    if status == 200:
                        return
                except (OSError, http.client.HTTPException):
                    pass
                time.sleep(0.1)
            raise TimeoutError(f"{role.alias} failed to become ready")
        except BaseException:
            self.close()
            raise

    def request(self, path, data, timeout, limit=LIMIT):
        headers = {"Authorization": "Bearer " + self.key, "Content-Type": "application/json"}
        connection = http.client.HTTPConnection(HOST, self.port, timeout=timeout)
        try:
            connection.request("GET" if data is None else "POST", path, data, headers)
            response = connection.getresponse()
            content = response.read(limit + 1)
            if len(content) > limit:
                raise RuntimeError("llama-server response too large")
            return response.status, content
        finally:
            connection.close()

    def count_prompt(self, payload, deadline):
        def query(path, body, field):
            status, data = self.request(path, json.dumps(body, ensure_ascii=False).encode(),
                                        max(1, deadline - time.monotonic()), 32 * LIMIT)
            if status != 200:
                raise RuntimeError(f"{path} failed: HTTP {status}")
            return json.loads(data)[field]

        chat = "messages" in payload
        prompt = (query("/apply-template", {"messages": payload["messages"]}, "prompt")
                  if chat else payload["prompt"])
        return len(query("/tokenize", {"content": prompt, "add_special": True,
                                       "parse_special": True}, "tokens"))

    def close(self):
        if self.proc.poll() is None:
            self.proc.terminate()
            try:
                self.proc.wait(timeout=6)
            except subprocess.TimeoutExpired:
                self.proc.kill()
                self.proc.wait()


class Pool:
    def __init__(self, command, roles, slots, timeout=150):
        self.command = command
        self.roles = roles
        self.slots = slots
        self.timeout = timeout
        self.active = OrderedDict()

    def complete(self, path, body):
        role = self.roles[path]
        if not isinstance(body, dict) or body.get("model") != role.alias or body.get("stream"):
            raise ValueError("wrong role or streaming request")
        field = "prompt" if path == RAW else "messages"
        if not isinstance(body.get(field), str if path == RAW else list):
            raise ValueError("missing role input")
        # Only pass supported text fields. Never forward auxiliary content URLs.
        if path == CHAT and not all(
            isinstance(m, dict) and set(m) == {"role", "content"}
            and m["role"] in ("system", "user", "assistant") and isinstance(m["content"], str)
            for m in body[field]
        ):
            raise ValueError("expected text messages")
        payload = {key: body[key] for key in ("model", field, "temperature", "stop") if key in body}
        tokens = body.get("max_tokens", 400)
        if type(tokens) is not int or not 1 <= tokens <= 800:
            raise ValueError("invalid generation limit")
        payload["max_tokens"] = tokens
        data = json.dumps(payload, allow_nan=False).encode()
        deadline = time.monotonic() + self.timeout
        worker = self.acquire(path, deadline - time.monotonic())
        try:
            check_context(worker.count_prompt(payload, deadline), tokens, role.ctx)
            return worker.request(path, data, max(1, deadline - time.monotonic()))
        except (OSError, http.client.HTTPException, RuntimeError):
            self.active.pop(path).close()
            raise

    def acquire(self, path, timeout):
        if path in self.active and self.active[path].proc.poll() is not None:
            self.active.pop(path)
        if path not in self.active:
            if len(self.active) >= self.slots:
                self.active.popitem(last=False)[1].close()
            role = self.roles[path]
            print("Loading", role.alias, flush=True)
            self.active[path] = Worker(self.command, role, timeout)
        self.active.move_to_end(path)
        return self.active[path]

    def close(self):
        while self.active:
            self.active.popitem()[1].close()


class Handler(BaseHTTPRequestHandler):
    timeout = 10

    def do_GET(self):
        if self.path != "/v1/health":
            return self.send_error(404)
        self.send_response(204)
        self.end_headers()

    def do_POST(self):
        if self.path not in self.server.pool.roles:
            return self.send_error(404)
        if self.headers.get("Origin") or self.headers.get_content_type() != "application/json":
            return self.send_error(403)
        try:
            size = int(self.headers.get("Content-Length", "0"))
            if not 0 < size <= getattr(self.server, "max_request_bytes", REQUEST_BYTES):
                return self.send_error(413)
            body = json.loads(self.rfile.read(size))
            status, content = self.server.pool.complete(self.path, body)
        except ContextFull:
            return self.send_error(413, "Context full")
        except (ValueError, RecursionError):
            return self.send_error(400)
        except (OSError, http.client.HTTPException, RuntimeError) as exc:
            print(f"llama-server unavailable: {exc}", flush=True)
            return self.send_error(502)
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(content)))
        self.end_headers()
        self.wfile.write(content)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--server", default="llama-server")
    parser.add_argument("--slots", type=int, choices=(1, 2), default=1)
    parser.add_argument("--preload", action="store_true")
    parser.add_argument("--timeout", type=int, default=150)
    parser.add_argument("--port", type=int, default=8291)
    parser.add_argument("--instruct-reasoning", choices=("off", "on", "auto"))
    for name in ("base", "instruct"):
        prefix = "--" + name
        alias = "thinkingmachines/Inkling-2-Mini" + ("-Base" if name == "base" else "")
        parser.add_argument(prefix, default=alias)
        parser.add_argument(prefix + "-file", required=True, type=Path)
        parser.add_argument(prefix + "-ctx", type=int, default=8192)
        parser.add_argument(prefix + "-layers", default="auto")
    args = request_limit(parser)
    executable = shutil.which(args.server)
    if not executable:
        parser.error("Set --server to the llama-server executable")
    roles = {
        RAW: Role(args.base, args.base_file, args.base_ctx, args.base_layers),
        CHAT: Role(args.instruct, args.instruct_file, args.instruct_ctx,
                   args.instruct_layers, args.instruct_reasoning),
    }
    for role in roles.values():
        if not role.file.is_file() or role.file.suffix.lower() != ".gguf":
            parser.error(f"Expected a local GGUF file: {role.file}")
        if role.ctx < 1 or (role.layers not in ("auto", "all") and not role.layers.isdecimal()):
            parser.error("Expected a positive context and auto, all or a layer count")
    with HTTPServer((HOST, args.port), Handler) as server:
        server.max_request_bytes = args.max_request_kib * 1024
        server.pool = Pool([executable], roles, args.slots, args.timeout)
        signal.signal(signal.SIGTERM, signal.default_int_handler)
        if hasattr(signal, "SIGBREAK"):
            signal.signal(signal.SIGBREAK, signal.default_int_handler)
        print(f"GGUF listening on http://{HOST}:{args.port}/v1", flush=True)
        try:
            if args.preload:
                if args.slots != len(roles):
                    parser.error("--preload requires two workers")
                for path in roles:
                    server.pool.acquire(path, args.timeout)
            server.serve_forever()
        except KeyboardInterrupt:
            pass
        finally:
            server.pool.close()


if __name__ == "__main__":
    main()
