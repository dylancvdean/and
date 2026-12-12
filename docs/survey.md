# Neri's distress call

An optional rescue connects the four sites in Lantern Reach. It can be completed independently of the four survey scraps. Reach a named landmark and select an action while standing there outside combat. The party shares the choices.

1. **Court.** Listen at the signal mast. The courier Neri is stranded in the fen. Open the tide gate to reach the quay.
2. **Quay.** At Boat hire, hire a pilot for the shorter route or call the wardens. The wardens require you to recover the bell at the reed raft in the fen before visiting the archive. Pilots will leave it behind for now.
3. **Archive.** Copy a chart from the map press. The channel runs through two hidden bends.
4. **Fen.** Guide the boat to Neri using the chart. A pilot crew can still recover the sunken bell here after bringing Neri to safety. You can return for it later until you commit to an ending.
5. **Court.** Meet Neri at the original mast. Your choice changes the landmarks in every location and grants a lasting campaign benefit.

| Ending | Requirement | Persistent benefit |
| --- | --- | --- |
| Keep watch | Rescue Neri | Night patrols reduce the DC of uncertain skill checks by one. |
| Sound the bell | Rescue Neri and recover the bell | Each return trip restores one HP to each conscious, wounded traveler. A shelter may also restore one HP. |

## Host contract

The server adds `s.survey` to earlier campaigns after validating the existing world, content and marks. It places one reachable landmark on each visited map and reserves another when a new location is generated. Existing coordinates survive travel and reloads. Placement avoids walls, exits, scene landmarks, existing marks, authored entities and doors. A crowded map can use its entry tile when no other free space exists.

The save stores a version, site coordinates and an ordered list of accepted choices. The host replays at most six transitions to verify the list. The current stage, alliance, objective, public landmarks and ending follow from these choices. Only the current site's public props appear in the client snapshot. The host applies difficulty and healing effects through the rules and travel systems.

Run `godot --headless --script tests/survey.gd` to test both routes, both endings, save continuity, landmark placement and the mechanical benefits in the Harbor of Moths campaign.
