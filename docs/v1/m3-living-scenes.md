# Milestone 3: Living Scenes, Inline Dialogue Checks, Witness/Crime & AI-Voiced Companions

**Status:** Scoped & Locked  
**Depends on:** [M1: Unified Entity, Actor & Item Foundation](m1-entities.md), [M2: Composable Effect Grammar & Inference Pipeline v2](m2-orchestration.md)

---

## 1. Multi-NPC Living Scenes & Schedules

- **Populated Sites:** Every location hosts a realistic cast of Actors in `scene.actors` (e.g., an innkeeper, 2–4 patrons, a shady contact, and a watchman in a tavern; sentries, archers, and a captain in an outpost; multiple specialized vendors in a market).
- **Spatial Schedules:** Each NPC has a phase-based schedule (`dawn`, `day`, `dusk`, `night`) specifying their target `site_id`, hex/zone, and activity. As the campaign clock advances, NPCs move between posts, open/close shops, patrol routes, and sleep—making time of day tactically relevant (sneaking into a shop at night vs. bartering by day).
- **Per-NPC Conversation Memory:** Replace the legacy single-exchange `contacts[actor]` stub with a compact per-NPC **Relationship & Memory Dossier**: known facts about the party, promises made/broken, rapport (`-5..+5`), disposition (`allied | friendly | neutral | wary | hostile`), and secret-reveal flags tied to `s.secrets`.

---

## 2. BG3-Style Dialogue & Inline Skill Checks

When conversing with any NPC, the player gets **both** complete open-ended freedom and tactile tabletop affordances:

- **Free-Text Input + Dynamic Suggested Angles:**
  - The player can type *anything* they want to say or do mid-conversation.
  - Alongside the input, the Instruct planner offers **2–3 contextual suggested angles** tagged with relevant skills, abilities, classes, or species when applicable (e.g. `[Persuasion]`, `[Deception]`, `[Intimidation]`, `[Insight]`, `[Wizard · Arcana]`, `[Rogue · Sleight of Hand]`).
- **Inline Visible Dice Rolls:**
  - Whether triggered by free text or a suggested angle, social/lore checks resolve *inside* the conversation via the deterministic host rules (`rules/fifth.gd`), surfacing the d20 roll, modifiers, advantage/disadvantage, Guidance/Bless bonuses, and DC before the NPC responds.
  - Passing or failing a check executes real `game/effects.gd` state mutations (unlocking a secret from `s.secrets`, handing over a key/item, lowering merchant prices, shifting faction standing, or triggering hostility).
- **Seamless Action-to-Combat Escalation:**
  - Attacking an NPC, failing a critical Deception/Intimidation check against a hostile target, or refusing to back down transitions **immediately on the same hex grid** into turn-based initiative with that NPC and their nearby allied faction members—never resolving violence against a healthy NPC as an abstract single skill check.

---

## 3. Witness, Stealth & Full Crime Loop

Every owned prop (`owner_faction`), locked door/chest, restricted zone, and NPC participates in a deterministic **Witness & Crime** check:

- **Detection:** Theft, pickpocketing, lockpicking owned containers, trespassing, vandalism, or assault checks nearby Actors' line-of-sight, facing/vision cones, lighting (`bright | dim | darkness`), and hearing radius.
- **Unseen Crimes:** Succeed silently! The item/gold transfers without alerting anyone—though an owner noticing a missing heirloom or broken lock on a later schedule tick can raise suspicion and spawn a Chronicle rumor/investigation fact.
- **Witnessed Crimes (Full BG3 Confrontation Loop):**
  1. The witness (or nearest allied guard) immediately halts exploration and opens a **Confrontation Dialogue** naming the crime and culprit.
  2. The player can choose (or type freely):
     - **Talk your way out** (`Persuasion`, `Deception`, or `Intimidation` check scaled to crime severity + faction standing).
     - **Pay fine / Bribe** (transfers real GP + returns stolen goods if fined).
     - **Surrender → Jail / Captivity State** (party member is disarmed/confined in the local gaol/cellar, creating a real **jailbreak / lockpick / bribe-the-guard / ally-rescue** gameplay loop!).
     - **Refuse / Attack** → immediate grid combat with the witness and alerted allied guards in radius.

---

## 4. Proactive AI-Voiced Companions

Replace the hardcoded 1-liners in `game/companions.gd` with full AI-orchestrated companions:

- **AI-Voiced Conversations:** Talking to any companion on the road or at camp uses the **NPC & Companion Voices** model role grounded in their `bio`, class/species, approval score (`-10..+10`), personal memories, and recent Chronicle facts.
- **Contextual Interjections:** During key NPC dialogues, moral dilemmas, or faction choices, up to 1–2 nearby companions with strong opinions can automatically deliver a crisp **1-line in-character interjection** (budgeted into the dialogue turn so it doesn't stall pacing) that can even unlock a follow-up check or sway the NPC.
- **Expanded Approval & Personal Quests:**
  - Approval reacts to rich Chronicle fact categories (`mercy`, `cruelty`, `theft`, `honesty`, `aid`, `betrayal`, `sacrifice`, `discovery`, `quest_choice`) filtered by each companion's personality traits.
  - Hitting approval milestones (high trust or deep friction) unlocks **personal companion quest threads** and dedicated **camp scenes** during long rests.

---

## 5. M3 Exit Criteria & Automated Test Gates

1. **Inline Dialogue Check Test:** Persuading an NPC with a visible d20 roll reveals a secret from `s.secrets` and transfers a real key item; failing Intimidation drops disposition and initiates grid combat with the NPC + nearby guards.
2. **Crime Loop Test (Unseen vs. Witnessed):** Pickpocketing out of LOS succeeds silently; pickpocketing in LOS triggers confrontation; testing all 4 branches (Persuade, Bribe, Surrender→Jailbreak, Fight) passes deterministically.
3. **Schedule & Time Test:** Advancing the campaign clock moves a merchant from their market stall to their quarters and locks the shop door.
4. **Companion Interjection & Camp Scene Test:** A live/mocked scenario verifies an AI-voiced companion interjects during a moral dilemma, shifts approval on the player's choice, and references that exact event during a camp conversation.
