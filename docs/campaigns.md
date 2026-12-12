# Campaign library

Run `./play.sh` to enable local model drafting, or run the Godot project directly to play with authored content. Select **New campaign**. Give the save a unique identifier. The save name stays separate from the campaign title.

![Campaign editor](campaign.png)

| Starting point | What you know at the table |
| --- | --- |
| The Fourth Shadow | An astronomer offers silver to investigate a fourth shadow climbing the observatory. |
| The Price of Ash | Buyers are competing for discoveries on a newly reopened caravan route. |
| Summer Above the Snow | A gardener offers a fresh peach in the frozen mountains. |
| Start from scratch | Write a situation, choose a landscape and supply an optional title. |
| Lantern Reach | An authored ferry rescue with a survey and a courier quest. |
| Harbor of Moths | The XML variation of the ferry adventure with an interactive lamp. |

The first three starts draw on raw Inkling Base samples. They range from a specific offer to a single unexplained encounter. No scripted objective or gate blocks travel in these campaigns. Edit a classic opening to take it into free exploration. Leave it untouched for its original mechanics. The editor keeps separate changes to each template until you leave the screen. Starting a game stores the chosen premise in that save.

## Drafting

Enter a few words or a full paragraph, then choose **Draft with base model**. You can also start blank. A raw completion continues a D&D 5e session-zero transcript. Review the suggestion below the editor. **Use this draft** copies it into the editable premise. You can keep rewriting or ask for another suggestion. The limit is 1,200 characters. A draft may make assumptions about the party, so review it before launch.

With live narration selected, the base model also sketches possible locations and residents. The instruction model proposes structured entries. The host checks names, fields, lengths and uniqueness. Failed entries can be replaced independently with authored content. Scripted play uses a distinct cast for each original template and a general cast for custom text. The public premise, shared biographies and recent actions can be sent to the selected inference endpoints. Keep private DM notes separate.

## Build your party

![Starting companions and backgrounds](roster.png)

Select **Fill party** for a hero and three AI companions. Click a portrait or card to edit that character. Uncheck **Include this AI companion** to leave a seat open for a friend or later recruit. Switching between **Campaign premise** and **Build your party** preserves the roster. Each character needs a distinct name. The coat, voice, background and public backstory (up to 240 characters) are saved per character.

### Abilities and classes

Start with the standard array or select **Roll 4d6**. Each of six rolls discards its lowest die. Hover over a base score to see the dice. **Roll active party** replaces the scores of everyone currently included. Rolls are unlimited before launch. **Auto-assign** rearranges the six scores by class priority. To assign them yourself, open one score and select the ability to swap with. Gold numbers show final scores and modifiers after class bonuses. Watch HP, initiative and attack bonuses update as you make changes.

These four adventure classes use a limited set of 5e mechanics and original abilities. All start with two focus points.

| Class | Main ability | Range in hexes | Focus ability |
| --- | --- | --- | --- |
| Guardian | STR | 1 | Rally restores party health and draws attention. |
| Mage | INT | 6 | Burst deals magic damage with a Dexterity save for half. |
| Healer | WIS | 4 | Mend restores health to the ally with the lowest fraction of HP. |
| Ranger | DEX | 7 | Volley deals 2d6 plus the Dexterity modifier, minimum 1. |

### Spells and equipment

Mages and Healers prepare two spells. Uncheck one to select a replacement. **Shimmer** deals 3d4 + 3 damage in range. **Ward** halves the next hit on each ally. **Renew** restores 2d8 + 2 HP to the most wounded ally. Each cast consumes a slot. Level one casters start with two slots, replenished on a long rest.

Choose an accessory that stays equipped alongside any earned charm. The iron brooch adds 1 AC, the heart pendant adds 2 maximum HP and the hawk ring adds 1 to attack rolls. The field kit holds one tonic and one focus draught. The medic kit has two tonics and the mystic kit has two draughts. Tonics restore 2d4 + 2 HP. Draughts recover one focus. Use them from the action bar when the corresponding resource is low.

Existing characters keep their original stats, items and spells. Full customization applies to the starting roster. Later recruits use class defaults.

### Backgrounds

| Background | Additional trained skill |
| --- | --- |
| Scout | Perception |
| Diplomat | Persuasion |
| Performer | Performance |
| Historian | History |
| Courier | Acrobatics |
| Naturalist | Nature |

## Exploration

Scroll or pinch to zoom. Drag with the right or middle button to pan. **Fit** returns to the full board. Hover over a point of interest or open **Region** for its name. Click to act or type a request. Search a chest or extract a crystal, then offer a shard at a shrine to restore focus. Tents and fruit trees restore health. Fires restore focus. Inscriptions reveal residents' intentions. Each use persists across visits.

The wider boards use three authored outlines with randomized obstacles and 16 discoveries per location. Each open campaign has four connected sites and one persistent resident per site. The model can change the fiction, names and motives. The current renderer draws from a fixed set of landscapes, props and interaction types. Existing saves retain their earlier boards. XML room layouts retain their original boundaries.
