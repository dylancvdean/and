# Generative RPG Engine

An experimental offline-first tabletop RPG built in Godot 4.7. Choose a starting mystery, invent a campaign with the base model or play the original Lantern Reach adventure. Build a party of up to four human and AI adventurers.

![The Fourth Shadow at Fern Steps](docs/preview.png)

## Play

The local launcher opens the title screen and recommends a model pair for the host's hardware. **Local Models** is available on the Home screen and opens automatically on first setup. It shows the narration and rules models, download size, and estimated memory fit. Download a pair there or return Home to play scripted or join another table without models. Only the host runs inference.

Open **New campaign** to choose a premise, edit it or start from scratch. **Draft with base model** generates a suggestion for review. In **Build your party**, create up to four adventurers. Roll and swap ability scores, choose classes, prepare spells and select starting equipment. Each character also has a background, appearance, voice and backstory. See the [campaign library and party guide](docs/campaigns.md).

![Campaign editor](docs/campaign.png)

For a new Apple Silicon installation, install Godot 4.7, Git and uv. Set GODOT to the executable path if Godot is outside /Applications. Allow about 40 GB for weights plus the environment and working memory.

```sh
./setup.sh
./play.sh
```

Local inference accepts up to 4 MiB of JSON per request. Override this with `MAX_REQUEST_KIB=8192 ./play.sh` or pass `--max-request-kib` to either adapter. The narrator and action interpreter use the public journal until a prompt plus its reply budget would exceed 524,288 tokens or a smaller request or model limit. The game then summarizes older entries and retries. Original entries stay searchable. Long prompts can require substantial memory and processing time.

On Apple Silicon, setup uses `uv` to install MLX in an isolated Python 3.13 environment. On Linux run `./play.sh`; on Windows run `py -3 inference/launcher.py` from the project root. Install Python 3.12+ and Godot 4.7 on Windows/Linux (pass `--godot PATH` if Godot isn't on PATH). The launcher acquires a pinned llama.cpp build on Windows/Linux. It verifies and caches model files on first use and keeps both roles loaded; subsequent launches can work offline. Default pairs use **Gemma 4 Base** for narration and **Qwen Instruct** for rules, except the original Inkling pair on Apple 128 GB+. See [tiers, requirements and overrides](docs/gguf.md).

### First journey

The default opening is **The Fourth Shadow**. Talk to Cora in scripted play, investigate an inscription or choose any exit. Use the scroll wheel to zoom, right-drag to pan and **Fit** to see the whole map. Each expanded location has 16 interactive discoveries. The three open templates and custom campaigns allow free travel from the first turn.

The hotbar updates each turn. Press **1–9** or **0** for the matching action, **E** for the contextual action and **Enter** to type. When space permits, **Nearby** lists the three closest reachable interactions by walking distance. Click a row to preview the route and choose an action. In combat, click an enemy in the turn order to target it.

Click a portrait to center on that character. **F** centers on your hero and **X** toggles landmark labels. **P** or **I** opens party and equipment, **M** opens the region, **J** opens history and **V** opens voices. **Esc** closes a panel.

### Lantern Reach walkthrough

1. Choose **New campaign**, name your Guardian, Mage, Healer or Ranger and select an opening and difficulty. Open **Party** to recruit a companion or reserve space for friends. Use **Voices** for optional local narration and persistent voice profiles.
2. Click the pearl and choose **Inspect** or **Take pearl**. Your hero walks over and acts in one turn. Fit the pearl into the gate from **Party**, try a check at the gate or take the rope from the fishing wreck and rig the tide winch. Try typing “I wrap the pearl in my scarf and pocket it” or asking the keeper a question. **Ask the DM** prevents a mechanical action.
3. Use **Explore** once at each location for the survey. **Region** shows exits and your journal. Walk onto an exit and choose **Travel together**. Your party travels as a group.
4. **Challenge** begins a local encounter. Move on teal tiles, then choose an action or describe one. Gold edges show positions in range. Manual movement preserves your action. Advance spends it. Companions act automatically in combat. Victories grant experience, tonics and equippable charms. See the [role and combat guide](docs/party.md) for the implemented fifth-edition subset.
5. Listen at the signal mast to start [Neri’s rescue](docs/survey.md). Choose a crew, find a chart and decide how the valley will remember the rescue.
6. Search **History** for earlier events. In single-player Creative Mode, [continue from a checkpoint](docs/history.md) in a new save.

Walk up to [each location’s resident](docs/residents.md) and ask a question. Try “What does the pearl do?” with Iona Reed. Each resident remembers your adventurer separately. In the archive and fen, click either opponent to change targets without spending your action.

Use **Menu** to switch campaigns. For direct launch, `./play.sh --slot=firstJourney` opens or creates that slot with a default character on first use.

### Hosting

Select **Host on LAN** when creating or resuming a campaign. Friends can use **Join a host** with your LAN address and UDP port 7134. Use a trusted network and keep the same player profile to reconnect.

Choose one host command. The server owns inference, rules, saves and world simulation. A client needs only Godot and this project, including any custom assets.

```sh
./play.sh --host --slot=party
./play.sh --server --slot=dedicated
```

For scripted hosting use `godot -- --host` or `godot --headless -- --server`. On each client run the following with the host's address.

```sh
godot -- --join=127.0.0.1 --profile=north
```

Use the Godot binary path if it isn't on PATH. The default is UDP 7134. Set --port=NUMBER on both sides to change it. Profiles keep a local reconnect credential tied to address and port. Use a different profile for each player sharing a machine. The dedicated host runs without a local seat connected. The first arrival claims the starting adventurer. Join before combat. Disconnected seats persist and another player can invoke **AI turn** for them. Use a trusted private network. ENet traffic here is unencrypted, and there is no account authentication or lost-profile recovery.

### Campaign options

| Option | Behavior |
| --- | --- |
| --slot=NAME | Load or create a named campaign. Use identifier characters. |
| --difficulty=story, standard or perilous | Set check DCs and encounter difficulty when creating a campaign. |
| --guide=PATH | Public-facing tone and narrative direction, up to 2,000 characters. |
| --notes=PATH | Private host notes for offscreen simulation, up to 2,000 characters. |
| --strict | Persistently disable the optional documented DC discount for creative plans. |
| --pack=res://content/harbor.xml | Use the [authored lamp adventure](docs/content.md) for a new slot. |
| --branch-from=SOURCE --slot=NEW | Fork an existing save without overwriting it. |
| --creative | Allow local host /edit TEXT and live /regenerate for the last narrated entry. Rolls and structured changes remain binding. |

Saves live under user://, typically ~/Library/Application Support/Godot/app_userdata/Lantern Reach on macOS. Back up the entire directory, including history and seat files, while stopped. Avoid two authorities writing the same slot. The host upgrades first-slice saves on load. Use a branch to preserve a legacy original.

### External endpoints

Start Godot directly with `-- --live` and optional --host, or `--headless -- --server --live`. BASE_URL and INSTRUCT_URL are independent OpenAI-compatible roots ending in /v1. BASE_MODEL and INSTRUCT_MODEL select models. BASE_KEY and INSTRUCT_KEY supply optional bearer credentials. Use raw /completions for the pretrained model and /chat/completions for the mediator. External providers receive campaign context including private simulation notes. The bundled local adapters listen on 127.0.0.1.

## Development

- `./tests/smoke.sh` checks mechanics, saves, content, travel, the client and both hosting modes.
- `./tests/peers.sh` restarts a real server and reconnects two profiles in reverse order.
- `./tests/live.sh` plays an extended campaign using both local MLX models. `./play.sh --smoke --slot=freshTest` tests live generation in the graphical client. Choose a new test slot each time.
- `.venv/bin/python -m unittest discover -s tests -p test_gguf.py` exercises the GGUF bridge with local test doubles.

See [architecture and roadmap](docs/architecture.md), [interfaces](docs/interfaces.md), [world simulation](docs/world.md) and [dependency assessment](docs/dependencies.md). The original engine, demonstration content and artwork are MIT licensed. No model weights, third-party artwork or SRD prose are bundled.
