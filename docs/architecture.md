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

The pretrained model continues a transcript preceded by the public guide. The mediator proposes layouts, operations and summaries. The host resolves recognized resident actions, terrain scouting and inspectable marks before narration. Unsupported attempts receive an explicit no-change result. The narrator cannot award supplies, conditions or gold through prose. NPC directions can still establish new travel routes. Asking the DM records a turn but does not create routes. Even the fast narration mode buffers a single draft for grounding review. Review remains probabilistic.

For a gift, the mediator selects a recipient on the acting character's tile and an amount of gold or an unequipped item instance. The host builds a confirmation from current names and IDs. Only after the player confirms does the host recheck location, ownership and affordability and submit a transfer to the effect executor. The executor stages a whole plan and its random draws together. Callers remain responsible for permission and game-specific constraints. Players cannot submit raw effect plans.

A freeform attempt can also propose up to three ordered steps using real item IDs, local actor IDs and hexes. Supported steps give an item, treat a wound, return stolen goods, pour oil or ignite a nearby hex. Theft takes a separate action. The host presents the exact sequence, rechecks the turn and all resources on confirmation, then resolves it on a private candidate. A rejected sequence leaves inventory, initiative and random draws unchanged. A combat sequence spends the actor's turn.

Residents have persistent health, class and conditions keyed by person ID. During a confrontation the encounter owns current HP. A defeated witness yields at one HP, without clearing the site's encounter or dropping monster loot. Recruitment transfers the person's injuries, equipment and stock. Witness checks use the local hex grid and line of sight. A successful hidden theft uses up hiding. A witnessed offense offers payment, persuasion, surrender or a fight. Surrender costs eight hours and returns the stolen item when still held. Paying a fine leaves the missing property unresolved.

Before DM narration, the host applies environmental and witness effects, updates leads, advances world events and schedules, then indexes observed changes. Fire and oil decay over turns. Wounded residents and stolen goods open leads tied to actual health and ownership. Recovery and restitution close those leads. Lost property and death can fail them. Public facts record a source. Mutable observations have a subject and supersede earlier observations even on archived pages. Past receipts remain historical evidence.

Version 5 stores one campaign. Expedition owns turn resolution. Party members and residents own their character data, world places hold surfaces, and loadouts reference item instances by ID. Simulation builds temporary rules sheets for actions and the 2D client from those records. Kits, loot, purchases and gifts use item instances. The host checks ownership and action availability before consuming a single unit. Character creation perks and campaign charms remain on the party record. Model views combine both sources. Loading an older save migrates its inventory, site effects, clock and episodic memory, including each Loom branch. The old cached character sheets are discarded.

Basic attacks use the equipped main hand against adjacent targets and the ranged slot at distance when present. The normal weapon range is measured in hexes. Prepared combat spells retain their class range. The party panel separates those spells from supported exploration casts. Both spend the same slot pool. In combat, a typed cast and its action button run the same prepared technique against the current target. Exploration casts use the supported utility, healing and surface effects. Guidance adds a d4 to the next skill check, and a hidden attacker gains advantage on the first weapon strike.

The Rest buttons and typed rest commands use the same party reducer. A short rest takes one hour and spends a hit die. A long rest takes eight hours, resets the party’s two short rests and costs 40 supplies. The host spends shared supplies first, then supplies carried at the current site. Only members at that site recover. The campaign clock advances for everyone.

The client draws the hex board and dice in 2D. Dice animation presents a host roll and never chooses its value.

Each settled turn contributes public Table results to episodic recall, excluding bare walks and no-change responses. The journal retains the original dialogue and narration. Only successful disclosures populate the clue list. Older saves keep their quest ledgers and journal, but historical used flags alone cannot establish which clues were actually learned.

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
