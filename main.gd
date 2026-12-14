extends Node

# v5 Composition Root: wires Campaign, Presets, Region, Orchestrator, Dialogue,
# Combat, V5Store, Encrypted Transport, Local/API Models, and the 2.5D Shell.

const Campaign = preload("res://game/campaign.gd")
const Entities = preload("res://engine/entities.gd")
const Presets = preload("res://game/presets.gd")
const Region = preload("res://game/region.gd")
const Orchestrator = preload("res://game/orchestrator.gd")
const Dialogue = preload("res://game/dialogue.gd")
const Combat = preload("res://game/combat.gd")
const V5Store = preload("res://engine/v5_store.gd")
const Transport = preload("res://engine/transport.gd")
const Models = preload("res://inference/models.gd")
const ShellV5 = preload("res://client/shell_v5.gd")
const LaunchMenuV5 = preload("res://client/launch_menu_v5.gd")

var state := {}
var save_path := ""
var active_actor_id := ""
var rng := RandomNumberGenerator.new()
var provider: Node
var shell: ShellV5
var menu: LaunchMenuV5
var net := Transport.new()
var busy := false
var args := OS.get_cmdline_user_args()

func option(key: String, fallback: String) -> String:
	for arg in args:
		if arg.begins_with(key + "="):
			return arg.substr(key.length() + 1)
	return fallback

func _ready():
	rng.randomize()
	var dedicated := "--server" in args
	var smoke := "--smoke" in args
	var direct_slot := not option("--slot", "").is_empty() or "--new" in args or not option("--join", "").is_empty()
	if not dedicated and not smoke and not direct_slot and DisplayServer.get_name() != "headless":
		show_menu()
		return
	var preset_id := option("--preset", "dark_fantasy")
	var preset := Presets.get_builtin(preset_id)
	if preset.is_empty():
		preset = Presets.get_builtin("dark_fantasy")
	await start_campaign({
		"mode": "new" if "--new" in args else "auto",
		"slot": option("--slot", "v5_campaign"),
		"title": option("--title", "The Ash & Iron Frontier"),
		"hero": option("--hero", "Rowan"),
		"class_id": option("--class", "fighter"),
		"species_id": option("--species", "human"),
		"background_id": option("--background", "soldier"),
		"preset": preset,
		"grounding_mode": option("--grounding", "balanced"),
		"host": dedicated or "--host" in args,
		"dedicated": dedicated,
		"live": "--live" in args,
		"smoke": smoke
	})

func show_menu() -> void:
	if shell:
		shell.queue_free()
		shell = null
	if provider:
		provider.queue_free()
		provider = null
	state = {}
	busy = false
	if menu:
		menu.queue_free()
	menu = LaunchMenuV5.new()
	menu.live = "--live" in args
	add_child(menu)
	menu.launch_campaign.connect(func(cfg: Dictionary):
		if menu:
			menu.queue_free()
			menu = null
		start_campaign(cfg))

func start_campaign(cfg: Dictionary) -> void:
	var dedicated: bool = bool(cfg.get("dedicated", false))
	var live: bool = bool(cfg.get("live", "--live" in args))
	var smoke: bool = bool(cfg.get("smoke", false))
	var slot: String = str(cfg.get("slot", "v5_campaign"))
	if not slot.is_valid_identifier():
		slot = "v5_campaign"
	save_path = ProjectSettings.globalize_path("user://%s.v5.json" % slot)

	if live and not provider:
		provider = Models.new()
		add_child(provider)

	if not dedicated and DisplayServer.get_name() != "headless":
		shell = ShellV5.new()
		add_child(shell)
		shell.action_submitted.connect(_on_action)
		shell.hex_move_requested.connect(_on_move_hex)
		shell.dialogue_requested.connect(_on_dialogue_open)
		shell.dialogue_spoken.connect(_on_dialogue_speak)
		shell.grounding_changed.connect(_on_grounding_changed)
		shell.preset_changed.connect(_on_preset_changed)
		shell.secrets_changed.connect(_on_secrets_changed)
		shell.rest_requested.connect(_on_rest)
		shell.menu_requested.connect(show_menu)
		shell.set_status("Initializing campaign...")

	if bool(cfg.get("host", false)):
		_start_host_transport()

	await _load_or_create_campaign(cfg)

	if smoke:
		await _run_smoke_sequence()
		get_tree().quit(0)
		return

	_sync_view("Ready.")

func _start_host_transport() -> void:
	var info := net.init_host_session()
	if not info.ok:
		push_warning("Could not initialize DTLS host certificate.")
		return
	var peer := ENetMultiplayerPeer.new()
	var port := int(option("--port", "7134"))
	if peer.create_server(port, 4) == OK:
		peer.host.dtls_server_setup(net.host_dtls_options())
		multiplayer.multiplayer_peer = peer
		print("Hosting encrypted v5 table on UDP %d · Invite: %s" % [port, info.invite_code])

func _load_or_create_campaign(cfg := {}) -> void:
	var mode: String = str(cfg.get("mode", "auto"))
	var loaded := V5Store.load_safe(save_path)
	if loaded.ok and mode != "new":
		state = loaded.state
		if not state.party_ids.is_empty():
			active_actor_id = str(state.party_ids[0])
		return

	var preset: Dictionary = cfg.get("preset", Presets.get_builtin("dark_fantasy"))
	if preset.is_empty():
		preset = Presets.get_builtin("dark_fantasy")
	var grounding: String = str(cfg.get("grounding_mode", "balanced"))
	var title: String = str(cfg.get("title", "The Ash & Iron Frontier"))
	state = Campaign.new_campaign(title, preset, grounding)

	var seeded := await Region.seed_region(state, provider)
	var hub: String = str(seeded.hub_id)
	# Seed starting party & a local hub cast
	var hero := Entities.create_actor(state, {
		"name": str(cfg.get("hero", "Rowan")),
		"class_id": str(cfg.get("class_id", "fighter")),
		"species_id": str(cfg.get("species_id", "human")),
		"background_id": str(cfg.get("background_id", "soldier")),
		"control": "player",
		"seat": "host",
		"site_id": hub,
		"at": 24,
		"gold_gp": 35
	})
	var comp := Entities.create_actor(state, {
		"name": "Lyra",
		"class_id": "wizard",
		"species_id": "elf",
		"background_id": "sage",
		"bio": "Curious arcane scholar who remembers every promise.",
		"control": "companion",
		"site_id": hub,
		"at": 25,
		"gold_gp": 20
	})
	Entities.add_to_party(state, hero)
	Entities.add_to_party(state, comp)
	Entities.create_actor(state, {
		"name": "Maren",
		"class_id": "bard",
		"species_id": "human",
		"background_id": "guild_artisan",
		"bio": "Sharp-eyed tavernkeep who hears every rumor in the valley.",
		"control": "npc",
		"disposition": "friendly",
		"site_id": hub,
		"at": 28,
		"gold_gp": 90,
		"merchant": {"markup": 1.0}
	})
	Entities.create_actor(state, {
		"name": "Watchman Tor",
		"class_id": "fighter",
		"species_id": "half_orc",
		"background_id": "soldier",
		"control": "npc",
		"faction_id": "watch",
		"disposition": "neutral",
		"site_id": hub,
		"at": 30
	})
	active_actor_id = hero
	await Presets.seed_secrets(state, provider)
	state.journal.append("DM: Welcome to %s. The hearth crackles at %s as travelers trade quiet rumors." % [state.title, state.sites[hub].name])
	V5Store.save_atomic(save_path, state)

func _sync_view(status_text := "") -> void:
	if not shell or state.is_empty():
		return
	var snap := Campaign.snapshot(state, active_actor_id)
	var site_id: String = str(snap.get("site_id", ""))
	if site_id in state.sites and state.sites[site_id].has("layout"):
		snap.site.layout = state.sites[site_id].layout.duplicate(true)
	shell.render_snapshot(snap, active_actor_id, state.preset, str(state.secrets.get("notes", "")))
	if not status_text.is_empty():
		shell.set_status(status_text)

func _on_move_hex(hex_id: int) -> void:
	if busy or state.is_empty() or active_actor_id.is_empty() or active_actor_id not in state.actors:
		return
	var hero: Dictionary = state.actors[active_actor_id]
	var site_id: String = str(hero.site_id)
	if not hero.alive or hex_id < 0:
		return
	if state.has("combat_active") and not state.combat_active.is_empty():
		var moved := Combat.move_in_combat(state, active_actor_id, hex_id, rng)
		if moved.get("ok", false):
			V5Store.save_atomic(save_path, state)
			if shell:
				shell.audio.play_sfx("footstep")
			_sync_view("Moved to hex %d (%d ft left)" % [hex_id, int(moved.remaining_ft)])
		elif shell:
			shell.set_status("Cannot move: %s" % str(moved.get("error", "blocked")))
		return
	# Exploration movement: move active hero & bring nearby party followers along
	var prev_hex: int = int(hero.at)
	if hex_id == prev_hex:
		return
	hero.at = hex_id
	var offset := 1
	for pid in state.party_ids:
		if pid != active_actor_id and pid in state.actors:
			var ally: Dictionary = state.actors[pid]
			if ally.alive and not ally.in_camp and ally.site_id == site_id:
				ally.at = maxi(0, prev_hex if offset == 1 else hex_id + offset)
				offset += 1
	V5Store.save_atomic(save_path, state)
	if shell:
		shell.audio.play_sfx("footstep")
	_sync_view("Walked to hex %d" % hex_id)

func _on_action(text: String) -> void:
	if busy or state.is_empty() or active_actor_id.is_empty():
		return
	busy = true
	if shell:
		shell.set_status("Resolving...")
	var on_chunk := func(ch: String):
		if shell:
			shell.append_stream_chunk(ch)
	var res := await Orchestrator.run_turn(state, active_actor_id, text, provider, rng, on_chunk)
	if res.get("ok", false):
		V5Store.save_atomic(save_path, state)
		if shell and res.has("execution") and not res.execution.get("checks", []).is_empty():
			var chk: Dictionary = res.execution.checks[0]
			shell.audio.play_sfx("dice_roll")
			shell.dice_tray.present_roll({
				"actor_name": state.actors[active_actor_id].name,
				"skill": "check", "dc": 13, "die": 12, "success": chk.success, "bonuses": []
			})
	busy = false
	_sync_view("Turn %d" % int(state.turn))

func _on_dialogue_open(npc_id: String) -> void:
	if busy or npc_id.is_empty():
		return
	busy = true
	var opened := await Dialogue.start_dialogue(state, active_actor_id, npc_id, provider)
	if opened.ok and shell:
		shell.dialogue_stage.open_stage(opened)
	busy = false

func _on_dialogue_speak(npc_id: String, text: String, angle: Dictionary) -> void:
	if busy or npc_id.is_empty():
		return
	busy = true
	var res := await Dialogue.speak(state, active_actor_id, npc_id, text, provider, rng, angle)
	if res.ok:
		V5Store.save_atomic(save_path, state)
		if shell:
			shell.dialogue_stage.begin_stream_reply()
			shell.dialogue_stage.append_stream_chunk(res.reply)
			shell.dialogue_stage.show_interjections(res.interjections)
			shell.audio.speak(res.reply, str(state.actors[npc_id].voice))
	busy = false
	_sync_view("Turn %d" % int(state.turn))

func _on_grounding_changed(mode: String) -> void:
	if Orchestrator.set_grounding_mode(state, mode):
		V5Store.save_atomic(save_path, state)
		_sync_view("Grounding mode: " + mode)

func _on_preset_changed(preset: Dictionary) -> void:
	if Presets.valid_preset(preset):
		state.preset = preset.duplicate(true)
		V5Store.save_atomic(save_path, state)
		_sync_view("Preset updated.")

func _on_secrets_changed(notes: String) -> void:
	if Presets.edit_secrets(state, {"notes": notes}):
		V5Store.save_atomic(save_path, state)

func _on_rest(kind: String) -> void:
	if busy:
		return
	var res := Combat.short_rest(state, active_actor_id, rng) if kind == "short" else Combat.long_rest(state, 40)
	if res.get("ok", false):
		V5Store.save_atomic(save_path, state)
		_sync_view("%s rest complete." % kind.capitalize())
	elif shell:
		shell.set_status("Rest blocked: %s" % str(res.get("error", "unavailable")))

func _run_smoke_sequence() -> void:
	assert(Campaign.valid(state))
	var res := await Orchestrator.run_turn(state, active_actor_id, "I scan the room for signs of trouble.", provider, rng)
	assert(res.get("ok", false) and int(state.turn) >= 1)
	assert(V5Store.save_atomic(save_path, state))
	var reloaded := V5Store.load_safe(save_path)
	assert(reloaded.ok and Campaign.valid(reloaded.state) and int(reloaded.state.turn) == int(state.turn))
	print("V5_SMOKE_OK")
