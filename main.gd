extends Node

const Campaign = preload("res://game/expedition.gd")
const Party = preload("res://game/party.gd")
const Reach = preload("res://game/reach.gd")
const Memory = preload("res://engine/memory.gd")
const Seats = preload("res://engine/seats.gd")
const Store = preload("res://engine/store.gd")
const Journal = preload("res://engine/journal.gd")
const Models = preload("res://inference/models.gd")
const View = preload("res://client/view.gd")

var state := {}
var seats := Seats.new()
var game: Campaign
var store
var view
var busy := true
var args := OS.get_cmdline_user_args()
var testing := false

func option(key: String, fallback: String) -> String:
	for arg in args:
		if arg.begins_with(key + "="):
			return arg.substr(key.length()+1)
	return fallback

func _ready():
	testing = "--smoke" in args
	var dedicated := "--server" in args
	var joining := option("--join","")
	var live := "--live" in args
	var slot := option("--slot", "live" if live else "demo")
	if not slot.is_valid_identifier():
		return fail("Invalid save slot.")
	if not dedicated:
		view = View.new()
		add_child(view)
		view.command.connect(submit)
		view.browse.connect(browse)
		view.status("Connecting…" if joining else "Preparing the crossing…")
	if dedicated or "--host" in args or joining:
		var peer := ENetMultiplayerPeer.new()
		var port := int(option("--port","7134"))
		var err := peer.create_server(port,4) if not joining else peer.create_client(joining,port)
		if err != OK:
			return fail("Network unavailable.")
		multiplayer.multiplayer_peer = peer
		multiplayer.server_disconnected.connect(func(): fail("Host disconnected."))
		multiplayer.connection_failed.connect(func(): fail("Could not connect."))
		if joining:
			var token := Seats.credential(joining + ":" + str(port),option("--profile","default"))
			if not token:
				return fail("Could not save reconnect credential.")
			multiplayer.connected_to_server.connect(func(): register_player.rpc_id(1,token))
			return
		multiplayer.peer_disconnected.connect(disconnected)
	store = Store.new(slot)
	var provider = Models.new() if live else null
	if provider:
		add_child(provider)
	game = Campaign.new(provider)
	var existing := FileAccess.file_exists(store.path)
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
	elif pack:
		saved = Campaign.authored(pack)
	else:
		saved = await game.director.begin(guide)
	if not saved is Dictionary or not await game.initialize(saved,dedicated,option("--difficulty","standard")):
		return fail("Could not initialize campaign. Check the slot, difficulty and endpoints. Existing save preserved.")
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
	if branch:
		saved.origin = {"slot":branch,"turn":saved.turn}
	if branch or (can_fork() and not saved.has("timeline")):
		saved.timeline = Store.timeline_id()
	if dedicated and saved.claims.get("host") == "local":
		saved.claims.erase("host")
	if not dedicated:
		seats.peers[1] = "host"
		if not saved.claims.has("host"):
			saved.claims.host = "local"
	if not store.write(saved):
		return fail("Cannot write campaign.")
	state = saved
	print("Ready: ", store.path)
	publish([])

func disconnected(peer: int):
	seats.leave(peer)
	if not busy:
		publish([])

func fail(reason: String):
	push_error(reason)
	if view:
		view.status(reason)
	if testing or not view:
		get_tree().quit(1)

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
			next.party[actor] = pc
		if not Campaign.valid(next) or not store.write(next):
			seats.leave(peer)
			refused.rpc_id(peer,"Could not save seat.")
			continue
		state = next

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
			row.checkpoint = row.turn < state.turn and FileAccess.file_exists(Store.checkpoint_path(state.timeline,row.turn))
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
	var candidate = state.duplicate(true) if turn == state.turn else Store.previous(state.timeline,turn)
	if not candidate is Dictionary:
		return "Checkpoint unavailable. Original slot still active."
	candidate.origin = {"slot":store.path.get_file().get_basename(),"turn":turn}
	candidate.timeline = Store.timeline_id()
	if not Campaign.valid(candidate) or not destination.write(candidate):
		return "Could not save the branch. Original slot still active."
	store = destination
	state = candidate
	return "Continuing in %s. The original save is unchanged." % slot

@rpc("any_peer","call_remote","reliable")
func request(action: String, target: String, tile: int, revision: int):
	if not multiplayer.is_server() or busy:
		return
	var sender := maxi(1,multiplayer.get_remote_sender_id())
	if sender not in seats.peers:
		return
	if revision != state.turn or not Reach.text_ok(action,500) or not (target == "" or target in Reach.TARGETS):
		return send_view(sender,[],"Action expired. Try again.")
	busy = true
	if view:
		view.status("Resolving…")
	var actor: String = seats.peers[sender]
	action = action.strip_edges().replace("\n"," ").replace("\r"," ")
	if sender == 1 and action.begins_with("/fork "):
		return publish([],fork_campaign(action.trim_prefix("/fork ")))
	var result := {}
	if sender == 1 and "--creative" in args and (action.begins_with("/edit ") or action == "/regenerate"):
		result = await game.revise(state,action)
	elif action == "/ai" and tile == -1:
		var key := Party.current(state) if state.combat else Campaign.companion(state)
		if key and key not in seats.peers.values():
			var copy := state.duplicate(true)
			if await game.ai_turn(copy,key):
				result = {"state":copy,"path":[]}
	else:
		result = await game.turn(state,actor,action,target,tile)
	if not result:
		return publish([],"Unavailable here or out of turn. Check the party and exits.")
	var candidate: Dictionary = result.state
	# A bounded batch prevents an all-companion initiative loop from blocking the host.
	for step in 8:
		var key := Party.current(candidate)
		if not key or not candidate.party[key].ai:
			break
		if not await game.ai_turn(candidate,key):
			break
	await Memory.compact(candidate,game.director.models)
	if can_fork() and candidate.turn > state.turn and not Store.checkpoint(state):
		return publish([],"Could not write a Creative Mode checkpoint. Turn cancelled.")
	if not Campaign.valid(candidate) or not store.write(candidate):
		return publish([],"Validation or save failed. Turn cancelled.")
	state = candidate
	publish(result.path,"",actor)

func publish(path: Array, notice := "", moved := ""):
	busy = false
	admit()
	for peer in seats.peers:
		send_view(peer,path if moved == seats.peers[peer] else [],notice)

func send_view(peer: int,path: Array,notice: String):
	var snapshot := Campaign.snapshot(state,seats.peers[peer])
	snapshot.can_fork = peer == 1 and can_fork()
	if snapshot.current:
		snapshot.can_ai = snapshot.current not in seats.peers.values()
	if peer == 1:
		display(snapshot,path,notice)
	else:
		display.rpc_id(peer,snapshot,path,notice)

@rpc("authority","call_remote","reliable")
func display(snapshot: Dictionary, path: Array, notice: String):
	if not view:
		return
	view.actor = snapshot.actor
	view.refresh(snapshot,path,notice)
	if testing:
		print("Snapshot ", snapshot.turn, " ", snapshot.journal.back())
		if notice or "notes" in snapshot or "Narration unavailable" in snapshot.journal.back():
			get_tree().quit(1)
		elif snapshot.turn == 0:
			submit.call_deferred("Walk to pearl", "relic", snapshot.scene.relic, 0)
		elif snapshot.turn == 1:
			submit.call_deferred("I scoop up the pearl in my scarf.", "relic", -1, 1)
		elif snapshot.turn == 2 and "pearl" in snapshot.inventory:
			submit.call_deferred("Walk to gate", "gate", snapshot.scene.gate, 2)
		elif snapshot.turn == 3:
			submit.call_deferred("I fit the pearl into the gate to open it.", "gate", -1, 3)
		else:
			get_tree().quit(0 if snapshot.open and snapshot.inventory.is_empty() else 1)
