# Lantern Reach region v1

Finish the ferry quest in the court, stand on the gate and travel to the quay. The east bank leads to the indoor archive and the west bank to the fen. Use Explore once in each location to assemble the survey. All four scraps resolve the dispute between the guilds. The survey and local encounters progress independently.

## Generation and travel

`await World.initialize(s, models)` adds a public region premise, location names, competing guilds and the first visited site to the candidate state. The live path uses base text and a structured proposal. Missing or unusable proposals select the authored region. The topology is an authored branching route. The court gate determines the positions of paired crossings. The host generates each additional room only when entering it for the first time. The layout validator rejects proposals that overlap or obstruct a reserved portal. Authored fallback maps use the same tile contract.

`World.public_view(s)` exposes the active location, its neighboring destinations, survey progress and visible evidence. For travel, move the actor to the tile in `exits[destination]` and call `await World.travel(s, destination, models)` outside combat. The whole party arrives at the reciprocal tile. The court keeps its original gate tile even in migrated campaigns. The active room lives in the main state. Each inactive room stores layout, inventory, gate and encounter flags in its own away record. The caller commits the candidate and appends the returned public narrative. An empty result means rejection.

## Time away

One campaign turn is the time unit. A return visit triggers one retrospective simulation with elapsed turns, recent events, keeper and guild goals, the previous private event and location state. Only the latest private explanation is retained per site. The structured model can choose a single outward sign. Lanterns and silence affect the description. Shelter restores one HP to each wounded, conscious traveler. The host writes the visible text from a fixed vocabulary and never copies private drafts into the snapshot. Invalid proposals use a deterministic sign. No background simulation runs between visits.

Run `godot --headless --script tests/world.gd` for generated layouts, invalid model proposals, reciprocal travel, persistence, privacy and survey checks.
