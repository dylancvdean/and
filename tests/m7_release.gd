extends SceneTree

const Campaign = preload("res://tests/rules_fixture.gd")
const Entities = preload("res://engine/entities.gd")
const Schedules = preload("res://game/schedules.gd")
const LongMemory = preload("res://engine/long_memory.gd")
const Transport = preload("res://engine/transport.gd")
const Store = preload("res://engine/store.gd")
const LoomTree = preload("res://client/loom_tree.gd")

func _initialize():
	assert(_test_encrypted_transport_seats_and_eavesdropping())
	assert(_test_atomic_save_and_crash_recovery())
	assert(_test_visual_loom_tree())
	assert(_test_200_turn_integrated_soak())
	print("PASS m7_release")
	quit()

func _test_encrypted_transport_seats_and_eavesdropping() -> bool:
	var net := Transport.new()
	var host := net.init_host_session()
	assert(host.ok and not host.invite_code.is_empty() and host.fingerprint.length() == 16)
	assert(net.host_dtls_options() != null and net.client_dtls_options(net.server_cert) != null)
	var code := net.generate_invite("iron-gate")
	assert(net.verify_invite(code, "iron-gate"))
	assert(not net.verify_invite(code, "wrong-pass"))
	assert(not net.verify_invite("DEAD-BEEF", "iron-gate"))

	var s := Campaign.new_campaign("Co-op Table")
	var tavern := Campaign.add_site(s, {"name": "The Crossroads"})
	var road := Campaign.add_site(s, {"name": "North Road"})
	var p1 := Entities.create_actor(s, {"name": "Rowan", "class_id": "fighter", "control": "player", "seat": "s1", "site_id": tavern, "at": 1})
	var p2 := Entities.create_actor(s, {"name": "Lyra", "class_id": "wizard", "control": "player", "seat": "s2", "site_id": tavern, "at": 2})
	var p3 := Entities.create_actor(s, {"name": "Bram", "class_id": "cleric", "control": "player", "seat": "s3", "site_id": road, "at": 3})
	var comp := Entities.create_actor(s, {"name": "Vex", "class_id": "rogue", "control": "companion", "site_id": tavern, "at": 4})

	var tok1 := net.issue_seat("s1", 101, p1)
	var tok2 := net.issue_seat("s2", 102, p2)
	net.issue_seat("s3", 103, p3)
	assert(net.reclaim_seat("s1", tok1, 201))
	assert(not net.reclaim_seat("s1", "forged_token", 999))
	assert(net.assign_companion(comp, "s2"))
	assert(net.can_control("s2", comp) and not net.can_control("s1", comp))

	assert(net.enqueue_turn("s1", p1, "attack"))
	assert(net.enqueue_turn("s2", comp, "hide"))
	net.paused = true
	assert(not net.enqueue_turn("s2", p2, "cast"))
	net.paused = false
	var first := net.dequeue_turn()
	var second := net.dequeue_turn()
	assert(first.actor_id == p1 and second.actor_id == comp)

	var listeners := net.dialogue_listeners(s, tavern)
	assert(listeners.size() == 2)
	assert(not tok2.is_empty())
	return true

func _test_atomic_save_and_crash_recovery() -> bool:
	var st := Store.new("m7_crash_test")
	var d1 := {"turn": 1, "journal": ["Turn 1"], "pages": []}
	var d2 := {"turn": 2, "journal": ["Turn 1", "Turn 2"], "pages": []}
	assert(st.write(d1))
	assert(st.write(d2))
	var ok_load = st.read()
	assert(ok_load is Dictionary and int(ok_load.turn) == 2)

	var f := FileAccess.open(st.path, FileAccess.WRITE)
	f.store_string("{\"corrupt_truncated")
	f.close()
	var rec = st.read()
	assert(rec is Dictionary and int(rec.turn) == 1)
	DirAccess.remove_absolute(st.path)
	DirAccess.remove_absolute(st.path + ".bak")
	return true

func _test_visual_loom_tree() -> bool:
	var ui := LoomTree.new()
	root.add_child(ui)
	var count := ui.render_tree({
		"head": "n3",
		"order": ["n1", "n2", "n3"],
		"nodes": {
			"n1": {"parent": "", "turn": 1, "summary": "Entered the taproom"},
			"n2": {"parent": "n1", "turn": 2, "summary": "Persuaded Maren (Success)"},
			"n3": {"parent": "n1", "turn": 2, "summary": "Intimidated Maren (Combat!)"}
		}
	})
	assert(count == 3 and ui.item_map.size() == 3)
	assert("★" in ui.item_map["n3"].get_text(0))
	ui.queue_free()
	return true

func _test_200_turn_integrated_soak() -> bool:
	var s := Campaign.new_campaign("200-Turn Soak Campaign")
	var hub := Campaign.add_site(s, {"name": "The Crossroads"})
	var hero := Entities.create_actor(s, {"name": "Rowan", "class_id": "paladin", "control": "player", "site_id": hub, "at": 4})
	Entities.add_to_party(s, hero)
	var npc := Entities.create_actor(s, {"name": "Elder Voss", "class_id": "cleric", "control": "npc", "site_id": hub, "at": 6})

	s.turn = 3
	LongMemory.record_fact(s, "promise", "Rowan vowed to recover Elder Voss's bronze astrolabe.", {"site": hub, "actors": [hero, npc], "notable": true})
	for t in range(4, 201):
		s.turn = t
		LongMemory.record_fact(s, "event", "Turn %d: Patrols moved along the ridge road." % t, {"site": hub})
		if t % 25 == 0:
			Schedules.sync_schedules(s)
	assert(LongMemory.total_facts(s) >= 198)
	var hits := LongMemory.retrieve(s, "bronze astrolabe", {"actors": [npc]}, 3)
	assert(not hits.is_empty() and "astrolabe" in hits[0].text)
	assert(Campaign.valid(s))
	return true
