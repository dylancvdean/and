# Two local GGUF models

Use this optional host adapter when both checkpoints can run under the same [llama.cpp server](https://github.com/ggml-org/llama.cpp/tree/master/tools/server). The bridge uses only the Python 3.10+ standard library. It starts the selected executable once per resident model. All listeners bind to IPv4 loopback. Run the bridge on a trusted host. Other local processes can submit work.

## Setup

1. Install a recent llama-server build with the desired backend. [Upstream build instructions](https://github.com/ggml-org/llama.cpp/blob/master/docs/build.md) cover Vulkan and Metal. Check that the build supports the model architecture and the chat checkpoint's template.
2. Obtain two licensed local GGUFs. Use a raw pretrained base checkpoint and a separate instruction checkpoint. Neither the bridge nor these tests download models.
3. Start the adapter. Replace the binary and model paths with local files.

```sh
uv run --no-project python inference/gguf.py \
  --server /path/to/llama-server --slots 1 \
  --base-file "/models/base.gguf" --base-ctx 8192 --base-layers auto \
  --instruct-file "/models/chat.gguf" --instruct-ctx 8192 --instruct-layers auto
```

The same arguments work with python.exe and llama-server.exe on Windows. Use a single command line in PowerShell. If supported by the chat template, try `--instruct-reasoning off` when reasoning consumes the response budget. The default leaves this option to llama-server.

4. In a second terminal launch Godot directly from the project root. The ordinary play.sh script would also launch MLX on this port.

```sh
godot -- --live --slot=ggufCampaign
godot --headless -- --server --live --slot=ggufDedicated
```

Choose one command. The bridge and the Godot client default to http://127.0.0.1:8291/v1 with matching Inkling aliases. For other model names pass `--base NAME` and `--instruct NAME`, and set BASE_MODEL and INSTRUCT_MODEL to those names in the Godot environment. For a custom `--port`, set both BASE_URL and INSTRUCT_URL to the matching root ending in /v1.

## Residency and limits

The bridge uses llama-server’s `/apply-template` and `/tokenize` endpoints to check context before generation. Each worker defaults to 8,192 tokens. To use the full campaign budget, set `--base-ctx 524288 --instruct-ctx 524288` only if both checkpoints and the available memory support it. The independent HTTP request limit defaults to 4 MiB (`--max-request-kib 4096`).

- `--slots 1` evicts the running process before starting the other. `--slots 2` retains both after their first requests. Generation remains serialized. A switch reconstructs context from the campaign prompt. In-memory model caches do not survive eviction.
- `GET /v1/health` signals that the bridge is listening. Actual model loading starts with the first raw or chat completion. Only nonstreaming text requests are supported. Failure to load a worker returns HTTP 502. Check its console and reduce the number of offloaded layers or the context size. Stop the bridge with Ctrl-C to release its workers.
- For an RX 7800 XT with 16 GB VRAM, begin with one slot, a Vulkan-enabled llama-server and a quantization small enough to leave room for context, working buffers, display and rendering. Each layer argument accepts an integer, auto or all. Zero selects CPU layers. Lower layer counts trade host RAM and latency for lower VRAM demand. The bridge does not measure free VRAM. Match context settings to actual campaign prompts.
- The process and wire protocol were verified with local test doubles. RX 7800 XT compatibility, specific GGUF conversions, throughput and memory fit still require hardware tests.

Run `python -m unittest discover -s tests -p test_gguf.py` to check lazy startup, request routing, eviction, worker reuse, recovery, cleanup and validation.
