# Authority and roadmap

The same Godot project runs as a local game, listen host, dedicated process or remote view. The dedicated path creates no client UI. Inference is a separate process selected at the host. The server serializes campaign changes. Every action carries the client's last known turn. The server identifies its actor from the peer, resolves a private candidate and sends each client a personalized public view only after validation and save replacement. Concurrent requests can be dropped while the host is resolving a turn.

## Where changes belong

| Directory | Contract |
| --- | --- |
| engine | Rules-independent grid, XML loader, opaque seat credentials, transcript compaction and persistence |
| rules | Deterministic fifth-edition dice, attacks, saving throws, abilities and progression calculations |
| game | Editable campaign drafts, Lantern Reach, encounter data, travel, simulation, rulings, party reducer and public projection |
| client | Godot controls, isometric art, local TTS and user preferences |
| inference | Raw completion and chat transport, MLX loader and llama.cpp process manager |
| content | An original sample XML adventure and lamp artwork |
| tests | Deterministic unit and campaign tests, live model runs, rendering and multi-process networking |

The composition root is main.gd. The engine modules contain no reference to Lantern Reach or its classes. The transport and view still refer to this adventure. A total conversion currently requires source changes to those integration points. An independent second game should drive the design of a stable programmable plugin API.

## Model boundaries

The pretrained model continues a raw transcript preceded by a host-editable public guide. The mediator proposes layouts, operations, overlays and summaries. Deterministic reducers own movement, checks, spending and advancement. For an uncertain attempt, the mediator may select a known skill and propose one modest DC reduction. The host records any approved adjustment, rolls the check and asks the base model for the consequence. Successful actions may leave a small inspectable mark. Keeper dialogue can move rapport by one point. This vocabulary intentionally limits simulation. Prose review is probabilistic and can miss contradictions.

The offscreen simulation uses separate private notes, elapsed turns, faction objectives, prior events and existing facts. Only enumerated signs and bounded healing can cross into play. The host stores private notes and hidden events outside the public projection. An external inference provider receives the context for its role. During a model outage, already-adjudicated results can still commit with missing narration. Region and companion generation can fall back to authored choices.

The MLX host runs one request at a time. It considers the selected slot count, measured MLX allocations, a first-load disk estimate and a working-set budget. A cache miss may evict a model before loading its replacement. Prompts are reconstructed on every request. GPU pressure from unrelated applications, real-time speech and renderer workloads is not measured.

Narration and intent classification include the rolling summary and every subsequent public entry, including archived pages. Task-specific calls such as review and companion choices keep their smaller inputs. The local adapters return HTTP 413 when the JSON body exceeds 4 MiB by default or the tokenized prompt plus reserved reply exceeds 524,288 tokens. GGUF also respects each worker’s smaller context. MLX counts the formatted chat template and raw Base tokens before generation.

On HTTP 413 the game asks Instruct to fold the oldest quarter of the remaining entries into the summary, then retries with the newer entries intact. A summary request that exceeds the limit retries with half the batch. Failed summaries leave the cursor unchanged. Scripted play has no inference requests and needs no prompt compaction. The saved `summary_turn` is the first unsummarized turn. Older saves convert the page-relative `summarized` count on upgrade.

## Persistence

Each save includes a versioned snapshot with per-location data, party sheets, active combat, relationships, current survey, private information, summaries and recent journal entries. Structured state always takes precedence. Archive 128 public entries into a SHA-256-addressed page once at least sixteen more remain. Write the page before replacing the save. Missing or corrupt pages block load. Branches share these immutable files and have independent mutable snapshots. The history directory is part of the save. No page garbage collection runs automatically.

## Remaining milestones

See the full first-principles audit and phased milestone plan in [v1-plan.md](v1-plan.md). High-level summary:

1. Extend the rules fixtures to licensed full classes, spell lists and campaigns beyond the four encounter templates. Expand grid combat beyond two foes and add reactions, line of sight, death saves and more encounter balance tests.
2. Generalize the four-site graphs and irregular hex outlines, use layered modular art and audio assets, and provide content tooling with export validation. Preserve old snapshots with explicit migrations.
3. Add encrypted authenticated transport, seat recovery, host controls and contention handling before public Internet play. Verify join and restore behavior under dropped packets and interrupted saves.
4. Benchmark real Vulkan weights on a 16 GB RX 7800 XT. Test latency, sampling fidelity and peak memory before publishing profiles. Add richer model selection, KV reuse and a hardware-aware work queue.
5. Extend the searchable checkpoint picker with a visual branch tree and retention controls. Evaluate indexed event retrieval only if rolling context proves insufficient. Test multi-hundred-hour campaigns and recovery after abrupt shutdown.
6. Package a redistributable build with a license ledger and runtime checks for GitHub and Steam. No storefront upload or release signing is configured.
