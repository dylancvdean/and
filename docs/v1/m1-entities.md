# Milestone 1: Unified Entity, Actor & Item Foundation

> The standalone campaign schema below is historical. Expedition and Simulation share one version 5 save. See [the current architecture](../architecture.md).

**Status:** Scoped & Locked  
**Depends on:** None (foundational clean-slate v5 schema)

---

## 1. Core Architectural Shift

M1 replaces the legacy Lantern Reach prototype model (separate `party`, 1-per-site `residents`, ephemeral `combat` foes, string inventories, hardcoded `SHOP_ITEMS`, and `if s.has("story")` branches) with a **single unified Entity-Component world model** built for SRD 5.1/5.2 (CC-BY-4.0).

### Archiving Lantern Reach
- Move legacy Lantern Reach code and content (`reach.gd`, `survey.gd`, `Quests.WEBS`, `shore`, `pearl`, `tide gate`, `court/quay/archive/fen` assumptions) out of the active engine into an archive or remove from the v5 runtime path.
- Clean **v5 save schema** with no v1–v4 migration baggage.
- Every campaign—whether launched from a built-in preset or custom prompt config—runs on the exact same unified engine.

---

## 2. Unified Actor Schema (`s.actors`)

Every creature in the world—player characters, active companions, camp companions, town NPCs, guards, merchants, and monsters—is an `Actor` in `s.actors[actor_id]`.

```json
{
  "id": "actor_001",
  "name": "Rowan",
  "species": "human",
  "control": "player",          // "player" | "companion" | "npc"
  "seat": "host",               // player seat ID if control == "player", else ""
  "faction_id": "party",
  "disposition": "allied",      // "allied" | "friendly" | "neutral" | "wary" | "hostile"
  "site_id": "site_tavern_01",
  "at": 56,                     // hex tile ID (-1 when off-map / at camp)
  "facing": 0,                  // hex edge 0..5 for vision cones & stealth
  "alive": true,
  "downed": false,
  "in_camp": false,
  "bio": "Ex-harbor watchman carrying a debt.",
  "appearance": {"sprite": "human_fighter", "tint": "5bccbf", "portrait": ""},
  "voice": "profile1",
  "sheet": {
    "classes": [{"id": "fighter", "subclass": "", "level": 1}],
    "level": 1,
    "xp": 0,
    "background": "soldier",
    "abilities": {"str": 16, "dex": 12, "con": 14, "int": 10, "wis": 12, "cha": 10},
    "hp": 12,
    "max_hp": 12,
    "temp_hp": 0,
    "hit_dice": {"d10": 1},
    "speed": 30,                // feet (6 hexes at 5ft/hex)
    "senses": {"darkvision": 0},
    "proficiencies": {
      "skills": ["athletics", "intimidation", "perception", "survival"],
      "expertise": [],
      "saves": ["str", "con"],
      "armor": ["light", "medium", "heavy", "shield"],
      "weapons": ["simple", "martial"]
    },
    "spellcasting": {
      "ability": "",
      "slots": {},              // {"1": {"cur": 2, "max": 2}, ...}
      "cantrips": [],
      "known": [],
      "prepared": [],
      "concentration": ""       // active spell_id or ""
    },
    "resources": {},            // {"second_wind": {"cur": 1, "max": 1, "rest": "short"}}
    "conditions": [],
    "death_saves": {"success": 0, "fail": 0}
  },
  "equipment": {
    "main_hand": "inst_01",
    "off_hand": "inst_02",
    "ranged": "inst_03",
    "armor": "inst_04",
    "head": "",
    "cloak": "",
    "gloves": "",
    "boots": "",
    "amulet": "",
    "ring_1": "",
    "ring_2": ""
  },
  "inventory": ["inst_05", "inst_06"],
  "gold_gp": 15,
  "merchant": null,             // optional {"markup": 1.0, "buys": ["all"], "restock_days": 3}
  "schedule": [],               // phase-based target sites/hexes (wired in M3)
  "ai_profile": "balanced"      // tactical archetype for companions/NPCs
}
```

### Party & Camp Roster
- `s.party_ids`: ordered array of up to **4 active party member `actor_id`s** traveling together (or split across sites).
- `s.camp_ids`: **unlimited array** of recruited companion `actor_id`s waiting at camp, swappable during camp/rest (BG3-style).
- Recruiting any willing NPC simply updates `control = "companion"`, `faction_id = "party"`, and adds their `actor_id` to `s.party_ids` (or `s.camp_ids` if 4 active)—preserving their exact stats, equipment, inventory, and Chronicle history.

---

## 3. SRD 5e Items, Equipment & Economy (`rules/items.gd`, `s.items`)

Items are first-class instances in `s.items[inst_id]` referencing a data-driven SRD catalog (`rules/items.gd`), with optional per-instance overrides (magic bonuses, custom names, inscriptions, charges).

### Equipment Slots (BG3 Paper Doll)
`main_hand`, `off_hand` (shield, light off-hand weapon, or torch/lantern), `ranged` (quick-swap bow/crossbow), `armor`, `head`, `cloak`, `gloves`, `boots`, `amulet`, `ring_1`, `ring_2`.

### Derived Combat Math (Replaces Hardcoded Class Tables)
- **AC:** Computed deterministically from `armor` + `off_hand` (shield `+2`) + DEX modifier (uncapped for Light/Unarmored, capped `+2` for Medium, `0` for Heavy) + item/spell bonuses.
- **Weapon Attacks:** Computed from equipped `main_hand` / `ranged` weapon dice, damage type (`slashing | piercing | bludgeoning | ...`), properties (`finesse`, `light`, `heavy`, `two_handed`, `versatile`, `thrown`, `ammunition`, `reach`, `loading`), ability modifier, and proficiency bonus.
- **Currency & Encumbrance:**
  - Single clean currency: **Gold Pieces (`gold_gp`)**.
  - Weight cap: **`STR * 15` lbs** (BG3-style; exceeding triggers `Encumbered` speed penalty / disadvantage).
  - Stackable items (arrows, rations/camp supplies, potions, torches) track `qty`.

### Item Categories
`weapon`, `armor`, `shield`, `accessory`, `consumable`, `scroll`, `key`, `quest`, `supply` (camp supplies for long rests), `tool` (thieves' tools, healer's kit), `junk` (trade goods/valuables).

---

## 4. Unified Scene Entities (`Props`, `Portals`, `Corpses`, `Surfaces`)

Each site `s.sites[site_id]` stores:

- **`props`** (`Dictionary` of `prop_id -> Prop`):
  - `id`, `kind`, `label`, `at` (hex), `tags` (`container`, `lockable`, `destructible`, `flammable`, `light_source`, `readable`, `trap`, `climbable`, `door`, `furniture`, `corpse`), `hp`, `max_hp`, `ac`, `locked_dc`, `key_id`, `trap_dc`, `trap_effect`, `lit`, `open`, `broken`, `contents` (array of `item_inst_id`s), `gold_gp`, `text` (readable note/book/inscription), `owner_faction` (for theft/crime checks in M3).
- **`portals`** (`Dictionary` of `portal_id -> Portal`):
  - `id`, `label`, `at` (hex), `to_site`, `to_tile`, `locked_dc`, `key_id`, `hidden_dc`, `discovered`, `kind` (`door | gate | stairs | trapdoor | road | passage`). No 4-exit limit.
- **`surfaces`** (`Dictionary` of `hex_id -> Surface`):
  - Ground/air hazard overlays (`water`, `oil`, `fire`, `ice`, `acid`, `poison_cloud`, `web`, `darkness`, `fog`) with `turns_left` and `source_dc` (populated and combo-resolved in M4; schema reserved in M1).

### Corpses & Real Merchant Trade
- When any Actor dies (`alive = false`), they remain on their hex as a **lootable corpse** (or drop a corpse container) holding their real `inventory`, `equipment`, and `gold_gp`.
- Merchants trade directly from their own `inventory` and `gold_gp`—buying an item moves that exact instance into the buyer's pack and transfers GP; selling moves the player's item into the merchant's stock.

---

## 5. Files & Module Boundaries

| File | Responsibility |
|---|---|
| `rules/items.gd` | Data-driven SRD 5.1/5.2 weapons, armor, shields, adventuring gear, consumables, tools, and AC/damage derivation. |
| `rules/srd_classes.gd` | Data-driven SRD class/species/background definitions (initial core set in M1, expanded in M4). |
| `engine/entities.gd` | Schema validation & atomic helpers for `Actor`, `Prop`, `Portal`, `Item`, weight/encumbrance, equip/unequip, loot, trade. |
| `game/campaign.gd` | Replaces `expedition.gd` Lantern Reach coupling; clean v5 state root (`version = 5`, `actors`, `party_ids`, `camp_ids`, `items`, `sites`, `active_site`, `clock`, `chronicle`, `factions`, `quests`, `presets`, `secrets`). |

---

## 6. M1 Exit Criteria & Automated Test Gates

1. **Multi-Actor Scene Test:** A single site hosts 4 active party members + 4 distinct NPCs (innkeeper, merchant, guard, patron) simultaneously on distinct hexes with independent stat blocks, dispositions, and inventories.
2. **Paper-Doll & Derived Math Test:** Equipping Chain Mail + Shield sets AC to 18; equipping Rapier uses DEX (finesse) vs Longsword using STR; exceeding `STR * 15` lbs applies `Encumbered`.
3. **Corpse & Container Looting Test:** Defeating an NPC/monster leaves their equipped weapon, armor, pack items, and GP lootable on the hex; unlocking and looting a chest transfers real item instances without duplication.
4. **Real Merchant Trade Test:** Buying/selling transfers exact item instances and GP between actor and merchant; hostile merchants refuse trade.
5. **Camp Roster Swap Test:** Recruiting a 5th companion places them in `camp_ids`; swapping a camp companion into `party_ids` preserves all stats, gear, and Chronicle identity.
6. **Zero Legacy Leakage Test:** Full headless validation passes with zero references to `court`, `quay`, `archive`, `fen`, `pearl`, `shore`, or `survey`.
