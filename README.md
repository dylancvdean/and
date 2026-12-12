# Lantern Reach

A playable first slice of a modular tabletop RPG in Godot 4.7. Cross a flooded court, speak to the keeper and free a stranded ferry. One shared adventurer, one generated location and one encounter. The fifth-edition module currently covers a d20 check.

![The Salt Steps in the scripted demo](docs/preview.png)

## Play on Apple Silicon

On this development Mac the environment and both official checkpoints are installed. From the repository root run:

```sh
./play.sh
```

The launcher starts one loopback MLX process, starts Godot and stops inference when Godot exits. No account or network connection is needed after setup. Choose a new save with `./play.sh --slot=second`. Names must be valid identifiers. Use `SLOTS=1 ./play.sh` to trade latency for lower residency.

Click a landmark to walk to it. The first button changes with the selection. Try typing “I wrap the pearl in my scarf and pocket it” after approaching it. Select the gate and describe how you open it. Without the pearl, a check decides the result. Use **Ask the DM** to ask a question without spending an item. The last twelve entries are visible. The full journal saves after every accepted turn.

### First install

Install Godot 4.7 and uv. Set GODOT to the full binary path if outside /Applications. For the local M4 Max profile:

```sh
uv venv --python 3.13
uv pip install -r inference/requirements.txt
./inference/download.sh
./play.sh
```

Allow about 40 GB of downloads plus runtime memory. The MLX dependency is pinned to a revision with Inkling support. Both checkpoints share MLX. Brazier is unnecessary. The default pair uses two resident slots. The launcher expects port 8291 to be available.

### Godot alone and multiplayer

Opening project.godot and pressing Play starts a scripted demo with limited keyword recognition. From a shell:

```sh
GODOT=/Applications/Godot.app/Contents/MacOS/Godot
"$GODOT" -- --slot=demo
./play.sh --host --slot=party
./play.sh --server --slot=dedicated
"$GODOT" -- --join=127.0.0.1
```

Run one host at a time. Replace the join address with the host LAN IP. Default UDP port 7134, override with --port=NUMBER. Only the authority needs the models. The dedicated server starts without a connected player. For scripted hosting use `"$GODOT" --headless -- --server` or `"$GODOT" -- --host`. Use only with trusted peers on a private network. ENet here has no authentication, encryption or individual seat controls. Everyone controls the same pawn.

Godot writes user://SLOT.json, normally under ~/Library/Application Support/Godot/app_userdata/Lantern Reach on macOS. Back up this file with the host stopped. Avoid running two authorities on the same slot. The defaults are demo and live. Invalid saves stop loading.

### Other inference servers

Run Godot directly with `-- --live` and optional --host, or `--headless -- --server --live`. Set BASE_URL and INSTRUCT_URL to OpenAI-compatible roots ending in /v1. BASE_MODEL and INSTRUCT_MODEL select model IDs. BASE_KEY and INSTRUCT_KEY are optional bearer credentials. Raw /completions and /chat/completions must be available for their respective roles. External inference sends campaign context, including notes for the base model, to those endpoints. Keep credentials on the host.

### Verification

`./tests/smoke.sh` runs headless deterministic checks, plays the scripted adventure, reloads it and repeats over both ENet host configurations. Set GODOT for other platforms. Use `./play.sh --smoke --slot=freshTest` with an unused slot for the full live path. Generated text is stochastic. A failed narration check preserves the mechanical outcome. Model errors never trigger silent scripted play.

See [architecture and roadmap](docs/architecture.md), [interfaces](docs/interfaces.md) and [dependency assessment](docs/dependencies.md). Original code and procedural artwork are MIT licensed. No weights, third-party artwork or SRD text are included.
