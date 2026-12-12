extends Node

const Reach = preload("res://game/reach.gd")
const Rules = preload("res://rules/fifth.gd")
const Director = preload("res://game/director.gd")
const Store = preload("res://engine/store.gd")
const Models = preload("res://inference/models.gd")
const View = preload("res://client/view.gd")

var game := Reach.new(Rules)
var state := {}
var director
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
	var online := dedicated or "--host" in args or joining != ""
	var live := "--live" in args
	var slot := option("--slot", "live" if live else "demo")
	if not slot.is_valid_identifier():
		return fail("Invalid save slot.")
	if not dedicated:
		view = View.new()
		add_child(view)
		view.command.connect(submit)
		view.status("Connecting…" if joining else "Preparing the crossing…")
	if online:
		var peer := ENetMultiplayerPeer.new()
		var port := int(option("--port","7134"))
		var err := peer.create_server(port, 4) if not joining else peer.create_client(joining, port)
		if err != OK:
			return fail("Network unavailable.")
		multiplayer.multiplayer_peer = peer
		multiplayer.server_disconnected.connect(func(): fail("Host disconnected."))
		multiplayer.connection_failed.connect(func(): fail("Could not connect."))
		if joining:
			return
		multiplayer.peer_connected.connect(welcome)
	store = Store.new(slot)
	var provider = Models.new() if live else null
	if provider:
		add_child(provider)
	director = Director.new(provider)
	if FileAccess.file_exists(store.path):
		var saved = store.read()
		if not Reach.valid(saved):
			return fail("Invalid save. Original preserved at " + store.path)
		saved.scene = Reach.layout(saved.scene)
		saved.turn = int(saved.turn)
		saved.at = int(saved.at)
		state = saved
	else:
		state = await director.begin()
		if not Reach.valid(state) or not store.write(state):
			return fail("Scene generation or save failed. Check endpoints and slot.")
	print("Ready: ", store.path)
	publish([])

func fail(reason: String):
	push_error(reason)
	if view:
		view.status(reason)
	if testing or not view:
		get_tree().quit(1)

func welcome(id):
	if not state.is_empty() and Reach.valid(state):
		display.rpc_id(id, Reach.public_view(state), [], "")

func submit(action: String, target: String, tile: int, revision: int):
	if multiplayer.is_server():
		request(action, target, tile, revision)
	else:
		request.rpc_id(1, action, target, tile, revision)

@rpc("any_peer", "call_remote", "reliable")
func request(action: String, target: String, tile: int, revision: int):
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if busy or state.is_empty() or revision != state.turn or not Reach.text_ok(action, 500) or not (target == "" or target in Reach.TARGETS):
		if sender:
			welcome(sender)
		return
	busy = true
	if view:
		view.status("Resolving…")
	action = action.strip_edges().replace("\n"," ")
	var move := tile != -1
	if move:
		action = "Walk to tile " + str(tile)
	var op = "move" if move else await director.interpret(state, action, target)
	var result := game.resolve(state, op, randi_range(1,20), tile)
	if result.is_empty():
		return publish([], "No valid action. Try again.")
	var candidate: Dictionary = result.state
	var line: String = "Player: " + action + "\nTable: " + result.outcome
	if not move:
		var prose = await director.narrate(candidate, action, result.outcome)
		if not prose.is_empty():
			line += "\nDM: " + prose
		elif director.models:
			line += "\nNarration unavailable."
	candidate.turn += 1
	candidate.journal.append(line)
	if not Reach.valid(candidate) or not store.write(candidate):
		return publish([], "Save failed. Turn cancelled.")
	state = candidate
	publish(result.path)

func publish(path: Array, notice := ""):
	busy = false
	var snapshot := Reach.public_view(state)
	if multiplayer.get_peers().size():
		display.rpc(snapshot, path, notice)
	if view:
		display(snapshot, path, notice)

@rpc("authority", "call_remote", "reliable")
func display(snapshot: Dictionary, path: Array, notice: String):
	if not view:
		return
	view.refresh(snapshot, path, notice)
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
