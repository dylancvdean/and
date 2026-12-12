# History and branching

Open **History** to read earlier public events. Search matches literal text without case sensitivity. Each request returns up to eight entries, newest first. **Older** scans farther back, **Newer** retraces your pages and **Latest** clears the search. A sparse search can return no matches within the current 512-turn window. Continue with Older if available.

Clients request results by turn number and search text. Only seated peers can request entries. The server resolves the archive pages itself. Files, hidden scenes, private simulation events and notes are excluded. Journal content remains visible to everyone in the campaign.

## Try two outcomes

Start a local game with `./play.sh --creative --slot=river`. Visit the signal mast, open the gate and choose a crew at the quay. Then open History, enter a fresh save name and choose a checkpoint from before the decision. Select **Continue in new branch**. Play resumes immediately in the new slot, with the prior party, inventory, positions, world and quest history restored. Reopen the original with `./play.sh --creative --slot=river`.

![Checkpoint controls](timeline.png)

- The menu lists checkpoints on the visible page and the current state. Choose **Older** for earlier checkpoints. A new branch starts recording its own checkpoints from the moment it splits. Reopen the parent to fork from earlier checkpoints.
- Only single-player Creative Mode writes checkpoints. It saves the last committed state before each new player turn. Automatic companion responses resolve with the player turn, so some numbered journal entries have no independent checkpoint. Previously played ordinary turns have no retroactive checkpoints.
- Existing save names are rejected. Branching does not rewind the random generator or promise the same generated prose. A fork restores structured outcomes recorded up to that point.
- The optional /edit and /regenerate commands change the latest narration in place. They do not record additional checkpoints or change mechanical results.
- Checkpoints contain private host data under user://timelines/. They share immutable transcript pages in user://history/. Storage grows with play. Back up the whole save directory, and keep it private.
