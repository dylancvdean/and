# Lantern Reach region v1

Finish the ferry quest in the court, stand on the gate and travel to the quay. The east bank leads to the indoor archive and the west bank to the fen. Use Explore once in each location to assemble the survey. All four scraps resolve the dispute between the guilds. The survey and local encounters progress independently.

## Generation and travel

`await World.initialize(s, models)` adds a public region premise, location names, competing guilds and the first visited site to the candidate state. The live path uses base text and a structured proposal. Missing or unusable proposals select the authored region. The topology is an authored branching route. The court gate determines the positions of paired crossings. The host generates each additional room only when entering it for the first time. The layout validator rejects proposals that overlap or obstruct a reserved portal. Authored fallback maps use the same tile contract.

`World.public_view(s)` exposes the active location, its neighboring destinations, survey progress and visible evidence. For travel, move the actor to the tile in `exits[destination]` and call `await World.travel(s, destination, models)` outside combat. The whole party arrives at the reciprocal tile. The court keeps its original gate tile even in migrated campaigns. The active room lives in the main state. Each inactive room stores layout, inventory, gate and encounter flags in its own away record. The caller commits the candidate and appends the returned public narrative. An empty result means rejection.

## Time away

One campaign turn is the time unit. A return visit triggers one retrospective simulation with elapsed turns, recent events, keeper and guild goals, the previous private event and location state. Only the latest private explanation is retained per site. The structured model can choose a single outward sign. Lanterns and silence affect the description. Shelter restores one HP to each wounded, conscious traveler. The host writes the visible text from a fixed vocabulary and never copies private drafts into the snapshot. Invalid proposals use a deterministic sign. Faction pressure from the ledger overrides the model's sign (see below).

## World ledger and factions

`s.chronicle` (`game/chronicle.gd`, version 1) is an append-only list of facts. Each fact has an id, a turn, a kind, actors, a target resident, a site, a faction, an item, a cause id, public text, a source (`engine`, `model`, `world` or `migration`) the list of sites that have heard it, and the list of sites where the company has already been told it. A rumor that reaches a site after a visit is told on the next visit, once. Facts are capped at 400. Resident fates are kept separately, mapping each post to the names of everyone who died holding it, so trimming never revives the dead.

- **Engine writes.** `Campaign.turn` and `ai_turn` take a digest before the turn. `Campaign.settle` then records first visits, explores, victories, resolved leads, marks and new dynamic places.
- **Model writes.** After a successful `attempt` whose wording means kill, harm or aid, `Chronicle.propose` asks for `{"kind","target"}`. `Chronicle.check` rejects unknown, absent or already-dead targets, intents the player did not state, and duplicates. Without a model, the target comes from names in the player's text.
- **Consequences** happen in `Chronicle._apply`. A killing marks the fate, moves the victim's faction three steps toward hostility and nudges its rivals. It also opens a blood-price lead that `/amends` (20 gold crowns) resolves. Harm and aid shift faction standing and personal rapport by one step. A victory warms the faction that holds the site. A post never stays empty: the next scheduled tick at the site puts a successor in the dead resident's role and records a `succession` fact. That keeps barter, talk and quests available, including the Lantern Reach keeper.
- **Readers.**
  - The director gets established facts, faction stances and the dead in narration and intent prompts, and rejects narration that brings a dead resident back on stage.
  - Residents get the facts heard at their site, their allegiance, a daily routine and the dead list. Faction hostility makes their rapport colder, a hostile faction refuses barter, and allied factions give a discount.
  - Quests open and close leads from facts.
  - Arriving somewhere reports rumors that reached it since the last visit.

`s.factions` (`game/factions.gd`) holds four factions: `folk`, `guild`, `rival` and `threat`. Each has a name, a goal, a standing from -5 to 5, a power, an agenda clock, home sites and members. New dynamic places join the faction of the site they branch from.

## Scheduled simulation

Every site has a due turn in `chronicle.agenda`. Its interval is `2 + 3 × hops` from the company, so nearby sites tick often and far ones rarely. `Chronicle.advance` runs after each committed turn on at most three due sites. A tick spreads up to three recent public rumors one hop outward. It also advances the agenda clock of the faction that holds the site. Uncleared sites held by a non-hostile faction advance the threat instead. A completed agenda writes a private `agenda` fact and leaves pressure (`unrest`, `aid` or `watch`). That pressure sets the sign on the next return. Threat agendas open a lead that an engine victory closes. Because the cost per turn is fixed, the six-place cap is gone. Full hubs pass new places to the nearest site with a free edge, up to 64 dynamic places.

Older saves migrate in `Campaign.upgrade`. Visited places, explores, cleared sites and resolved leads become `migration` facts, and factions and the agenda are created.

Run `godot --headless --script tests/world.gd` for generated layouts, invalid model proposals, reciprocal travel, persistence, privacy and survey checks. Run `tests/chronicle.gd` for the ledger, factions, proposal validation, rumors, scheduling, migration and scaling.
