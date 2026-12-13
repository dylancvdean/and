# Local model tiers and the GGUF adapter

On Apple Silicon run `./setup.sh` once (requires `uv`), then `./play.sh`. On Linux run `./play.sh`; on Windows run `py -3 inference/launcher.py` from the project root. The managed launcher requires Godot 4.7 and Python 3.12+ (Apple setup creates Python 3.13); GPU builds still require compatible vendor drivers and OS libraries. Running Godot directly remains supported for scripted play, remote providers and manual workers.

**Local Models** opens during first setup and is available from Home. It shows all tiers for the platform, the recommendation, total model download, estimated memory and fit, and per-download progress. Selecting a tier downloads/verifies only missing assets and activates both roles; successful selection persists. An oversized tier requires confirmation and can still fail to load. The launcher remembers that confirmation for the same preset and memory estimate; if confirmation is needed again, Home opens Local Models and a direct launch points you there or to `--allow-oversize`. Restart or reselect to resume partial downloads. Back to Home allows scripted play or joining without any model download.

In the table, the first model is untuned Gemma 4 Base and the second is post-trained Qwen unless noted. Apple uses 4-bit MLX or original Inkling; Windows/Linux uses text-only Q4_K_M GGUF. Each managed preset uses two preloaded workers (two slots in the shared MLX process), full GPU offload where applicable, and raw `/v1/completions` for Base. Platform labels are nominal hardware tiers, not guaranteed fits.

| Preset ID | Narration + rules | Context per role | Loom replay default |
|---|---|---:|---:|
| `apple-8` | E2B + 3.5 2B | 4K | Off |
| `apple-8-qwen` | Qwen3.5 2B Base + 3.5 2B, smaller fallback | 4K | Off |
| `apple-16` | E4B + 3.5 4B | 8K | 3 |
| `apple-24` | 12B + 3.5 4B | 8K | 3 |
| `apple-32` | 26B-A4B + 3.5 9B | 8K | 3 |
| `apple-64` | 26B-A4B + 3.5 9B | 16K | 3 |
| `apple-128` | Official Inkling 2 Mini Base + Instruct, mixed NVFP4/MXFP8/BF16 | 16K | 3 |
| `apple-128-gemma` | 31B + Qwen4 35B-A3B | 16K | 3 |
| `uma-32` | 12B + 3.5 9B | 8K | 3 |
| `uma-64` | 26B-A4B + 3.5 9B | 16K | 3 |
| `uma-128` | 31B + Qwen4 35B-A3B | 16K | 3 |
| `gpu-6` (6–8 GB) | E2B + 3.5 2B | 3K | Off |
| `gpu-12` | E4B + 3.5 4B | 8K | 3 |
| `gpu-16` | 12B + 3.5 4B | 8K | 3 |
| `gpu-24` | 26B-A4B + 3.5 2B | 8K | 3 |
| `gpu-32` | 26B-A4B + 3.5 9B | 16K | 3 |
| `gpu-48` | 31B + 3.5 9B | 16K | 3 |
| `gpu-80` (80+ GB) | 31B + Qwen4 35B-A3B | 16K | 3 |
| `cpu` | E2B + 3.5 2B, zero GPU layers | 4K | Off |

Qwen4's weights alone are about 35 GB; the smaller Qwen rules models at 48 GB discrete/64 GB unified avoid relying on special offload behavior. Fit estimates include weights, context and allocator headroom, using discrete VRAM or GPU-addressable shared memory rather than adding it to system RAM. These are conservative estimates, not benchmarks or free-memory measurements. Saved in-game Loom settings can override the default; Off disables generating replays, not reading saved outcomes.

```sh
./play.sh --list-tiers
./play.sh --tier gpu-12 --backend vulkan
./play.sh --tier apple-128 -- --server --slot=dedicated
```

The same launcher flags work on Windows. Use `--tier ID` / `AND_TIER` to override the recommendation, `--allow-oversize` to explicitly accept risk at the command line, and `--backend cuda|vulkan|rocm|cpu` / `AND_BACKEND` on Windows/Linux. NVIDIA defaults to CUDA; AMD/Intel to Vulkan when a graphics budget is detected; an unknown budget falls back to CPU rather than assuming system RAM is VRAM. On Linux, `vulkaninfo` can help detect hardware where DRM doesn't expose VRAM. For unsupported or unusual hardware use `--llama-server PATH` / `LLAMA_SERVER` for your own compatible build, or use the manual bridge below. Use `--cache PATH` / `AND_MODEL_CACHE` to move downloads and saved selection. Cache defaults to `~/Library/Caches/And`, `%LOCALAPPDATA%\And`, or `${XDG_CACHE_HOME:-~/.cache}/and`. Exact revisions, weights, sizes and SHA-256s are in [model-assets.json](../inference/model-assets.json); pinned [llama.cpp b13171](https://github.com/ggml-org/llama.cpp/releases/tag/b13171) archives and digests are in [runtime-assets.json](../inference/runtime-assets.json).

## Manual GGUF bridge

Use this optional host adapter when both checkpoints can run under the same [llama.cpp server](https://github.com/ggml-org/llama.cpp/tree/master/tools/server). The bridge uses only the Python 3.10+ standard library. It starts the selected executable once per resident model. All listeners bind to IPv4 loopback. Run the bridge on a trusted host. Other local processes can submit work.

### Manual setup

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

4. In a second terminal launch Godot directly from the project root. The managed launcher starts a separate adapter and is not used here.

```sh
godot -- --live --slot=ggufCampaign
godot --headless -- --server --live --slot=ggufDedicated
```

Choose one command. The bridge and the Godot client default to http://127.0.0.1:8291/v1 with matching Inkling aliases. For other model names pass `--base NAME` and `--instruct NAME`, and set BASE_MODEL and INSTRUCT_MODEL to those names in the Godot environment. For a custom `--port`, set both BASE_URL and INSTRUCT_URL to the matching root ending in /v1.

## Residency and limits

The bridge uses llama-server’s `/apply-template` and `/tokenize` endpoints to check context before generation. Each worker defaults to 8,192 tokens. To use the full campaign budget, set `--base-ctx 524288 --instruct-ctx 524288` only if both checkpoints and the available memory support it. The independent HTTP request limit defaults to 4 MiB (`--max-request-kib 4096`).

- `--slots 1` evicts the running process before starting the other. `--slots 2` retains both after their first requests. Generation remains serialized. A switch reconstructs context from the campaign prompt. In-memory model caches do not survive eviction.
- `GET /v1/health` signals that the bridge is listening. By default the manual bridge loads each worker on demand; pass `--slots 2 --preload` to load both before reporting ready. Only nonstreaming text requests are supported. Failure to load a lazy worker returns HTTP 502. Check its console and reduce the number of offloaded layers or the context size. Stop the bridge with Ctrl-C to release its workers.
- For an RX 7800 XT with 16 GB VRAM, begin with one slot, a Vulkan-enabled llama-server and a quantization small enough to leave room for context, working buffers, display and rendering. Each layer argument accepts an integer, auto or all. Zero selects CPU layers. Lower layer counts trade host RAM and latency for lower VRAM demand. The bridge does not measure free VRAM. Match context settings to actual campaign prompts.
- The process and wire protocol were verified with local test doubles. RX 7800 XT compatibility, specific GGUF conversions, throughput and memory fit still require hardware tests.

Run `python -m unittest discover -s tests -p 'test_*.py'` to check hardware selection, runtime provisioning, and bridge behavior using local test doubles.
