# Milestone 4: Full Tactical 5e Combat & Environmental Simulation

**Status:** Scoped & Locked  
**Depends on:** [M1: Unified Entity, Actor & Item Foundation](m1-entities.md), [M2: Composable Effect Grammar](m2-orchestration.md), [M3: Living Scenes & Escalation](m3-living-scenes.md)

---

## 1. Full 5e Action Economy & Party Control

- **True Turn Resources:** Every combatant's turn tracks:
  - `movement_ft` (from `sheet.speed`, modified by Difficult Terrain, Prone stand-up, Dash, Encumbrance)
  - `action` (1 per turn; Extra Attack / Action Surge / Haste add attacks/actions cleanly)
  - `bonus_action` (1 per turn — off-hand two-weapon attack, Cunning Action, Healing Word, Misty Step, Rage, Bardic Inspiration, Shove/Potion rules)
  - `reaction` (1 per round, resets at start of own turn — Opportunity Attacks, *Shield*, *Counterspell*, *Hellish Rebuke*, *Uncanny Dodge*, Protection)
  - `free_interaction` (1 per turn — draw/sheathe weapon, open unlocked door, pull lever)
- **Split Movement:** Moving never ends a turn, and taking an Action/Bonus Action never forfeits unused movement.
- **BG3-Style Direct Control + AI Autopilot:**
  - In solo play, the player directly controls all active party members in combat by default.
  - Any companion can be toggled to **AI Autopilot** (per-companion toggle, useful for faster fights or letting a companion act in character).
  - In LAN/online multiplayer, each player controls their claimed seat(s) and any companions assigned to them.

---

## 2. Hybrid Combat: Zero-Latency 5e Actions + Freeform AI DM Stunts

- **Standard Tactical Actions (0ms LLM latency):**
  - `Attack` (melee/ranged/off-hand), `Cast Spell`, `Dash`, `Disengage`, `Dodge`, `Help` (grant advantage or stabilize), `Hide`, `Ready`, `Shove` (prone or push off ledge), `Grapple`, `Throw` (weapon, potion, alchemist's fire, grease bottle, crate, or light creature), `Use Object`.
  - Narration on routine combat hits/misses is optional/concise (or streamed asynchronously) so combat stays brisk.
- **Freeform Tabletop Combat Stunts (via M2 Effect Grammar):**
  - Players can type creative mid-combat maneuvers (*"I cut the chandelier rope to drop it on the bandits"*, *"I flip the oak table for three-quarters cover"*, *"I kick the burning brazier onto the oil slick"*).
  - The Instruct Turn-Plan maps the stunt to an Action or Bonus Action cost, required skill check / enemy saving throw, and atomic `game/effects.gd` mutations (prop destruction, surface creation, damage, prone/restrained conditions).

---

## 3. Stealth, Lighting, Surprise & Surfaces

- **Per-Hex Lighting:** Every hex computes `bright`, `dim`, or `darkness` from time-of-day (outdoors) and active `light_source` props/torches/spells. Darkvision upgrades darkness→dim and dim→bright within radius.
- **Stealth & Surprise:**
  - Taking **Hide** (in dim light, darkness, or cover outside direct enemy sightlines) rolls Stealth vs. enemy Passive Perception.
  - Attacking from hidden grants **Advantage** and, when initiating combat against unaware foes, triggers a **Surprise** round (surprised enemies cannot act or take reactions on round 1).
- **Elemental Surfaces & Destructible Environment:**
  - Surfaces (`water`, `oil`, `fire`, `ice`, `acid`, `poison_cloud`, `web`, `darkness`, `fog`) apply deterministic entry/turn-start effects and elemental combos:
    - `fire` + `oil` / `web` → explosive ignition + `Burning`
    - `cold` + `water` → `ice` (DEX save or `Prone`)
    - `lightning` + `water` → `electrified` AoE damage
    - `water` + `fire` → `steam_cloud` (obscurement)
  - Props with `destructible` tag (barrels, doors, barricades, bridges, support pillars) have HP/AC and react to weapon/spell damage.

---

## 4. Full SRD 5.1/5.2 Core Ruleset (Level Cap 12, Data-Driven)

All character-build data lives in declarative data tables under `rules/` (zero hardcoded class math in `game/`):

- **All 12 SRD Classes** (with **2 subclasses each** unlocking at L1–L3, level cap **12**):
  - Barbarian, Bard, Cleric, Druid, Fighter, Monk, Paladin, Ranger, Rogue, Sorcerer, Warlock, Wizard.
  - Multiclassing support optional/clean via `sheet.classes` array; ASI or **Feats** at levels 4, 8, 12 (plus Fighter 6, Rogue 10).
- **Core SRD Species/Ancestries:** Human, Elf, Dwarf, Halfling, Dragonborn, Gnome, Half-Elf, Half-Orc, Tiefling (with speed, darkvision, resistances, innate spells/traits).
- **Spells (Cantrips + Tiers 1–6, Combat & Out-of-Combat):**
  - Full **Concentration** tracking (auto-breaks on casting another concentration spell or failing CON save `max(10, floor(dmg/2))` on damage).
  - Real **AoE Hex Targeting** (sphere, cone, line, cube) with cover and friendly-fire rules.
  - **Out-of-Combat Utility & Social Spells** wired directly into world/prop/dialogue systems: *Mage Hand*, *Light*, *Guidance*, *Minor Illusion*, *Thaumaturgy*, *Detect Magic*, *Disguise Self*, *Charm Person*, *Identify*, *Speak with Animals*, *Fog Cloud*, *Grease*, *Misty Step*, *Invisibility*, *Knock*, *Pass without Trace*, *Darkness*, *Detect Thoughts*, *Speak with Dead*, *Fly*, *Counterspell*, *Revivify*, *Dimension Door*, *Polymorph*.
- **SRD Monster Catalog (`rules/monsters.gd`):** CR-tiered bestiary (bandits, guards, cultists, goblins, skeletons, wolves, oozes, ogres, mages, knights, dragons, etc.) that the World Seeder and Encounter Generator instantiate as full `Actor` records.

---

## 5. Campaign Clock & Rest Economy

- **Real Time Tracking (`s.clock`):** Tracks `day`, `hour`, `minute` (6 seconds per combat round, ~1 minute per exploration action, travel time between sites).
- **Short Rest (1 hour):** Advances clock 1 hour, allows spending Hit Dice + CON mod, refreshes short-rest class resources (Action Surge, Second Wind, Warlock Pact Slots, Ki, Wild Shape, Channel Divinity, Bardic Inspiration L5+). Capped at 2 short rests per long rest.
- **Long Rest (8 hours + Camp Supplies):** Consumes Camp Supplies (e.g., 40 supply units for a 4-person party), transitions to the **Camp** scene (allowing party roster swaps and companion camp conversations from M3), advances the world clock 8 hours, triggers offscreen faction/world simulation ticks, and restores HP, spell slots, and half max Hit Dice.

---

## 6. M4 Exit Criteria & Automated Test Gates

1. **Action Economy & Control Test:** Split movement before and after Attack + Bonus Action + Reaction (Opportunity Attack & *Shield*) all resolve cleanly; toggling AI Autopilot hands a companion's combat turn to the tactical planner.
2. **Freeform Combat Stunt Test:** Typing *"I kick the burning brazier onto the oil slick"* spends an Action, rolls Athletics, ignites the oil surface, damages enemies in the blast, and persists the fire surface.
3. **Stealth, Lighting & Surprise Test:** Hiding in dim light + attacking an unaware guard grants Advantage and applies `Surprised` for Round 1.
4. **Surface & Concentration Test:** *Grease* + *Firebolt* explodes and ignites; taking damage while concentrating on *Hold Person* triggers a CON save and drops the spell on failure.
5. **Out-of-Combat Spell Test:** Casting *Knock* unlocks a locked portal; *Invisibility* allows walking past a guard unseen; *Guidance* adds +1d4 to an inline dialogue Persuasion check.
6. **12-Class Progression & Rest Test:** All 12 classes level 1→12 cleanly with subclass features, spells, and feats; Long Rest consumes Camp Supplies, advances `s.clock` by 8 hours, and ticks offscreen faction agendas.
