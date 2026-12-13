# Source interfaces and save schema

## Campaign v2

A first-slice v1 save migrates to v2 with its existing layout, pearl, journal and gate state. Migration creates the starting character and region. The server validates the full candidate before writing it. To preserve an original, launch with --branch-from=old --slot=new.

* **Client intentions** carry free text up to 500 characters, a selected landmark, a tile or −1, and the last seen turn. The server obtains the actor from its seat map. Profile credentials are random, stored locally and hashed in the campaign. They only provide continuity over a trusted connection.
* **Projection** includes the active scene, party sheets, visible marks, current turn, legal actions, recent journal, summary and known exits. Hidden scenes, private notes, seat claims, offscreen narratives and content class definitions stay on the server.
* **Layout** in this game has a name, three distinct landmark tile IDs (keeper, relic, gate) and up to twelve blocked cells on unshaped maps. The original 64 row-major cells use staggered hex geometry with odd rows offset east. Spawn 56 stays clear. The original waterfront extends through tile 107. New maps select one of three additional sets of spans in game/board.gd with 309, 318 or 330 cells and a limit of 48 blocked tiles. XML v1 keeps its original footprint. A derived room index prevents extra hex edges from bypassing authored doors. The general [XML content schema](content.md) supports additional roles and larger grids.
* **Turn processing** in game/expedition.gd copies the input, invokes a bounded operation, then returns state and path. Movement uses the grid directly. Combat advances by initiative. Party.resolve accepts only operations returned by Party.actions and uses an injected random number generator. The host limits consecutive companion actions before returning control to avoid an unbounded inference loop.
* **Travel** preserves the whole group. [World state](world.md) holds reciprocal reservations, inactive layouts, last-departure turns, per-location flags and private events. Discoveries persist independently of narration.
* **Narrative** uses generate(chat, prompt) and structured(prompt) on the configured provider. A rejected operation leaves the save unchanged. A narration failure after a valid ruling can leave a mechanical result in the journal with a notice. Rapport ranges from −3 to +3. A successful attempt can add one small mark at the actor's walkable location, up to eight per site. Once committed, the player can inspect it. Model text cannot grant XP, set HP, execute code or replace a scene.
* **Creative commands** revise the latest DM or keeper line on the local host only when --creative is present. /regenerate needs a live provider. The outcome and newer structured effect annotations remain intact. The author is responsible for consistency of manual prose edits.

## Extension paths

Author campaigns with --guide, --notes, an XML pack and the difficulty preset. Add a class by inheritance in a pack. Its actions appear on the current tile and can only change declared string properties. Content validation happens on load and before commit. See [Harbor of Moths](../content/harbor.xml).

A new ruleset can supply its own source module and game reducer. The existing role and combat implementation depends on a specific [fifth-edition subset](party.md). The engine modules stay neutral. To add a gameplay operation, update the game reducer's legal action list and validation, add deterministic success and rejection tests and expose the action to the client and mediator. Never evaluate model-supplied source.

## Tactical turns and campaign history

Party.reachable returns server-approved destinations. Party.move validates the path and consumes movement while retaining initiative. Movement has a separate journal revision so a reconnect can recover the remaining budget. Legacy encounters without a budget receive six movement points on upgrade. See [movement and reach](party.md).

Survey.initialize reserves a reachable landmark on each visited map. Survey.actions and Survey.resolve expose the [courier quest](survey.md) as ordinary validated choices. The mediator receives only the current public quest state.

Journal.search reads up to 512 public turns from a server-selected cursor and emits up to eight rows. The [history panel](history.md) uses separate read-only RPCs. Solo Creative Mode additionally exposes available checkpoint turns. The host validates the stored state and writes a fresh destination before switching to a new branch.

## Campaign entry and conversations

The graphical launcher emits the same arguments used for direct startup. Dedicated servers bypass it. The launcher uses `--new` with `--hero` and `--role` to reject occupied slots, or `--resume-slot` to reject missing saves. Campaign.upgrade migrates version 2 saves and Creative Mode checkpoints before validation. It preserves existing single-opponent fights and adds the resident cast to older saves.

Campaign.snapshot exposes `npcs` for the current site, `foes` for living opponents and `focus` for the selected opponent ID. Submit `/talk ID` on a resident tile to greet them or enter a question there. Only the host stores [personal conversation records](residents.md). Submit `/target ID` on your combat turn to change targets. A successful selection advances the shared revision and retains movement and initiative.

## Object interactions

The snapshot exposes interactions as records with an ID, display label, tile and legal verbs. The client can send `/use ID VERB` or choose **Walk here**. The host looks up the object again, checks the current revision and path, then commits movement and the interaction together. Combat blocks these commands. Local item requests, direct text commands and specific object tools from the mediator use the same game operations. The shared pack shows the party's quest items separately from personal equipment.

The default court gains the shoreline on upgrade. The saved `scene.shore` field tracks the rope at the wreck, carried by the party or rigged on the winch. Existing core coordinates and quest progress remain in place. Other locations and XML packs keep their own boundaries. The bank outline and two salvage landmarks are authored. The live model places central landmarks and obstacles.

## Movement presentation

A committed movement sends the path and the public party ID in `snapshot.mover` to each viewer. Clients with the matching start position animate that member over the previous snapshot, then present the new scene, inventory, journal and speech together on arrival. Further snapshots wait in order. The view emits `settled` when playback drains. Initial loads, reconnects without a matching start position and actions at the current tile display immediately. Animation never delays the host's commit.

## Expanded campaigns

New free-exploration saves store a validated `story` with a title, premise, biome and four site descriptions. The public snapshot exposes only title, premise and biome in `story`. Other site details are supplied as the party explores. For save compatibility the four keys remain court, quay, archive and fen. The sandbox graph connects the starting site directly to all three neighbors. Campaigns without a story retain the ferry rules.

The launcher passes a JSON seed as `--story` and a JSON array as `--lineup` with `--new`. The host validates roles, backgrounds, names, coat colors, voice profiles and backstories. It constructs the character sheets itself. A dedicated server can start a new open campaign with the same public seed.

```sh
./play.sh --server --slot=orchard --story='{"title":"The Orchard","premise":"At sunset the trees trade places.","biome":"frost"}'
```

Each expanded map persists its outline index in `scene.shape`, obstacle positions in `scene.rocks` and 16 records in `world.places[id].features`. Each record has a kind, tile and used flag. Inspecting leaves that flag unchanged. Crystal balance is derived from opened caches, extracted crystals and activated shrines across all visited sites. The host checks reachability, duplicate placements, item counts and a nonnegative balance.

Run `tests/new_game.gd` as a Godot script to check the editor, travel, shared discoveries, party sheets, dialogue and serialization. Add `-- --live` with the model endpoints running to include the raw draft and instruction model.

## Companion approval

`game/companions.gd` exposes `record_action(state, actor_id, event)` for the
encounter engine or a world-fact ledger. Call it once per committed action,
on the same working state that will be saved, after resolving success and
positioning. Supported tags are `aid`, `victory`, `retreat`, `promise_kept`,
`promise_broken`, and `discovery`. Unknown tags and non-player actors are
ignored. Only conscious, nearby AI companions with line of sight react.
Approval is per player/companion and bounded to −10…10. Saves without
`companion_approval` start neutral. The snapshot's `companions` projection
exposes a player's own approval and dialogue choices. Choices are invoked
with `/companion <party-id> <choice-id>` outside combat while nearby; talking
doesn't change the score.
