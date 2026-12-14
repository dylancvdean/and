extends Node

const Campaign = preload("res://game/expedition.gd")
const Party = preload("res://game/party.gd")
const Reach = preload("res://game/reach.gd")
const Seats = preload("res://engine/seats.gd")
const Store = preload("res://engine/store.gd")
const Journal = preload("res://engine/journal.gd")
const Loom = preload("res://engine/loom.gd")
const Models = preload("res://inference/models.gd")
const Presets = preload("res://game/presets.gd")
const Transport = preload("res://engine/transport.gd")
const View = preload("res://client/view.gd")
const Landing = preload("res://client/landing.gd")

var state := {}
var request_revision := 0
var seats := Seats.new()
var transport := Transport.new()
var controls := {}
var game: Campaign
var store
var view
var busy := true
var args := OS.get_cmdline_user_args()
var testing := false
var menu: Landing
var live_available := false
var offline_allowed := false
var provider: Node

func option(key: String, fallback: String) -> String:
	for arg in args:
		if arg.begins_with(key + "="):
			return arg.substr(key.length()+1)
	return fallback

func _ready():
	live_available = "--live" in args
	offline_allowed = "--offline" in args and DisplayServer.get_name() == "headless"
	if "--server" not in args and ("--menu" in args or (DisplayServer.get_name() != "headless" and (args.is_empty() or args == PackedStringArray(["--live"])))):
		return show_menu()
	start_game(args)

func show_menu(reason := ""):
	if menu:
		if menu.page != "loading":
			return
		menu.queue_free()
	if multiplayer.peer_disconnected.is_connected(disconnected):
		multiplayer.peer_disconnected.disconnect(disconnected)
	if multiplayer.connected_to_server.is_connected(connected):
		multiplayer.connected_to_server.disconnect(connected)
	if multiplayer.connection_failed.is_connected(connection_lost):
		multiplayer.connection_failed.disconnect(connection_lost)
		multiplayer.server_disconnected.disconnect(connection_lost)
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if view:
		view.queue_free()
		view = null
	if provider:
		provider.queue_free()
		provider = null
	if DisplayServer.get_name() != "headless":
		DisplayServer.tts_stop()
	state = {}
	game = null
	store = null
	seats = Seats.new()
	controls.clear()
	busy = true
	menu = Landing.new()
	menu.live = live_available
	menu.allow_offline = offline_allowed
	add_child(menu)
	menu.launch.connect(start_game)
	if reason:
		var error = menu.label(reason,650,14,Landing.GOLD)
		error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		error.size.y = 60

func connected():
	var address := option("--join","") + ":" + str(int(option("--port","7134")))
	var token := Seats.credential(address,option("--profile","default"))
	if not token:
		return fail("Could not save reconnect credential.")
	register_player.rpc_id(1,token)

func connection_lost():
	fail("Connection lost. Check the host and port.")

func start_game(options: PackedStringArray):
	args = options
	testing = "--smoke" in args
	var dedicated := "--server" in args
	var joining := option("--join","")
	var live := "--live" in args
	var offline := "--offline" in args and DisplayServer.get_name() == "headless"
	if not live and not joining and not offline:
		return fail("A model is required to play. Launch with ./play.sh or --live.")
	var slot := option("--slot", "live" if live else "demo")
	if not slot.is_valid_identifier():
		return fail("Invalid save slot.")
	if not dedicated:
		view = View.new()
		view.visible = menu == null
		add_child(view)
		view.command.connect(submit)
		view.browse.connect(browse)
		view.leave_requested.connect(show_menu)
		view.status("Connecting…" if joining else "Preparing the crossing…")
	if dedicated or "--host" in args or joining:
		var peer := ENetMultiplayerPeer.new()
		var port := int(option("--port","7134"))
		var err := peer.create_server(port,4) if not joining else peer.create_client(joining,port)
		if err != OK:
			return fail("Network unavailable.")
		if "--tls" in args:
			if not joining:
				transport.init_host_session()
				var tls_srv := transport.host_dtls_options()
				if tls_srv:
					peer.host.dtls_server_setup(tls_srv)
				print("Invite: ", transport.generate_invite(option("--passphrase","")))
			else:
				var tls_cli := transport.client_dtls_options()
				if tls_cli:
					peer.host.dtls_client_setup(joining, tls_cli)
		multiplayer.multiplayer_peer = peer
		multiplayer.server_disconnected.connect(connection_lost)
		multiplayer.connection_failed.connect(connection_lost)
		if joining:
			multiplayer.connected_to_server.connect(connected)
			return
		multiplayer.peer_disconnected.connect(disconnected)
	store = Store.new(slot)
	provider = Models.new() if live else null
	if provider:
		add_child(provider)
	game = Campaign.new(provider)
	if view:
		game.director.on_stream_chunk = view.append_stream_chunk
	var existing := FileAccess.file_exists(store.path)
	if (existing and "--new" in args) or (not existing and "--resume-slot" in args):
		return fail("Save list changed. Choose a slot again.")
	var branch := option("--branch-from","")
	var pack := option("--pack","")
	var guide := Reach.NOTES
	if option("--guide",""):
		guide = FileAccess.get_file_as_string(option("--guide","")).strip_edges()
		if not Reach.text_ok(guide,2000):
			return fail("The public-facing guide must contain 1–2000 characters.")
	var saved
	if branch:
		if existing or not branch.is_valid_identifier() or pack:
			return fail("Branch requires a source slot and a new destination slot.")
		var source := Store.new(branch)
		if not FileAccess.file_exists(source.path):
			return fail("Branch source does not exist.")
		saved = source.read()
	elif existing:
		saved = store.read()
	elif option("--story",""):
		var seed = JSON.parse_string(option("--story",""))
		if not seed is Dictionary or not seed.get("title") is String or not seed.get("premise") is String or not seed.get("biome") is String:
			return fail("Invalid campaign idea.")
		saved = await game.begin_story(seed)
	elif pack:
		saved = Campaign.authored(pack)
	else:
		saved = await game.director.begin(guide)
	if not saved is Dictionary or not await game.initialize(saved,dedicated,option("--difficulty","standard")):
		return fail("Could not initialize campaign. Check the slot, difficulty and endpoints. Existing save preserved.")
	if "--new" in args:
		if option("--lineup",""):
			var group = JSON.parse_string(option("--lineup",""))
			if not Campaign.form_party(saved,group):
				return fail("Check names, roles and backstories. Each character needs a distinct name.")
		else:
			if not Campaign.add_member(saved,"host",option("--hero","Rowan"),option("--role","Guardian"),false):
				return fail("Character name or role unavailable.")
			saved.customized.append("host")
	var notes := option("--notes","")
	if notes:
		var text := FileAccess.get_file_as_string(notes).strip_edges()
		if not Reach.text_ok(text,2000):
			return fail("Notes must contain 1–2000 characters.")
		saved.notes = text
	if "--strict" in args:
		saved.discretion = false
	if option("--guide",""):
		saved.guide = guide
	var preset_raw := option("--preset-config","")
	if preset_raw:
		var pcfg = JSON.parse_string(preset_raw)
		if pcfg is Dictionary and Presets.valid_preset(pcfg.get("preset")):
			saved.preset = pcfg.preset
			saved.grounding_mode = str(pcfg.get("grounding","balanced"))
			var dm_voice: String = str(pcfg.preset.roles.dm_narrator).strip_edges()
			if not dm_voice.is_empty() and option("--guide","").is_empty():
				var base_prefix: String = (str(saved.story.title) + ". " + str(saved.story.premise) + " ") if saved.has("story") else ""
				saved.guide = (base_prefix + dm_voice).left(2000)
			if bool(pcfg.get("seed_secrets",false)) and not notes:
				var seeded := await Presets.seed_secrets(saved, provider)
				var secret_notes: String = str(seeded.get("notes","")).strip_edges()
				var clues: Array = seeded.get("clues",[])
				if not clues.is_empty():
					secret_notes += " Clues: " + "; ".join(clues.slice(0,3))
				if not secret_notes.is_empty():
					saved.notes = secret_notes.left(2000)
	if branch:
		saved.origin = {"slot":branch,"turn":saved.turn}
		saved.erase("loom_history")
		saved.erase("checkpoint_lineage")
	if branch or (can_fork() and not saved.has("timeline")):
		Loom.begin_timeline(saved)
	if dedicated and saved.claims.get("host") == "local":
		saved.claims.erase("host")
		Campaign.clear_clarification(saved,"host")
	if not dedicated:
		seats.peers[1] = "host"
		if not saved.claims.has("host"):
			saved.claims.host = "local"
	if not existing and FileAccess.file_exists(store.path):
		return fail("That save name is now in use.")
	if not Campaign.valid(saved) or not store.write(saved):
		return fail("Cannot write campaign.")
	state = saved
	request_revision += 1
	print("Ready: ", store.path)
	publish([])

func disconnected(peer: int):
	seats.leave(peer)
	controls.erase(peer)
	if not busy:
		publish([])

func fail(reason: String):
	push_error(reason)
	if view:
		view.status(reason)
	if testing or not view:
		get_tree().quit(1)
	else:
		show_menu.call_deferred(reason)

@rpc("any_peer","call_remote","reliable")
func register_player(token: String):
	if not multiplayer.is_server():
		return
	seats.enqueue(multiplayer.get_remote_sender_id(),token)
	if not busy:
		publish([])

func admit():
	for peer in seats.pending.keys():
		var next := state.duplicate(true)
		var actor := seats.assign(peer,next.claims,next.party,not next.combat.is_empty())
		seats.pending.erase(peer)
		if actor.is_empty():
			refused.rpc_id(peer,"Seat unavailable. Reconnect with your profile or wait until combat ends.")
			continue
		if actor not in next.party:
			var pc = Party.create("Traveler " + actor.substr(1),"Guardian",false)
			pc.at = next.at
			pc.site = next.world.id
			pc.following = ""
			next.party[actor] = pc
		elif next.party[actor].get("ai", false):
			next.party[actor].ai = false
			next.party[actor].following = ""
			if next.has("v5") and next.v5 is Dictionary and actor in next.v5.get("actors", {}):
				next.v5.actors[actor].control = "player"
				next.v5.actors[actor].autopilot = false
		if not Campaign.valid(next) or not store.write(next):
			seats.leave(peer)
			refused.rpc_id(peer,"Could not save seat.")
			continue
		state = next
		request_revision += 1

@rpc("authority","call_remote","reliable")
func refused(message: String):
	fail(message)

func submit(action: String, target: String, tile: int, revision: int):
	if multiplayer.is_server():
		request(action,target,tile,revision)
	else:
		request.rpc_id(1,action,target,tile,revision)

func browse(before: int, query: String):
	if multiplayer.is_server():
		history_query(before,query)
	else:
		history_query.rpc_id(1,before,query)

@rpc("any_peer","call_remote","reliable")
func history_query(before: int, query: String):
	if not multiplayer.is_server():
		return
	var peer := maxi(1,multiplayer.get_remote_sender_id())
	if not seats.peers.has(peer) or query.length() > Journal.QUERY_LIMIT:
		return
	var page := Journal.search(state,before,query)
	if peer == 1 and can_fork():
		for row in page.rows:
			row.checkpoint = row.turn < state.turn and FileAccess.file_exists(Store.checkpoint_path(Store.checkpoint_owner(state,row.turn),row.turn))
	if peer == 1:
		history_result(page)
	else:
		history_result.rpc_id(peer,page)

@rpc("authority","call_remote","reliable")
func history_result(page: Dictionary):
	if view:
		view.history.receive(page)

func can_fork() -> bool:
	return "--creative" in args and "--host" not in args and "--server" not in args

func fork_campaign(arguments: String) -> String:
	var parts := arguments.split(" ",false)
	if parts.size() not in [1,2] or (parts.size() == 2 and not parts[1].is_valid_int()):
		return "Supply a new slot and optionally a checkpoint turn."
	var slot := parts[0]
	if not can_fork() or not slot.is_valid_identifier() or slot.length() > 40:
		return "Choose a valid slot in single-player Creative Mode."
	var destination := Store.new(slot)
	if FileAccess.file_exists(destination.path):
		return "That slot already exists. Choose a new name."
	var turn := int(parts[1]) if parts.size() == 2 else int(state.turn)
	if turn > state.turn or turn < 0:
		return "Checkpoint unavailable."
	var candidate = state.duplicate(true) if turn == state.turn else Store.previous(Store.checkpoint_owner(state,turn),turn)
	if not candidate is Dictionary:
		return "Checkpoint unavailable. Original slot still active."
	candidate.origin = {"slot":store.path.get_file().get_basename(),"turn":turn}
	candidate.timeline = Store.timeline_id()
	candidate.erase("loom_history")
	candidate.erase("checkpoint_lineage")
	if not Campaign.upgrade(candidate) or not destination.write(candidate):
		return "Could not save the branch. Original slot still active."
	store = destination
	state = candidate
	request_revision += 1
	controls.clear()
	return "Continuing in %s. The original save is unchanged." % slot

@rpc("any_peer","call_remote","reliable")
func request(action: String, target: String, tile: int, revision: int):
	if not multiplayer.is_server() or busy:
		return
	var sender := maxi(1,multiplayer.get_remote_sender_id())
	if sender not in seats.peers:
		return
	var limit := 2100 if sender == 1 and (action.begins_with("/guide ") or action.begins_with("/model_config ")) else 500
	if revision != request_revision or not Reach.text_ok(action,limit) or not (target == "" or target in Reach.TARGETS):
		return send_view(sender,[],"Action expired. Try again.")
	busy = true
	if view:
		view.status("Resolving…")
	var actor := controlled_actor(sender)
	var seat: String = seats.peers[sender]
	action = action.strip_edges().replace("\n"," ").replace("\r"," ")
	if sender == 1 and action.begins_with("/fork "):
		return publish([],fork_campaign(action.trim_prefix("/fork ")))
	if sender != 1 and (action in ["/loom","/loom_history"] or action.begins_with("/loom_pick ")):
		busy = false
		return send_view(sender,[],"Only the host can use Loom.")
	if sender == 1 and action in ["/loom","/loom_history"]:
		var provider = game.director.models if game and game.director else null
		var count: int = provider.config.get("loom_branches", 3) if provider else Models.sanitize(JSON.parse_string(FileAccess.get_file_as_string(Models.CONFIG_PATH)) if FileAccess.file_exists(Models.CONFIG_PATH) else {}).loom_branches
		var branches := await game.weave_loom(state,count if action == "/loom" else 0)
		busy = false
		if view and view.loom:
			view.loom.receive(branches,request_revision)
		return send_view(sender, [], "Loom found %d choices." % branches.size())
	if sender == 1 and action.begins_with("/loom_pick "):
		var picked := game.apply_loom(state, action.trim_prefix("/loom_pick "))
		if not picked or not Campaign.valid(picked.state) or not store.write(picked.state):
			return publish([], "Could not commit Loom branch.")
		state = picked.state
		request_revision += 1
		controls.clear()
		return publish([], "Loom branch woven into the chronicle.")
	if sender == 1 and action.begins_with("/guide "):
		var next_guide := action.trim_prefix("/guide ").strip_edges()
		if not Reach.text_ok(next_guide, 2000):
			return publish([], "DM notes must be 1–2000 characters.")
		var next_state := state.duplicate(true)
		next_state.guide = next_guide
		if not Campaign.valid(next_state) or not store.write(next_state):
			return publish([], "Could not save DM notes.")
		state = next_state
		request_revision += 1
		return publish([], "DM notes updated for future narration.")
	if sender == 1 and action.begins_with("/model_config "):
		var parsed = JSON.parse_string(action.trim_prefix("/model_config "))
		if parsed is Dictionary:
			var provider = game.director.models if game and game.director else null
			if provider:
				provider.apply_config(parsed)
			else:
				var cfg := Models.sanitize(parsed)
				var f := FileAccess.open(Models.CONFIG_PATH, FileAccess.WRITE)
				if f:
					f.store_string(JSON.stringify(cfg, "\t"))
			return publish([], "Model sampling & coherence settings saved.")
		return publish([], "Invalid model settings.")
	if action.begins_with("/switch "):
		var next_actor := action.trim_prefix("/switch ").strip_edges()
		if Campaign.can_direct(state,seats.peers[sender],next_actor) and state.party[next_actor].hp > 0:
			var next := state.duplicate(true)
			if not state.combat:
				Campaign.lead(next,actor,next_actor)
			if Campaign.valid(next) and store.write(next):
				state = next
				request_revision += 1
				controls[sender] = next_actor
				return publish([],"Now leading as %s (%s)." % [state.party[next_actor].name,state.party[next_actor].role])
		busy = false
		return send_view(sender,[],"Cannot switch party members right now.")
	var result := {}
	var form := {"actor":actor,"seat":seat,"action":action,"target":target,"tile":tile,
		"controlled":state.party.keys().filter(actively_controlled)}
	var before := Loom.snapshot(state)
	if sender == 1 and "--creative" in args and (action.begins_with("/edit ") or action == "/regenerate"):
		result = await game.revise(before,action)
	else:
		result = await game.run_table_turn(before,form)
	if not result:
		return publish([],"Unavailable here or out of turn. Check the party and exits.")
	actor = result.get("actor",actor)
	var candidate: Dictionary = result.state
	var moves: Array = result.get("motions",[])
	var origin: String = result.get("origin",state.party[actor].site)
	if can_fork() and candidate.turn > state.turn and not Store.checkpoint(before):
		return publish([],"Could not write a Creative Mode checkpoint. Turn cancelled.")
	if candidate.turn > state.turn and Campaign.valid(candidate):
		Loom.record(state,candidate,form if Loom.safe(state) and Loom.safe(candidate) else {})
	elif state.has("loom_history"):
		candidate.loom_history = state.loom_history
	if not Campaign.valid(candidate) or not store.write(candidate):
		return publish([],"Validation or save failed. Turn cancelled.")
	state = candidate
	request_revision += 1
	publish(result.path,"",actor,result.get("motion",""),moves,origin)

func controlled_actor(peer: int) -> String:
	var seat: String = seats.peers[peer]
	var selected: String = controls.get(peer,seat)
	return selected if Campaign.can_direct(state,seat,selected) else seat

func actively_controlled(id: String) -> bool:
	return id in seats.peers.values() or seats.peers.keys().any(func(peer): return controlled_actor(peer) == id)

func companion_for(scoped: Dictionary) -> String:
	return Campaign.delegated_companion(state,scoped,state.party.keys().filter(actively_controlled))

func publish(path: Array, notice := "", moved := "", motion := "", motions := [], origin := ""):
	busy = false
	admit()
	for peer in seats.peers:
		send_view(peer,path,notice,moved,motion,motions,origin)

func send_view(peer: int,path: Array,notice: String,moved := "",motion := "",motions := [],origin := ""):
	var actor := controlled_actor(peer)
	var snapshot := Campaign.snapshot(Loom.snapshot(state),actor)
	snapshot.revision = request_revision
	var clarification: Dictionary = state.get("clarifications",{}).get(seats.peers[peer],{})
	if clarification:
		snapshot.clarification = {"id":clarification.id,"question":clarification.question,
			"options":clarification.options.map(func(option): return option.label)}
	snapshot.motions = motions
	if path.size() > 1:
		snapshot.mover = moved
		snapshot.motion = motion
		snapshot.motion_site = origin
	snapshot.can_fork = peer == 1 and can_fork()
	snapshot.can_loom = peer == 1
	snapshot.loom_ready = peer == 1 and Loom.safe(state) and state.has("loom_history")
	var provider = game.director.models if game and game.director else null
	var loom_config: Dictionary = provider.config if provider else Models.sanitize(
		JSON.parse_string(FileAccess.get_file_as_string(Models.CONFIG_PATH)) if FileAccess.file_exists(Models.CONFIG_PATH) else {})
	snapshot.loom_replay = snapshot.loom_ready and loom_config.loom_branches > 0 and not Loom.replay_source(state).is_empty()
	snapshot.live_models = provider != null
	if peer == 1:
		snapshot.model_config = loom_config.duplicate()
	snapshot.switchable = state.party.keys().filter(func(id): return Campaign.can_direct(state,seats.peers[peer],id) and state.party[id].hp > 0)
	snapshot.can_switch = snapshot.switchable.any(func(id): return id != actor)
	snapshot.hosting = peer == 1 and "--host" in args
	snapshot.can_ai = not companion_for(snapshot).is_empty()
	if peer == 1:
		display(snapshot,path,notice)
	else:
		display.rpc_id(peer,snapshot,path,notice)

@rpc("authority","call_remote","reliable")
func display(snapshot: Dictionary, path: Array, notice: String):
	if not view:
		return
	if menu:
		menu.queue_free()
		menu = null
		view.show()
	view.actor = snapshot.actor
	view.refresh(snapshot,path,notice)
	if testing:
		if view.tween:
			await view.settled
		print("Snapshot ", snapshot.turn, " ", snapshot.journal.back())
		if notice or "notes" in snapshot or "Narration unavailable" in snapshot.journal.back():
			get_tree().quit(1)
		elif snapshot.turn == 0:
			submit.call_deferred("Walk to pearl", "relic", snapshot.scene.relic, snapshot.revision)
		elif snapshot.turn == 1:
			submit.call_deferred("I scoop up the pearl in my scarf.", "relic", -1, snapshot.revision)
		elif snapshot.turn == 2 and "pearl" in snapshot.inventory:
			submit.call_deferred("Walk to gate", "gate", snapshot.scene.gate, snapshot.revision)
		elif snapshot.turn == 3:
			submit.call_deferred("I fit the pearl into the gate to open it.", "gate", -1, snapshot.revision)
		else:
			get_tree().quit(0 if snapshot.open and snapshot.inventory.is_empty() else 1)
