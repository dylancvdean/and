"""Single-flight, loopback-only MLX adapter. Run on the campaign host."""
import argparse
import gc
import json
from pathlib import Path
from collections import OrderedDict
from http.server import BaseHTTPRequestHandler, HTTPServer

if __package__:
    from .gguf import ContextFull, REQUEST_BYTES, check_context, request_limit
else:
    from gguf import ContextFull, REQUEST_BYTES, check_context, request_limit

import mlx.core as mx
from huggingface_hub import snapshot_download
from mlx_lm import load, stream_generate
from mlx_lm.sample_utils import make_sampler, make_logits_processors
from mlx_lm.utils import MODEL_REMAPPING


REVISIONS = {
    "thinkingmachines/Inkling-2-Mini-Base": "b733a3f3232b24bf3f8015d80ca16705d972d40a",
    "thinkingmachines/Inkling-2-Mini": "5703cc202c340ac1bfcaa761345d5fd4cfc1d21c",
}


def checkpoint(name):
    if name in REVISIONS:
        return snapshot_download(name, revision=REVISIONS[name], local_files_only=True,
                                 allow_patterns=["*.json", "model-*.safetensors", "*.jinja"])
    return name


class Pool:
    def __init__(self, limit, budget, paths=None, pinned=False):
        self.limit = limit
        self.budget = budget
        self.models = OrderedDict()
        self.estimates = {}
        self.paths = paths or {}
        self.pinned = pinned

    def acquire(self, name):
        if name in self.models:
            self.models.move_to_end(name)
        else:
            path = self.paths.get(name) or checkpoint(name)
            # Include conversion overhead. Replace the disk estimate with the
            # measured allocation after the first load.
            weights = sum(p.stat().st_size for p in Path(path).glob("*.safetensors"))
            required = self.estimates.get(name, weights if self.pinned else int(weights * 1.6) or self.budget)
            if self.pinned and mx.get_active_memory() + required > self.budget:
                raise RuntimeError("Both model weights exceed the configured Metal budget")
            while self.models and (len(self.models) >= self.limit or
                                   mx.get_active_memory() + required > self.budget):
                self.models.popitem(last=False)
                gc.collect()
                mx.clear_cache()
            print("Loading", name, flush=True)
            before = mx.get_active_memory()
            self.models[name] = load(path, tokenizer_config={"trust_remote_code": False})
            self.estimates[name] = max(weights, mx.get_active_memory() - before)
            if self.pinned and mx.get_active_memory() > self.budget:
                raise RuntimeError("Both models exceed the configured Metal budget after load")
        return self.models[name]


def complete(body, chat):
    name = body["model"]
    if name not in allowed:
        raise ValueError("Model outside configured pair")
    model, tokenizer = pool.acquire(name)
    if chat:
        options = {"reasoning_effort": "none"} if inkling_chat else {"enable_thinking": False}
        prompt = tokenizer.apply_chat_template(body["messages"], tokenize=False,
                                               add_generation_prompt=True, **options)
        if inkling_chat:
            prompt += "<|message_model|><|content_text|>"
        prompt = tokenizer.encode(prompt, add_special_tokens=False)
    else:
        prompt = tokenizer.encode(body["prompt"], add_special_tokens=False)
    check_context(len(prompt), min(body["max_tokens"], 800), capacity)
    temp = max(0.0, min(2.0, float(body.get("temperature", 0.7))))
    top_p = max(0.0, min(1.0, float(body.get("top_p", 0.0))))
    min_p = max(0.0, min(0.5, float(body.get("min_p", 0.0))))
    top_k = max(0, min(200, int(body.get("top_k", 0))))
    rep = body.get("repetition_penalty", body.get("repeat_penalty"))
    rep_val = max(1.0, min(2.0, float(rep))) if rep is not None else None
    rep_ctx = max(16, min(512, int(body.get("repetition_context_size", body.get("repeat_last_n", 128)))))
    pres = body.get("presence_penalty")
    pres_val = max(0.0, min(2.0, float(pres))) if pres is not None else None
    sampler = make_sampler(temp=temp, top_p=top_p, min_p=min_p, top_k=top_k)
    processors = make_logits_processors(
        repetition_penalty=rep_val if rep_val and rep_val > 1.0 else None,
        repetition_context_size=rep_ctx,
        presence_penalty=pres_val if pres_val and pres_val > 0.0 else None,
        presence_context_size=rep_ctx,
    )
    text = ""
    stops = body.get("stop", []) + ["<|end_message|>", "<|content_model_end_sampling|>"]
    for token in stream_generate(model, tokenizer, prompt,
                                 max_tokens=min(body["max_tokens"], 800),
                                 sampler=sampler,
                                 logits_processors=processors):
        text += token.text
        if any(s in text for s in stops):
            break
    for stop in stops:
        text = text.split(stop)[0]
    if chat:
        text = text.split("<|content_text|>")[-1]
        return {"message": {"role": "assistant", "content": text.strip()}}
    return {"text": text}


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path != "/v1/health":
            return self.send_error(404)
        self.send_response(204)
        self.end_headers()

    def do_POST(self):
        if self.headers.get("Origin") or self.headers.get_content_type() != "application/json":
            return self.send_error(403)
        if self.path not in ("/v1/completions", "/v1/chat/completions"):
            return self.send_error(404)
        try:
            size = int(self.headers["Content-Length"])
            if not 0 < size <= getattr(self.server, "max_request_bytes", REQUEST_BYTES):
                return self.send_error(413)
            result = complete(json.loads(self.rfile.read(size)), "chat" in self.path)
            data = json.dumps({"choices": [result]}).encode()
        except ContextFull:
            return self.send_error(413, "Context full")
        except Exception as exc:
            print(repr(exc), flush=True)
            return self.send_error(500)
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--slots", type=int, choices=[1, 2], default=2)
    parser.add_argument("--budget-gib", type=int, default=0)
    parser.add_argument("--download", action="store_true")
    parser.add_argument("--port", type=int, default=8291)
    parser.add_argument("--base", default="thinkingmachines/Inkling-2-Mini-Base")
    parser.add_argument("--instruct", default="thinkingmachines/Inkling-2-Mini")
    parser.add_argument("--base-path")
    parser.add_argument("--instruct-path")
    parser.add_argument("--ctx", type=int, default=512 * 1024)
    parser.add_argument("--preload", action="store_true")
    parser.add_argument("--inkling-chat", action="store_true")
    args = request_limit(parser)
    allowed = {args.base, args.instruct}
    if args.download:
        for name in sorted(allowed):
            snapshot_download(name, revision=REVISIONS.get(name), ignore_patterns=["mtp.safetensors"])
        raise SystemExit(0)
    recommended = mx.device_info()["max_recommended_working_set_size"]
    budget = args.budget_gib * 2**30 if args.budget_gib else int(recommended * .8)
    print(f"MLX model budget {budget / 2**30:.1f} GiB, up to {args.slots} resident", flush=True)
    capacity = args.ctx
    inkling_chat = args.inkling_chat or args.instruct == "thinkingmachines/Inkling-2-Mini"
    # The Inkling pin contains the Qwen4 loader under its pre-release architecture name.
    MODEL_REMAPPING.setdefault("qwen4_moe", "qwen4_exp")
    if args.preload and args.slots != 2:
        parser.error("--preload requires two slots")
    pool = Pool(args.slots, budget, {args.base: args.base_path, args.instruct: args.instruct_path}, args.preload)
    with HTTPServer(("127.0.0.1", args.port), Handler) as server:
        server.max_request_bytes = args.max_request_kib * 1024
        if args.preload:
            for name in (args.base, args.instruct):
                pool.acquire(name)
        server.serve_forever()
