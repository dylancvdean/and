# v1 Plan: Open-Ended BG3-Grade AI-DM RPG

This document defines the first-principles product vision, an honest audit of the current codebase against that vision, and the concrete architectural and milestone plan to reach **v1**.

---

## 1. First Principles: What This Game Is Supposed to Be

The target is a **Baldur's Gate 3–style tactical tabletop RPG** where the world is just as physically and socially interactive in-engine, but **completely open-ended** through dual-model AI DM orchestration (untuned Base model for grounded tabletop narration + Instruct model for structured intent, adjudication, and world-state proposals).

**No unforced compromises** means refusing both halves of the usual AI-RPG failure mode:
- **Refusing hallucinated prose RPGs**, where the AI says you found a flaming sword or killed the captain, but the engine has no sword and the captain is still standing there.
- **Refusing over-constrained menu RPGs**, where fear of hallucination locks the world into canned buttons, 1 NPC per room, hardcoded 4-step quests, and generic "attempt" checks that leave no real mark on the world.

Four non-negotiable invariants define the v1 architecture:

1. **One Unified World Simulation.** Every character (PC, companion, townsperson, guard, monster), object, container, door, light source, and ground surface is a first-class entity in the same spatial simulation. There is no separate "combat arena" versus "narrative room"—stealing from a merchant, shoving a guard off a pier, casting *Firebolt* at an oil barrel, or insulting a faction leader all happen in the same world and escalate seamlessly.
2. **Composable Effect Grammar, Not Hardcoded Menus.** The Instruct model should not merely route text into a tiny list of bespoke verbs. It should compose **host-validated atomic transactions** (skill checks, item transfers, lock/door state changes, surface creation, disposition shifts, combat initiation, quest beat creation) so *any* creative player action produces durable mechanical consequences without ever letting a model bypass 5e rules.
3. **Base for Voice, Instruct for Structure, Engine for Truth.** Keep the strict separation of powers already proven in this repo: deterministic host reducers and injected RNG own every number, roll, position, and save; Instruct proposes structured state transitions and reviews grounding; Base writes evocative, non-assistant prose grounded in engine facts.
4. **Emergent Campaigns, Not Reskinned Templates.** Authored adventures (like Lantern Reach or XML packs) are content modules built *on top of* the engine—not assumptions baked into core reducers, quest files, or UI. An open campaign invented at session zero must generate its own locations, cast, factions, items, and quest webs from the premise and evolve them from play.

---

## 2. Honest Assessment: Where We Are vs. Where We Fall Short

### Where We Are Already Strong (Keep & Build On)

| Area | Current Reality | Evidence in Repo |
|---|---|---|
| **Authority & Grounding** | Authoritative host, deterministic RNG, schema validation before commit, atomic saves, content-addressed journal paging, context compaction on HTTP 413. | `main.gd`, `engine/store.gd`, `engine/memory.gd` |
| **Dual-Model Narration Quality** | Base + Instruct pipeline with defect filters (ghost NPC, dead resident, mechanical leak, n-gram repetition, ramble), Adaptive Best-of-2, and grounding review (~99% defect-free across 100-turn gauntlets). | `game/director.gd`, `tools/last_gauntlet_v2_report.md` |
| **State Loom & Branching** | Authoritative state-tree branching, turn replay, Creative Mode checkpoints. A genuine superpower unique to an AI-DM engine. | `engine/loom.gd`, `game/expedition.gd` |
| **World Ledger & Offscreen Sim** | Append-only `Chronicle` facts, rumor propagation across site hops, faction standing & agenda clocks, person identity separated from post occupancy, clarification loop for ambiguous intent. | `game/chronicle.gd`, `game/factions.gd`, `game/people.gd`, `game/rulings.gd` |
| **Spatial & Party Core** | Staggered hex grid with LOS, half/three-quarters/total cover, 5ft/10ft elevation, stairs/climb/ledge edges, jump/climb, ledge push + fall damage, flanking, opportunity attacks, death saves, split-party travel, LAN multiplayer. | `game/board.gd`, `game/party.gd`, `rules/fifth.gd` |
| **Local-First Inference** | Hardware-aware tier selection, MLX (Apple Silicon) + llama.cpp GGUF (Windows/Linux), model provisioning UI, external OpenAI-compatible endpoints. | `inference/launcher.py`, `inference/serve.py`, `inference/gguf.py` |

### Where We Are Falling Short (The Gaps Blocking v1)

| Domain | Current Limitation | Why It Breaks the Vision |
|---|---|---|
| **1. Freeform World Mutation** | `Rulings.adjudicate` rolls against a flat `12 + adjustment` DC; `Rulings.extract` can *only* nudge rapport by ±1 or drop a 20-char inert `"mark"` on the ground. | Creative player actions almost never change actual game state (can't steal, give, break, ignite, bribe, unlock, recruit dynamically, or trigger combat). |
| **2. Single-NPC Static Scenes** | Every site has exactly **one** resident locked to `scene.keeper`. Routines (`ROUTINES`) are flavor strings only. Residents have no stat blocks, inventories, gold, or combat presence. | Taverns, markets, camps, and keeps feel empty. You cannot talk to multiple patrons, pickpocket a guard, heal a wounded bystander, or fight a resident on the grid (killing a resident is currently a single skill check!). |
| **3. Arcade-Style Combat** | Combat starts only via a per-site **Challenge** button spawning 1–4 hardcoded biome foes (`STORY_FOES`). One action immediately ends the turn and forfeits remaining movement. No bonus actions, reactions (except Guardian L7), concentration, AoE hex targeting, stealth/surprise, surfaces, or out-of-combat spellcasting. | Feels like a minigame bolted onto exploration rather than BG3's seamless tactical sandbox. |
| **4. Thin 5e Rules & Zero Loot Depth** | 6 custom classes, level cap 8, 15 spells (no cantrips, no utility/social spells), no races/feats/subclasses. Weapons and armor don't exist as items—AC and damage die are hardcoded by class. Equipment is 1 accessory + 1 charm + 6 consumables. Long rests don't advance time or cost supplies. | Character builds, loot discovery, bartering, and tactical problem-solving hit a shallow ceiling within the first hour. |
| **5. Hardcoded Quest Webs & Topology** | Open "Story" campaigns still inject one of 3 hardcoded 4-step quest templates (`Quests.WEBS`: notice board → wounded scout → cellar trapdoor → crossroads). World backbone still assumes `court/quay/archive/fen` and 4 exits per site (`SIDES = 4`). Shops have 5 static items. | Inventing a custom campaign still funnels the player into the same pre-canned tavern cellar quest. |
| **6. Companion & Dialogue Depth** | Companion conversations (`Companions.converse`) are hardcoded 1-liners with no AI generation. Residents store only 1 last exchange per player. No inline BG3-style Persuasion/Deception/Intimidation/Insight checks in dialogue. | Companions feel like silent combat bots; dialogue lacks the tabletop tension of social rolls and multi-party banter. |
| **7. Inference Latency & Memory** | Turns make 3–8 sequential LLM calls (`interpret` → `adjudicate` → `propose` → `narrate × 2` → `review × 2` → `judge` → `extract` → `discover`), rebuilding prompts from scratch (no KV reuse) and waiting for full completion (no streaming). Long-term memory is a single 1,000-char summary + 2 verbatim turns. | ~5–15s blocking latency per turn breaks flow; long campaigns lose fine-grained promises, NPC quirks, and plot threads. |
| **8. Presentation & Coupling** | `client/view.gd` (2,062 lines) renders procedural polygons and still references Lantern Reach primitives (`court`, `pearl`, `gate`, `keeper`, `shore`). No dice-roll visualization, dialogue staging, AoE/vision previews, or full inventory/spellbook UI. | Doesn't yet deliver the tactile clarity and visual richness expected of a BG3-style RPG. |

---

## 3. Locked v1 Product & Architectural Pillars

These decisions are locked across all seven milestones:

- **Ruleset:** Full **SRD 5.1/5.2 core** (CC-BY-4.0)—all **12 classes** (2 subclasses each), core species, feats/ASI, **level cap 12**, real weapons/armor/damage types, cantrips + leveled spells (tiers 1–6), Concentration, AoE hex targeting, and out-of-combat utility/social spells.
- **Zero Legacy Scaffolding:** Archive Lantern Reach completely (`court/quay/archive/fen`, `pearl`, `tide gate`, `shore`, `survey`, `Quests.WEBS`). Clean **v5 save schema** with no legacy migration baggage.
- **Campaign Presets & Secret Seeding:** Campaigns are defined by **5-role editable prompt presets** (DM Narrator, Rules/Turn Planner, World & Secret Seeder, NPC/Companion Voices, Offscreen World Simulator) with inline user documentation. Before Turn 1, Instruct seeds a private **DM Secrets** dossier (`s.secrets`, hidden by default with an optional Peek/Edit toggle).
- **Hardware & Model Target:** Designed **high-end local (128 GB+ Apple Silicon) & remote API first**, with clean degraded fallback schemas for smaller local GPUs.
- **Configurable Grounding & Streaming:** Per-campaign runtime-switchable grounding modes (`balanced` default, `stream_async`, `stream_fast`, `strict`) paired with SSE token streaming and KV-cache prefix reuse.
- **2.5D Presentation:** **Godot 3D world** (modular 3D prefabs + on-demand custom parametric layouts, dynamic lighting, free 360° orbit/zoom/pitch with interior wall cutaway) + **billboarded 2D sprite characters**, with spotlight craft on the **3D tactile Dice Tray** and **BG3-style Dialogue Stage**.
- **Party & Combat Control:** **4 active party members + unlimited camp roster**; BG3-style direct player control in combat with per-companion **AI Autopilot** toggle; hybrid zero-latency standard 5e actions + freeform AI DM combat stunts via the Effect Grammar.
- **Multiplayer & Release:** Full **LAN + Internet-ready encrypted multiplayer** (DTLS/TLS, invite codes, seat recovery, co-op dialogue eavesdropping) and signed desktop builds (macOS, Windows, Linux).

---

## 4. Phased v1 Roadmap (Detailed Milestone Specs)

Each milestone is independently shippable and closes with automated headless + live test gates. Click any milestone for its complete locked specification:

1. **[M1: Unified Entity, Actor & Item Foundation](v1/m1-entities.md)** — Archive Lantern Reach, clean v5 schema, unified `s.actors` registry (4 active + unlimited camp roster), BG3 paper-doll equipment + GP + `STR * 15 lb` weight, SRD items, unified `props`/`portals`/`surfaces`, lootable corpses, real merchant stock.
2. **[M2: Composable Effect Grammar, Prompt Presets & Inference Pipeline v2](v1/m2-orchestration.md)** — 5-role editable Campaign Presets, Session-Zero DM Secret Seeding (`s.secrets`), unified Instruct Turn-Plan + host-validated `game/effects.gd` (with bounded improvisation), SSE streaming, KV-prefix caching, and 4 runtime-switchable grounding modes.
3. **[M3: Living Scenes, Inline Dialogue Checks, Witness/Crime & AI-Voiced Companions](v1/m3-living-scenes.md)** — Multi-NPC populated sites with schedules, free-text + dynamic tagged dialogue suggestions with inline dice checks, full BG3 crime loop (Persuade / Bribe / Surrender-Jailbreak / Fight), seamless grid-combat escalation, and proactive AI-voiced companions with interjections & personal quests.
4. **[M4: Full Tactical 5e Combat & Environmental Simulation](v1/m4-tactical-5e.md)** — Full Action / Bonus Action / Reaction / Movement economy, direct party control + AI Autopilot toggle, hybrid 0ms 5e buttons + freeform AI DM combat stunts, Stealth/Lighting/Surprise, elemental surfaces & destructible props, all 12 SRD classes (L12), out-of-combat spells, and time-advancing Short/Long Rests with Camp Supplies.
5. **[M5: Generative World, Quest Engine & Long-Horizon Memory](v1/m5-world-and-memory.md)** — 25–40 modular 3D prefabs + on-demand custom parametric synthesis, open-ended Region Graph with dynamic expansion & road encounters, emergent multi-solution Quest Graph, and 3-tier memory (unlimited disk-indexed Chronicle + living Entity/Faction/Quest Dossiers + BM25/tag Episodic Retrieval).
6. **[M6: 2.5D Client, Tactile Dice & Dialogue UX](v1/m6-client-25d.md)** — Godot 3D world + billboarded sprite characters, free orbit camera with interior wall cutaway, 3D animated Dice Tray (stacking bonuses, Advantage/Disadvantage, Space skip), BG3-style Dialogue Stage, full paper-doll inventory/sheet/spellbook, tactical AoE/LOS/vision-cone overlays, local neural TTS hook & soundscapes.
7. **[M7: Hardening, Encrypted Multiplayer & v1 Release](v1/m7-release.md)** — DTLS/TLS LAN + Internet multiplayer, invite codes, seat recovery, co-op dialogue eavesdropping, visual State Loom tree, crash-recovery & 100-hour soak tests, cross-platform hardware benchmarks, and signed macOS/Windows/Linux builds with CC-BY-4.0 SRD license ledger.

---

## 5. Explicit Anti-Goals (Guardrails)

- **No LLM-direct state mutation.** Models propose; the deterministic host validates and commits.
- **No prose-only "fake agency."** If a player steals a key, breaks a door, or kills a guard, the engine state must reflect it—or the action must fail cleanly.
- **No unforced template leakage.** Custom campaigns never silently fall back to legacy quests, cellar keys, or 4-room graphs.
- **No regression on determinism, offline-first play, or Loom branching.** Every new system must serialize cleanly and replay deterministically under an injected RNG.
