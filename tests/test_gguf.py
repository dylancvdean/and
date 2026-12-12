"""Run with python -m unittest discover -s tests -p test_gguf.py."""
import http.client
import json
import os
from pathlib import Path
import sys
import threading
import unittest
from http.server import BaseHTTPRequestHandler, HTTPServer

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from inference.gguf import CHAT, HOST, RAW, Handler, Pool, Role
from inference.gguf import ContextFull, REQUEST_BYTES, check_context


class Fake(BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200 if self.path == "/health" else 404)
        self.end_headers()

    def do_POST(self):
        if self.headers.get("Authorization") != "Bearer " + os.environ["LLAMA_API_KEY"]:
            return self.send_error(403)
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        if self.path in ("/apply-template", "/tokenize"):
            result = ({"prompt": body["messages"][0]["content"]} if self.path == "/apply-template"
                      else {"tokens": [1] * len(body["content"])})
            self.send_response(200)
            self.end_headers()
            self.wfile.write(json.dumps(result).encode())
            return
        output = body.get("prompt") if self.path == RAW else body["messages"][-1]["content"]
        choice = {"text": output} if self.path == RAW else {"message": {"content": output}}
        self.send_response(200)
        self.end_headers()
        self.wfile.write(json.dumps({"choices": [choice], "argv": sys.argv, "body": body}).encode())


class BridgeTest(unittest.TestCase):
    def setUp(self):
        self.roles = {
            RAW: Role("story", Path("base model.gguf"), 2048, "0"),
            CHAT: Role("tools", Path("chat.gguf"), 4096, "10", "off"),
        }
        self.server = HTTPServer((HOST, 0), Handler)
        self.pool = Pool([sys.executable, __file__, "--fake"], self.roles, 1, timeout=5)
        self.server.pool = self.pool
        self.thread = threading.Thread(target=self.server.serve_forever, args=(0.01,))
        self.thread.start()

    def tearDown(self):
        self.server.shutdown()
        self.thread.join()
        self.server.server_close()
        self.pool.close()

    def request(self, path, payload=None, expected=200, origin=None):
        conn = http.client.HTTPConnection(*self.server.server_address, timeout=10)
        headers = {"Content-Type": "application/json"}
        if origin:
            headers["Origin"] = origin
        try:
            conn.request("GET" if payload is None else "POST", path,
                         None if payload is None else json.dumps(payload), headers)
            response = conn.getresponse()
            self.assertEqual(response.status, expected)
            if expected == 200:
                return json.load(response)
        finally:
            conn.close()

    def test_eviction_and_shapes(self):
        self.request("/v1/health", expected=204)
        self.assertFalse(self.pool.active)
        payload = {"model": "story", "prompt": "DM: ", "stop": ["\nPlayer:"], "max_tokens": 144}
        result = self.request(RAW, payload)
        self.assertEqual(result["choices"], [{"text": "DM: "}])
        self.assertEqual(result["body"], payload)
        self.assertIn("base model.gguf", result["argv"])
        self.assertIn("2048", result["argv"])
        first = self.pool.active[RAW].proc
        chat = {"model": "tools", "messages": [{"role": "user", "content": "map"}]}
        result = self.request(CHAT, chat)
        self.assertEqual(result["choices"][0]["message"]["content"], "map")
        self.assertIn("off", result["argv"])
        self.assertIn("4096", result["argv"])
        self.assertIsNotNone(first.poll())
        self.request(RAW, payload)
        self.assertIsNot(first, self.pool.active[RAW].proc)

    def test_two_slots_and_crash_recovery(self):
        self.pool.slots = 2
        request = {"model": "story", "prompt": "hello"}
        self.request(RAW, request)
        first = self.pool.active[RAW].proc
        self.request(CHAT, {"model": "tools", "messages": [{"role": "user", "content": "hi"}]})
        self.request(RAW, request)
        self.assertIs(first, self.pool.active[RAW].proc)
        first.kill()
        first.wait()
        self.request(RAW, request)
        self.assertIsNot(first, self.pool.active[RAW].proc)
        children = [worker.proc for worker in self.pool.active.values()]
        self.pool.close()
        self.assertTrue(all(child.poll() is not None for child in children))

    def test_context(self):
        self.assertEqual(REQUEST_BYTES, 4 * 1024 * 1024)
        check_context(524288 - 144, 144)
        with self.assertRaises(ContextFull):
            check_context(524288 - 143, 144)
        self.request(RAW, {"model": "story", "prompt": "x" * 1648})
        self.request(RAW, {"model": "story", "prompt": "x" * 1649}, 413)
        self.request(CHAT, {"model": "tools", "messages": [
            {"role": "user", "content": "x" * 3697}]}, 413)
        self.request(RAW, {"model": "wrong", "prompt": "x" * 150000}, 400)
        self.server.max_request_bytes = 1024
        self.request(RAW, {"model": "story", "prompt": "x" * 1024}, 413)

    def test_validation_before_loading(self):
        self.request(RAW, {"model": "tools", "prompt": "x"}, 400)
        self.request(RAW, {"model": "story", "prompt": "x", "stream": True}, 400)
        self.request(RAW, {"model": "story", "prompt": "x"}, 403, "http://example.com")
        self.request(CHAT, {"model": "tools", "messages": [{"content": []}]}, 400)
        self.request("/v1/models", expected=404)
        self.assertFalse(self.pool.active)
        self.pool.command = [sys.executable, "-c", "import sys; sys.exit(1)"]
        self.request(RAW, {"model": "story", "prompt": "x"}, 502)
        self.assertFalse(self.pool.active)


if __name__ == "__main__":
    if "--fake" in sys.argv:
        port = int(sys.argv[sys.argv.index("--port")+1])
        HTTPServer((HOST, port), Fake).serve_forever()
    else:
        unittest.main()
