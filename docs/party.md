# Adventurers and encounters

Each of the four sites has an optional encounter. Select **Challenge** to roll initiative. The host rolls separately for each foe and every member, including companions. The highest total acts first, with seat ID breaking ties. Foes act automatically. Each conscious adventurer gets one action per round. Only the active adventurer can spend resources or flee on behalf of the group.

The archive and fen start with two opponents. At average party level 3 a ranged hexer joins those encounters. At level 5 the other sites gain a hexer and a brute, and the archive and fen gain a fourth foe. Higher party levels also increase foe health, accuracy and armor. The closest visible foe is selected at the start of your turn, with ties retaining the previous selection. Select any living foe to redirect attacks, offensive spells and **Advance**. Selection costs no movement or action. A defeated foe leaves the map and initiative order immediately. Rewards apply once after the last foe falls.

### Movement and reach

Click free tiles before choosing an action. Each turn starts with six tiles of movement. Multiple clicks spend the same budget, which also survives a save and reload. You can cross a friendly tile but cannot finish on it. All foes and rocks block movement. Resolving an action ends the turn and forfeits unused movement.

Ranged attacks require line of sight. Terrain that hides part of a target gives half (+2 AC) or three-quarters (+5 AC) cover; total cover prevents targeting the foe with an attack. High ground can improve ranged accuracy. Support abilities reach the whole party. If the foe is out of reach, **Advance** automatically approaches and ends the turn. Moving by hand lets you act afterward.

Foes have different movement speeds and attack ranges. They pursue a reachable guard first, otherwise the nearest conscious party member, breaking ties by initiative. Leaving melee reach gives enemies or allies a chance to make one opportunity attack before their next turn. **Disengage** prevents these attacks. **Shove** knocks an adjacent foe prone; **Push** moves it one hex directly away and applies fall damage if it drops off a ledge.

| Role | Starting HP | AC | Trained skills | Focus ability | First-level spell |
| --- | ---: | ---: | --- | --- | --- |
| Guardian | 13 | 16 | Athletics, Survival | Rally restores 1d6 + 1 HP per ally and guards | None |
| Mage | 8 | 12 | Arcana, Investigation | Burst deals 3d6 damage, halved on a DC 13 Dexterity save | Shimmer deals 3d4 + 3 damage automatically |
| Healer | 10 | 14 | Medicine, Insight | Mend restores 1d8 + 3 HP to the ally with the lowest fraction of HP | Ward halves each ally's next hit this encounter |

**Attack** rolls d20 + proficiency + the primary ability modifier against the foe's AC. A natural 1 misses, a natural 20 doubles the damage dice. **Guard** draws enemy attention and imposes disadvantage. **Potion** consumes a tonic and restores 2d4 + 2 HP. At 0 HP, allies roll death saves on their turns: three successes stabilize them, while three failures make them Fallen and unhealable until the fight ends. A natural 20 restores 1 HP. Adjacent allies can stabilize via Medicine; Healers instead restore 1 HP. A defeat or retreat leaves downed allies at 1 HP. The story and perilous presets adjust foe AC and attack bonuses by −2 and +2 respectively.

The fen's glass eel can poison a character who fails a DC 12 Constitution save after taking damage. Poisoned characters roll attacks, initiative and ability checks with disadvantage. Saving throws are unaffected. A short rest lets a wounded adventurer spend one Hit Die plus their Constitution modifier to heal. A long rest restores health, focus and spell slots for the entire party, clears poison and recovers half the maximum Hit Dice rounded down, with a minimum of one. The game currently allows long rests without advancing an eight-hour clock.

Each victory grants 300 XP, a tonic and a tide charm to every member, and refreshes health, focus and slots. Equip one charm outside combat for +1 AC. Levels advance through 8. Mages and Healers unlock spell tiers 2–4 at levels 3, 5 and 7; Paladins unlock tier 2 and martial classes gain Extra Attack at level 5. Rogue Sneak Attack scales with level and Rogues gain Expertise at level 6. At level 7 Guardians can spend their reaction to reduce damage to an adjacent ally. Use the Party panel to prepare unlocked spells outside combat.

## Implementation boundaries

The rules module implements a subset of the 2014 fifth-edition mechanics associated with [SRD 5.1](https://www.dndbeyond.com/srd). The original role templates use the [standard array and advancement thresholds](https://www.dndbeyond.com/sources/dnd/basic-rules-2014/step-by-step-characters) and fixed background bonuses. Tests cover [ability modifiers and checks](https://www.dndbeyond.com/sources/dnd/basic-rules-2014/using-ability-scores), [Poisoned](https://www.dndbeyond.com/sources/dnd/basic-rules-2014/appendix-a-conditions), and [Hit Die recovery](https://www.dndbeyond.com/sources/dnd/basic-rules-2014/adventuring). This implementation includes no copied rule text, creature records or spell descriptions.

Lantern Reach supplies its own roles, loot, foes, spells, encounter rewards, movement costs, attack ranges, focus economy, guard targeting, rescue and rest shortcuts.

- `rules/fifth.gd` supplies rolls and attacks. `rules/fifth_character.gd` supplies scores, skills, saves, slots and recovery.
- `game/party.gd` supplies game data, actor creation, legal actions, turn processing and state validation. `Party.upgrade(s)` adds missing sheets to legacy v2 members. Partially present sheets fail validation.
- `Party.reachable` lists legal destinations. `Party.move` applies one path to a host-side candidate, returning that path and the resulting movement report. Legacy encounters load with a fresh movement allowance on the active turn.
- `Party.foes` returns copies of living foe records in stable ID order. `Party.focus` reports the current selection. `Party.target` checks the acting member and target ID before switching the active foe record. Existing single-foe encounters stay single when loaded.
- `Party.resolve` mutates a candidate supplied by the authority and consumes the host's injected RNG. Illegal commands return an empty string without consuming dice. Initiative and conditions survive save/load. Exact roll replay requires the same RNG state.
- Run `godot --headless --script tests/party.gd` from the project root. The tests include a four-site campaign that compares outcomes before and after JSON serialization using matched RNG state.
