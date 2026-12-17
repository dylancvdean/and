# Milestone 6: 2.5D Client, Tactile Dice & Dialogue UX

> The 3D design below is historical. Keep the 2D hex client and draw the dice tray with Godot Controls.

**Status:** Historical proposal
**Depends on:** [M1](m1-entities.md) – [M5](m5-world-and-memory.md)

---

## 1. 2.5D World Architecture (Godot 3D World + Sprite Characters)

Replace the monolithic 2D procedural renderer (`client/view.gd`) with a clean, decoupled **Godot 3D (`Node3D`)** 2.5D presentation layer that consumes only generic v5 entity/site snapshots (zero adventure-specific coupling):

- **3D Environments & Modular Prefabs:**
  - Real 3D hex/tile terrain with multi-tier elevation (`0ft`, `5ft`, `10ft`, `15ft`), stairs, ledges, walls, doors, windows, furniture, and dynamic 3D lights (`OmniLight3D` / `SpotLight3D` for hearths, torches, lanterns, arcane glows, and time-of-day directional sun/moon lighting).
  - **Free Isometric Camera:** Smooth 360° orbit, zoom, pan, and pitch tilt, with automatic **interior wall cutaway** so rooms never occlude the party or interactive props.
- **Billboarded Sprite Characters & Tokens:**
  - Crisp, expressive 2D illustrated character/NPC/monster sprites (`Sprite3D` billboarded cleanly to the camera) with subtle idle breathing, directional flip, hit-flash, cast/attack lunges, death/prone states, and ground shadows/base rings showing disposition (`allied | friendly | neutral | hostile`) and active turn.
- **3D Surface & Spell VFX:**
  - Distinct visual overlays & particles for `fire`, `oil`, `water`, `ice`, `acid`, `poison_cloud`, `web`, `darkness`, and `fog`, plus projectile arcs and floating combat damage/condition callouts.

---

## 2. Tactile 3D Dice Tray (Spotlight Feature)

Make every meaningful check feel like rolling real polyhedral dice at a tabletop:

- **3D Animated Dice Tray Overlay:**
  - Triggered on skill checks, saving throws, contested rolls, and inline dialogue checks.
  - Displays the **Target DC**, the **rolling actor & skill**, and **interactive bonus badges** (ability mod, proficiency/expertise, *Guidance* +1d4, *Bless* +1d4, Bardic Inspiration, Rule-of-Cool DC discount) that visually animate/stack onto the rolled d20 total.
  - Supports **Advantage / Disadvantage** (rolls two physical 3D d20s side by side, highlighting the kept die and dimming the discarded one), plus dramatic **Natural 20 / Natural 1** flourishes.
  - **Instant-skip:** Clicking or pressing `Space` snaps the roll immediately to its authoritative host result so fast players are never slowed down.

---

## 3. BG3-Style Dialogue Stage (Spotlight Feature)

- **Focused Staging:** Entering conversation gently frames the camera toward the speakers and brings up a clean **Dialogue Stage** without losing spatial awareness of the 3D scene.
- **Portraits, Mood & Interjections:**
  - Displays speaker portrait, name, role, faction badge, and disposition/rapport indicator.
  - Streams live NPC/DM text token-by-token (respecting the campaign's grounding mode).
  - Shows **Companion Interjection** cards when a party member chimes in, plus approval shift toasts (`Aelric approves` / `Vex disapproves`).
- **Hybrid Input Bar:**
  - 2–3 clickable Instruct-suggested angles with clear skill/class/species tags (`[Persuasion]`, `[Insight]`, `[Wizard · Arcana]`) directly above an always-ready **free-text input** for anything the player wants to say or attempt.
  - Clicking a tagged check (or submitting a persuasive/deceptive free-text line) launches the **3D Dice Tray** inline before the NPC reacts.

---

## 4. Tactical Overlays & Full RPG Interfaces

Split the UI into focused, modular scenes under `client/`:

- **Tactical Map Overlays:**
  - Movement path preview showing remaining feet/hexes, difficult terrain, jump/climb markers, and opportunity-attack warning rings.
  - Weapon range rings, **AoE hex templates** (sphere, cone, line, cube) highlighting affected targets & friendly fire, LOS/cover pips (`+2` / `+5` / blocked), and **enemy vision cones** when sneaking.
- **Hotbar & Action Economy Bar:**
  - Clear visual pips for `Action` (green), `Bonus Action` (amber), `Reaction` (purple), `Movement` bar, `Spell Slots` by tier, and `Concentration` badge.
  - Quick-toggle for per-companion **AI Autopilot** in combat and melee/ranged weapon swap.
- **Character Sheet, Paper-Doll Inventory & Spellbook:**
  - Full BG3-style paper-doll equipment slots, live AC/attack/weight (`STR * 15 lb`) readout, drag-and-drop loot/container/corpse/merchant trade screens, spell preparation & class progression (level-up wizard with subclass/feat/spell picks).
- **Quest Journal, Region Map & Preset Editor:**
  - Interactive Region Graph map with travel-time estimates, faction standings, and active quest leads.
  - Clean **Campaign Preset Editor** exposing all 5 model roles with inline explanations, custom preset creation, grounding-mode selector, and optional hidden **DM Secrets** peek/edit drawer.

---

## 5. Audio, Local Neural TTS & Soundscapes

- **Layered Soundscapes & SFX:** Contextual ambient beds (tavern hearth & murmur, rain, wind, crypt drips, forge) plus crisp foley SFX (3D dice clatter, sword steel, bow twang, spell impacts, door/chest locks, coin clink, footsteps).
- **Voice & TTS:** Upgrade OS TTS with an optional pluggable **local neural TTS** hook (e.g., Kokoro / Piper running locally) supporting distinct persistent voice profiles per NPC, companion, and DM narrator.

---

## 6. M6 Exit Criteria & Automated Test Gates

1. **Client Decoupling Test:** Zero references to legacy Lantern Reach entities or hardcoded quests anywhere in `client/`.
2. **2.5D Render & Camera Test:** Automated scene render checks (`tests/render.gd`) verify 3D prefab loading, wall cutaway, billboarded sprites, dynamic lighting, and surface VFX from 1280×720 to 4K.
3. **Dice & Dialogue Flow Test:** End-to-end UI tests verify inline dialogue check → 3D Dice Tray (with Guidance/Advantage + Space skip) → streamed NPC response → companion interjection.
4. **Inventory & Tactical Overlay Test:** Drag-and-drop equipping, merchant trade, corpse looting, AoE hex preview, and action-economy pip updates all reflect host snapshots accurately.
