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
			sent = true
			app.view.walk(positions[s.turn+1][0 if expected == "host" else 1])
	push_error("Timeout waiting for "+expected+" after "+app.view.hint.text)
	quit(1)
