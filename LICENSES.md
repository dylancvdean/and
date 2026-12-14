# Licenses & Third-Party Attribution Ledger

## 1. Engine & Original Code
- **License:** MIT License (see [LICENSE](LICENSE))
- Covers all original GDScript, Python, shader, documentation, and workflow code in this repository.

## 2. Fifth-Edition Ruleset Data (CC-BY-4.0)
This work includes material taken from the **System Reference Document 5.1** ("SRD 5.1") and **System Reference Document 5.2** ("SRD 5.2") by Wizards of the Coast LLC, available at <https://www.dndbeyond.com/srd>.  
The SRD 5.1 / 5.2 is licensed under the **Creative Commons Attribution 4.0 International License** available at <https://creativecommons.org/licenses/by/4.0/legalcode>.

## 3. Game Engine Runtime
- **Godot Engine 4.7** — MIT License (<https://godotengine.org/license/>)

## 4. Local Inference Runtimes (Provisioned at Runtime; No Weights Bundled)
- **llama.cpp** — MIT License (<https://github.com/ggml-org/llama.cpp/blob/master/LICENSE>), pinned digests in `inference/runtime-assets.json`.
- **MLX / mlx-lm** — MIT License (<https://github.com/ml-explore/mlx-lm/blob/main/LICENSE>), installed on Apple Silicon via `uv`.
- **Model Weights:** Not bundled in releases. Downloaded directly by the user from upstream repositories under each model's respective license (see `inference/model-assets.json`).

## 5. Optional Local Neural TTS
- Compatible with user-provisioned local endpoints (e.g., Kokoro / Piper) under their respective open-source licenses; no TTS weights are bundled.
