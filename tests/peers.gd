extends SceneTree

# Use the real Campaign node and its multiplayer RPCs in three separate processes.
const PRIVATE_MARKER := "peers-test-private-note"
var app = preload("res://main.tscn").instantiate()
var sent := false
var denied := false

func _initialize():
	root.add_child(app)
	test.call_deferred()

func check(ok: bool, message: String):
	if not ok:
		push_error(message)
		quit(1)
		assert(false,message)

func test():
	var args := OS.get_cmdline_user_args()
	if "--split-disconnect" in args:
		await split_disconnect("--server" in args)
		return
	var resumed := "--resume" in args
	var initial := 2 if resumed else 0
	var first := "p2" if resumed else "host"
	if "--server" in args:
		check(not app.state.is_empty(),"Authority failed to initialize")
		check(app.state.turn == initial,"Unexpected saved revision")
		check(app.state.notes == PRIVATE_MARKER,"Missing server-only note")
		check(app.view == null,"Dedicated server created a view")
		if resumed:
			check(app.state.claims.size() == 2,"Lost saved claims")
		print("SERVER READY")
		return
	var expected := "host" if app.option("--profile","") == "north" else "p2"
	var deadline := Time.get_ticks_msec() + 10000
	var joined := false
	var asked := false
	while Time.get_ticks_msec() < deadline:
		await process_frame
		var s: Dictionary = app.view.snapshot
		if not s:
			continue
		check(app.game == null and app.state.is_empty(),"Authority initialized on a client")
		check(s.actor == expected,"Wrong seat for profile")
		var payload := JSON.stringify(s)
		for secret in [PRIVATE_MARKER, '"notes"', '"claims"', '"private_event"', '"places"']:
			check(not payload.contains(secret),"Leaked server data")
		check(not s.has("clarifications") and (expected == "host" or not s.has("clarification")),"Leaked another seat's clarification")
		check(s.at == s.party[expected].at,"Another member's position in personal snapshot")
		if not joined:
			check(s.turn == initial,"Joined at wrong revision")
			print("JOINED ",expected)
			joined = true
		if s.party.size() != 2 or not FileAccess.file_exists(app.option("--barrier","")):
			continue
		if not denied:
			check(s.controllable == [expected],"Seat can control another player's member")
			denied = true
			app.view.send("/switch " + ("p2" if expected == "host" else "host"))
			continue
		if app.view.waiting and not sent:
			continue
		var positions := [[56,56],[48,56],[48,57],[48,58],[49,58]]
		check(s.turn >= initial and s.turn <= initial+2,"Unexpected turn")
		check(s.party.host.at == positions[s.turn][0] and s.party.p2.at == positions[s.turn][1],"Movement affected the wrong seat")
		if s.turn == initial + 2:
			check(sent,"Movement was not submitted by this client")
			var panel = app.view.history
			app.view.toggle_panel("History")
			while panel.summary.text == "Reading journal…" and Time.get_ticks_msec() < deadline:
				await process_frame
			var text: String = panel.book.get_parsed_text()
			check("Walk to tile" in text and PRIVATE_MARKER not in text,"Journal disclosure or empty result")
			check(not panel.branch.visible,"Remote client given local controls")
			print("PASS ",expected," revision ",s.turn)
			quit()
			return
		if not sent and s.turn == initial + (0 if expected == first else 1):
			if not resumed and expected == "host" and not asked:
				asked = true
				app.view.send("I stab the keeper unless she surrenders")
				continue
			if not resumed and expected == "host":
				check(s.has("clarification") and s.clarification.options.size() == 2,"Host never received a private clarification")
				print("PASS host received a private clarification")
			sent = true
			app.view.walk(positions[s.turn+1][0 if expected == "host" else 1])
	push_error("Timeout waiting for "+expected+" after "+app.view.hint.text)
	quit(1)

func split_disconnect(server: bool):
	var deadline := Time.get_ticks_msec() + 10000
	if server:
		print("SERVER READY")
		while app.seats.peers.size() < 2 and Time.get_ticks_msec() < deadline:
			await process_frame
		check(app.seats.peers.size() == 2,"Both seats must be connected before the encounter")
		var s: Dictionary = app.state.duplicate(true)
		s.open = true
		s.party.p2.at = s.scene.gate
		app.game.rng.seed = 91
		var crossing: Dictionary = await app.game.turn(s,"p2","/travel quay","",-1)
		var encounter: Dictionary = await app.game.turn(crossing.state,"p2","/op challenge","",-1)
		check(encounter and app.Campaign.valid(encounter.state),"Could not start the split encounter")
		check(app.Party.current(encounter.state) == "p2" and not encounter.state.party.p2.ai,
			"The current combatant must be the guest, not a recruited AI")
		app.state = encounter.state
		app.publish([])
		var revision: int = app.state.turn
		var host: Dictionary = app.state.party.host.duplicate(true)
		while app.seats.peers.size() == 2 and Time.get_ticks_msec() < deadline:
			await process_frame
		check(app.seats.peers.values() == ["host"],"The guest did not disconnect")
		print("GUEST DISCONNECTED")
		while app.state.turn == revision and Time.get_ticks_msec() < deadline:
			await process_frame
		check(app.state.turn == revision+1 and app.Campaign.valid(app.state) and app.store.read().turn == revision+1,
			"The delegated combat turn was not committed")
		check(app.state.world.id == "quay" and app.state.party.host == host and not app.state.party.p2.ai,
			"Delegation changed the host’s position or converted the guest to a companion")
		print("DELEGATION SAVED")
		return

	var north: bool = app.option("--profile","") == "north"
	var ready: String = app.option("--barrier","") + "-split"
	var joined := false
	var revision := -1
	var delegated := false
	while Time.get_ticks_msec() < deadline:
		await process_frame
		var s: Dictionary = app.view.snapshot
		if s.is_empty():
			continue
		if not joined:
			print("JOINED ",s.actor)
			joined = true
		if not s.party.has("p2") or s.party.p2.site != "quay":
			continue
		if not north:
			check(s.actor == "p2" and s.current == "p2","Guest is not taking a solo turn at Quay")
			if FileAccess.file_exists(ready):
				app.multiplayer.multiplayer_peer.close()
				print("PASS guest left the remote encounter")
				quit()
				return
			continue
		check(s.actor == "host" and s.world.id == "court" and s.combat.is_empty() and not s.can_switch,
			"Delegation must not move the host, expose the encounter, or transfer ownership")
		if revision < 0:
			check(not s.can_ai,"The host could delegate the connected guest's turn")
			revision = s.turn
			var signal_file := FileAccess.open(ready,FileAccess.WRITE)
			check(signal_file != null,"Could not signal the guest to disconnect")
			signal_file.close()
		elif not delegated and s.can_ai:
			delegated = true
			app.view.send("/ai")
		elif delegated and s.turn > revision:
			check(s.turn == revision+1 and s.party.p2.site == "quay",
				"AI delegation did not take one turn for the guest at Quay")
			print("PASS disconnected guest’s remote combat turn delegated")
			quit()
			return
	check(false,"Disconnected guest’s remote combat turn did not advance")
