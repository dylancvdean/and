# Recurring residents

Each of Lantern Reach’s four locations has a resident. Walk to their tile outside combat to speak. The default cast uses the original names below. Migrating an older save adds a suffix to an NPC’s name when an adventurer already uses it.

| Place | Resident | Role | Suggested question |
| --- | --- | --- | --- |
| Court | Iona Reed | Gate keeper | What does the pearl do? |
| Quay | Sedge Holt | River pilot | How do we reach Neri? |
| Archive | Lune Vale | Chart archivist | Where should I search for survey scraps? |
| Fen | Tavi Mere | Reed tender | What do you want? |

The residents remember each adventurer separately. A pilot can recognize one returning character while meeting another for the first time. Their advice changes with the tide gate, survey progress, courier rescue and chosen ending. Scripted conversations recognize questions about identity, the survey and the courier. Thanking a resident or insulting one can affect trust. Trust ranges from −3 to +3. Repeating an identical question immediately during the same quest stage cannot change trust again.

## State and inference

The host persists each resident’s name, role, coat color, voice profile and motivation. Each adventurer’s record retains the last question, reply, topic, courier stage and location visit count. Existing keeper trust remains in the campaign’s original bonds map. Other residents keep separate trust maps. The client receives the current resident’s public identity, tile, trust score and meeting status for its character. Dialogue entered into the shared party journal is visible to the party.

Live inference sends public local facts, character names, the current question and that adventurer’s previous exchange to raw completion. The instruction model reviews the proposed line and may suggest a single bounded trust adjustment. A rejected draft or invalid proposal falls back to authored dialogue. Neither request includes host notes, private return events, connection credentials or other characters’ conversation records. The host alone applies the result.

Voice profiles travel with the campaign. Actual installed voice choices stay on each client. Run `godot --headless --script tests/residents.gd` to verify migration, recall, model validation, per-character privacy and persistent profiles.
