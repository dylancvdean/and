# Milestone 5: Generative World, Quest Engine & Long-Horizon Memory

> The 3D prefab proposal below is superseded by procedural hex layouts.

**Status:** Scoped & Locked  
**Depends on:** [M1: Unified Entity & Item Foundation](m1-entities.md), [M2: Orchestration & Presets](m2-orchestration.md), [M3: Living Scenes](m3-living-scenes.md), [M4: Tactical 5e](m4-tactical-5e.md)

---

## 1. Prefab-First + Custom-Parametric 2.5D Location Generator

To combine handcrafted visual quality with total open-endedness in the 2.5D 3D-world renderer:

- **Rich Prefab Library (`content/prefabs/`):**
  - 25–40 curated modular 3D architectural & wilderness prefabs (taverns, smithies, apothecaries, market plazas, watchtowers, gaols, noble manors, temples, crypt wings, sewers, caves, forest crossroads, cliff passes, docks, bandit camps, ancient ruins, camp clearings).
  - Each prefab defines real 3D geometry/walls, doors, windows (cover + LOS), multi-tier elevation (`0ft`, `5ft`, `10ft`, `15ft`), lighting sockets, portal anchors, and typed **population sockets** (`merchant_stall`, `hearth`, `guard_post`, `patron_seat`, `loot_niche`, `secret_hatch`, `ambush_ledge`).
  - When entering a site, the **World Seeder** picks the best-fitting prefab, selects material/lighting/weather skins, and populates its sockets with bespoke `Actors`, `Props`, `Portals`, `Containers`, and `Secrets` tailored to the campaign premise.
- **On-Demand Custom Layout Synthesis:**
  - When the fiction demands a bespoke space no prefab matches (e.g., *"a flooded glass observatory inside a giant ribcage"*), Instruct may opt into **Custom Layout Mode**, emitting a validated parametric blueprint (hex footprint, rooms/walls, elevation patches, stairs/climbs, portals, light sources, prop placements) built from modular 3D kitbash tiles and validated for reachability/return routes before commit.

---

## 2. Open-Ended Region Graph & Travel

- **Session-Zero Region Seeding:** From the campaign preset + `s.secrets`, the World Seeder creates:
  - 1 fully populated starting hub (e.g., town/inn/outpost/caravan)
  - 4–6 seeded regional landmarks on the **Region Graph** (each with a known public hook and hidden DM secret)
  - 3–5 active **Factions** with goals, power ratings, home sites, rival links, and offscreen agenda clocks.
- **Unbounded Dynamic Expansion:**
  - No 4-site or 4-exit cap. Following a rumor, reading a map, prying open a cellar trapdoor, or striking out into the wilds dynamically registers new sites and portals on the graph.
  - Traveling between distant sites advances `s.clock` realistically (hours/days), consumes rations if appropriate, ticks offscreen faction agendas, and can trigger **dynamic road encounters** (ambushes, travelling merchants, refugees carrying rumors, environmental hazards).

---

## 3. Generative Quest & Mystery Engine

Retire `Quests.WEBS` completely. Quests are **emergent, multi-solution state graphs** driven by the premise, `s.secrets`, and Chronicle facts:

- **Quest Schema (`s.quests[quest_id]`):**
  - `id`, `title`, `status` (`active | completed | failed | abandoned`), `giver_actor_id`, `faction_id`, `public_summary`, `secret_truth` (host-only, linked to `s.secrets`), `leads` (active clues/objectives with optional target `site_id`/`actor_id`), `history` (ordered journal beats).
- **Multi-Solution & Failure-Forward:**
  - Objectives are never hard-locked to a single prop verb. Killing a quest-giver, stealing the MacGuffin instead of earning it, exposing a conspiracy to a rival faction, or letting an offscreen faction clock expire all cleanly branch or resolve the quest via `game/effects.gd` (`update_quest`) and Chronicle observers.
- **Offscreen Simulation:**
  - Scheduled offscreen ticks (driven by the **Offscreen World Simulator** prompt role) advance faction clocks, propagate rumors hop-by-hop across the Region Graph, and materialize real world changes (new patrols, burned outposts, shifted faction control of a site, raised bounties)—not just 3 static flavor signs.

---

## 4. Three-Tier Long-Horizon Memory

Designed for 50–100+ hour campaigns without adding extra embedding-model VRAM:

1. **Tier 1 — Unlimited Disk-Indexed Chronicle Ledger:**
   - Remove the 400-fact cap. Keep active/recent facts in memory and archive older Chronicle pages to disk alongside content-addressed journal pages, indexed by `actor_id`, `site_id`, `faction_id`, `quest_id`, and `kind`.
2. **Tier 2 — Living Entity, Faction & Quest Dossiers:**
   - Each key NPC, companion, faction, location, and quest maintains a compact, host-persisted **Dossier** (≤400 chars) updated by Instruct only when a significant fact touches that entity—so prompts always know *who someone is to the party* without re-reading 500 turns of transcript.
3. **Tier 3 — BM25 + Entity-Tag Episodic Retrieval:**
   - Before every Turn-Plan and Narration call, a fast deterministic retriever (<5ms in GDScript) scores archived Chronicle facts and journal entries against the active site, present actors, active quests, and player input tokens, injecting the top 5–8 relevant historical beats into a dedicated `Recalled History:` prompt block.

---

## 5. M5 Exit Criteria & Automated Test Gates

1. **Prefab + Custom Synthesis Test:** Populating a tavern prefab produces valid 3D sockets, multi-NPC actors, and reachable portals; custom-synthesized parametric sites pass reachability and return-route validation.
2. **Zero-Template Custom Campaign Test:** Launching from a brand-new custom prompt preset creates a bespoke region graph, factions, `s.secrets`, and initial quests with zero hardcoded fallback strings.
3. **Failure-Forward Quest Test:** Killing a quest-giver or failing a faction clock cleanly mutates the quest graph and updates faction control/rumors without deadlocking.
4. **150-Turn Long-Horizon Recall Test:** A 150-turn live/simulated campaign accurately retrieves a Turn-5 promise made to an NPC when that NPC is revisited at Turn 145 via Tier-2 Dossier + Tier-3 BM25 retrieval.
