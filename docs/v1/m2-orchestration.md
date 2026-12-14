# Milestone 2: Composable Effect Grammar, Prompt Presets & Inference Pipeline v2

**Status:** Scoped & Locked  
**Depends on:** [M1: Unified Entity, Actor & Item Foundation](m1-entities.md)

---

## 1. Campaign Presets & Session-Zero Secret Seeding

Campaigns are no longer hardcoded adventures. A **Campaign Preset** is a transparent, inspectable prompt configuration covering **5 editable model roles**, each paired with clear UI documentation explaining what it controls:

| Role | Model | What It Controls |
|---|---|---|
| **1. DM Narrator** | Base | Prose voice, sensory detail, tone, pacing, tabletop cadence (zero assistant-speak). |
| **2. Rules & Turn Planner** | Instruct | Freeform intent interpretation, DC calibration, composable effect planning, Rule-of-Cool leniency. |
| **3. World & Secret Seeder** | Instruct | Session-zero generation of the opening region, multi-NPC cast, factions, initial leads, and hidden DM secrets. |
| **4. NPC & Companion Voices** | Base / Instruct | Character dialogue style, regional dialect, companion banter & interjection cadence. |
| **5. Offscreen World Simulator** | Instruct | How factions advance agendas offscreen, consequences of time passing, rumor tone & escalation. |

### Preset Authoring & Sharing
- Ship 3–4 curated built-in presets (e.g., *Gritty Dark Fantasy*, *High-Magic Frontier*, *City of Intrigue*, *Blank Sandbox*) stored as clean JSON/TOML files users can duplicate, edit per-role, or create from scratch.
- **Session-Zero Secret Seeding:** Before Turn 1, the **World & Secret Seeder** reads the preset + party roster and generates a structured **Private DM Dossier** (`s.secrets`):
  - Hidden faction agendas & betrayals
  - True villain identities and motives
  - Buried clues, secret passages, and red herrings
  - Unrevealed NPC secrets (what each NPC is hiding and under what DC/condition they crack)
- `s.secrets` never enters the public client snapshot. At campaign setup, secrets are **hidden by default** so solo players aren't spoiled, with an optional **"Peek / Edit Secrets"** toggle for DMs/hosts who want to review or tweak them before launch.

---

## 2. Composable Effect Grammar (`game/effects.gd`)

Replace the narrow `Rulings.adjudicate` (flat DC 12) + `Rulings.extract` (`bond` ±1 or inert 20-char `mark`) with a **Unified Turn-Plan** returned by a single Instruct call.

### Turn-Plan Schema
```json
{
  "intent": "pickpocket_key",
  "clarification": null,
  "checks": [
    {
      "actor": "actor_001",
      "kind": "skill",          // "skill" | "ability" | "contested" | "save"
      "skill": "sleight of hand",
      "dc_tier": "medium",      // "trivial"(5) | "easy"(10) | "medium"(13) | "hard"(16) | "very_hard"(20)
      "contested_by": "npc_guard_1:perception",
      "rule_of_cool": "Uses the tavern brawl as cover (-2 DC)",
      "risk": "none"            // "none" | "minor"(1d4) | "moderate"(1d6) | "severe"(2d6)
    }
  ],
  "on_success": [
    {"op": "transfer_item", "item_id": "inst_key_01", "from": "npc_guard_1", "to": "actor_001"},
    {"op": "record_fact", "kind": "theft", "public": false, "summary": "Rowan lifted the cellar key from Guard Bram."}
  ],
  "on_failure": [
    {"op": "shift_disposition", "actor": "npc_guard_1", "delta": -2},
    {"op": "alert_witnesses", "radius": 6, "crime": "theft", "culprit": "actor_001"},
    {"op": "start_combat", "aggressors": ["npc_guard_1"]}
  ]
}
```

### Host-Validated Atomic Primitives
Every effect in `on_success` / `on_failure` (or unconditional `effects` when no check is needed) is validated and executed deterministically by `game/effects.gd`:
- **Items & Bounded Improvisation:** `transfer_item`, `drop_item`, `pickup_item`, `consume_item`, `equip_item`, `transfer_gold`, `spawn_common_item` (bounded improvisation: Instruct may conjure common/improvised SRD gear up to ≤10 gp value when justified by a successful check; magic items, rare loot, and arbitrary gold remain strictly engine-gated).
- **Props & Environment:** `set_prop_state` (open/close/lock/unlock/light/extinguish/disarm/break), `damage_prop`, `create_surface`, `clear_surface`, `reveal_hidden` (secret door/trap/clue/passage).
- **Actors, Social & Combat:** `move_actor`, `push_actor`, `apply_condition`, `remove_condition`, `shift_rapport`, `shift_disposition`, `shift_faction`, `alert_witnesses`, `start_combat`, `end_combat`, `recruit_actor`, `open_barter`.
- **World & Progression:** `advance_time` (minutes/hours), `unlock_portal`, `discover_site`, `update_quest`, `record_fact`.

### Absolute Host Invariants
- Instruct **cannot** arbitrarily kill a healthy combatant (harming/attacking an NPC escalates into real attack/combat resolution), grant unbudgeted XP, conjure magic items, bypass a locked DC without a roll or key, or resurrect dead actors.
- Invalid or out-of-bounds sub-effects are rejected or clamped deterministically before commit.

---

## 3. Inference Pipeline v2, Streaming & KV Reuse

Collapse the legacy 6–8 serial LLM calls per turn into a **2-step pipeline**:

1. **Unified Instruct Turn-Plan (1 call):** Classifies intent, handles clarification, selects check DCs/skills, and composes `on_success` / `on_failure` effects in one structured JSON response (designed for high-end local 30B+ / API models, with a simplified fallback schema for smaller local GPU tiers).
2. **Deterministic Host Resolution (0ms):** Validates the plan, rolls dice via injected RNG, executes atomic effects, updates Chronicle/entities, and builds grounded narration facts.
3. **Streamed Base Narration (1 call):** Streams tokens over SSE from `inference/serve.py` (MLX) and `inference/gguf.py` (llama.cpp) directly into the client journal/dialogue box.
4. **KV-Cache Prefix Reuse:** Keep the prompt prefix byte-stable across consecutive turns in the same scene (Preset Guide + Stable Campaign Dossier + Scene Header), appending only turn deltas so MLX and llama.cpp reuse the KV cache instead of re-prefilling from token 0.

### Configurable Grounding Modes (Per-Campaign, Runtime-Changeable)
Exposed at campaign creation, persisted in the save, and switchable anytime in Settings:

| Mode | Behavior |
|---|---|
| **`balanced` (Default)** | Stream Base narration immediately on low/medium turns (with fast <1ms deterministic defect checks); buffer + run Instruct grounding verification on high-stakes turns (combat kills, major state changes, quest pivots). |
| **`stream_async`** | Always stream Base immediately; run an async post-turn Instruct grounding audit that flags or softly regenerates contradictions via Loom if one slips through. |
| **`stream_fast`** | Always stream Base immediately with fast deterministic checks only; rely on player-triggered Loom/Regenerate if prose drifts. |
| **`strict`** | Buffer + run Instruct grounding verification on every turn (maximum safety, higher latency). |

---

## 4. M2 Exit Criteria & Automated Test Gates

1. **Preset & Secret Seeding Test:** Creating a campaign from a custom 5-role prompt preset generates a valid `s.secrets` dossier hidden from the client snapshot; toggling "Peek/Edit" exposes and saves host edits cleanly.
2. **Effect Transaction Test:** Deterministic unit tests verify every atomic primitive in `game/effects.gd`, including rejection of illegal effects (instant-killing healthy NPCs, spawning magic items, bypassing locks without keys/rolls).
3. **Freeform Play Live Gauntlet:** Open-ended actions (stealing a key, bribing a guard, prying an iron bar as an improvised crowbar, breaking a crate, extinguishing a torch, attacking an NPC to trigger grid combat) produce durable persisted state changes.
4. **Streaming & KV-Prefix Test:** SSE streaming delivers first narration token in <2.5s on recommended tiers; all 4 grounding modes (`balanced`, `stream_async`, `stream_fast`, `strict`) work and switch cleanly at runtime.
