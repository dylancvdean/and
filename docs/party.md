# Adventurers and encounters

Each of the four sites has an optional encounter. Select **Challenge** to roll initiative. The host rolls for the foe and every member, including companions. The highest total acts first, with seat ID breaking ties. The foe acts automatically. Each conscious adventurer gets one action per round. Only the active adventurer can spend resources or flee on behalf of the group.

| Role | Starting HP | AC | Trained skills | Focus ability | First-level spell |
| --- | ---: | ---: | --- | --- | --- |
| Guardian | 13 | 16 | Athletics, Survival | Rally restores 1d6 + 1 HP per ally and guards | None |
| Mage | 8 | 12 | Arcana, Investigation | Burst deals 3d6 damage, halved on a DC 13 Dexterity save | Shimmer deals 3d4 + 3 damage automatically |
| Healer | 10 | 14 | Medicine, Insight | Mend restores 1d8 + 3 HP to the ally with the lowest fraction of HP | Ward halves each ally's next hit this encounter |

**Attack** rolls d20 + proficiency + the primary ability modifier against the foe's AC. A natural 1 misses, a natural 20 doubles the damage dice. **Guard** draws the next enemy action to the first guarding member and imposes disadvantage. **Potion** consumes a tonic and restores 2d4 + 2 HP. Downed allies skip their turns until healed. After a defeat or retreat they recover 1 HP. The story and perilous presets adjust foe AC and attack bonuses by −2 and +2 respectively.

The fen's glass eel can poison a character who fails a DC 12 Constitution save after taking damage. Poisoned characters roll attacks, initiative and ability checks with disadvantage. Saving throws are unaffected. A short rest lets a wounded adventurer spend one Hit Die plus their Constitution modifier to heal. A long rest restores health, focus and spell slots for the entire party, clears poison and recovers half the maximum Hit Dice rounded down, with a minimum of one. The game currently allows long rests without advancing an eight-hour clock.

Each victory grants 300 XP, a tonic and a tide charm to every member, and refreshes health, focus and slots. Equip one charm outside combat for +1 AC. Level thresholds are 300, 900 and 2,700 XP. Four unique encounters provide enough XP to reach level three.

## Implementation boundaries

The rules module implements a subset of the 2014 fifth-edition mechanics associated with [SRD 5.1](https://www.dndbeyond.com/srd). The original role templates use the [standard array and advancement thresholds](https://www.dndbeyond.com/sources/dnd/basic-rules-2014/step-by-step-characters) and fixed background bonuses. Tests cover [ability modifiers and checks](https://www.dndbeyond.com/sources/dnd/basic-rules-2014/using-ability-scores), [Poisoned](https://www.dndbeyond.com/sources/dnd/basic-rules-2014/appendix-a-conditions), and [Hit Die recovery](https://www.dndbeyond.com/sources/dnd/basic-rules-2014/adventuring). This implementation includes no copied rule text, creature records or spell descriptions.

Lantern Reach supplies its own roles, loot, foes, spells, encounter rewards, focus economy, guard targeting, rescue and rest shortcuts. Encounters currently have a single shared target and fixed positions. Grid movement during combat, range, reactions, death saves, higher spell levels and complete class progression remain outside this subset.

- `rules/fifth.gd` supplies rolls and attacks. `rules/fifth_character.gd` supplies scores, skills, saves, slots and recovery.
- `game/party.gd` supplies game data, actor creation, legal actions, turn processing and state validation. `Party.upgrade(s)` adds missing sheets to legacy v2 members. Partially present sheets fail validation.
- `Party.resolve` mutates a candidate supplied by the authority and consumes the host's injected RNG. Illegal commands return an empty string without consuming dice. Initiative and conditions survive save/load. Exact roll replay requires the same RNG state.
- Run `godot --headless --script tests/party.gd` from the project root. The tests include a four-site campaign that compares outcomes before and after JSON serialization using matched RNG state.
