extends SceneTree

const Campaign = preload("res://game/campaign.gd")
const Entities = preload("res://engine/entities.gd")
const Region = preload("res://game/region.gd")
const Schedules = preload("res://game/schedules.gd")
const LongMemory = preload("res://engine/long_memory.gd")
const Transport = preload("res://engine/transport.gd")
const V5Store = preload("res://engine/v5_store.gd")
const LoomTree = preload("res://client/loom_tree.gd")

func _initialize():
	await _run_all()
	print("PASS m7_release")
	quit()

func _run_all() -> void:
	assert(_test_encrypted_transport_seats_and_eavesdropping())
	assert(_test_atomic_save_and_crash_recovery())
	assert(_test_visual_loom_tree())
	assert(await _test_200_turn_integrated_soak())

func _test_encrypted_transport_seats_and_eavesdropping() -> bool:
	var net := Transport.new()
	var host := net.init_host_session()
	assert(host.ok and not host.invite_code.is_empty() and host.fingerprint.length() == 16)
	assert(net.host_dtls_options() != null and net.client_dtls_options(net.server_cert) != null)
	# Invite code verification with optional passphrase
	var code := net.generate_invite("iron-gate")
	assert(net.verify_invite(code, "iron-gate"))
	assert(not net.verify_invite(code, "wrong-pass"))
	assert(not net.verify_invite("DEAD-BEEF", "iron-gate"))

	# 4 co-op seats, seat recovery, companion assignment, turn-contention queue, eavesdropping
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

	# Turn-contention FIFO queue + pause guard
	assert(net.enqueue_turn("s1", p1, "attack"))
	assert(net.enqueue_turn("s2", comp, "hide"))
	net.paused = true
	assert(not net.enqueue_turn("s2", p2, "cast"))
	net.paused = false
	var first := net.dequeue_turn()
	var second := net.dequeue_turn()
	assert(first.actor_id == p1 and second.actor_id == comp)

	# Co-op dialogue eavesdropping includes s1 & s2 at tavern, excludes s3 at road
	var listeners := net.dialogue_listeners(s, tavern)
	assert(listeners.size() == 2)
	assert(not tok2.is_empty())
	return true

func _test_atomic_save_and_crash_recovery() -> bool:
	var s := Campaign.new_campaign("Crash Recovery Test")
	var site := Campaign.add_site(s, {"name": "Safe Haven"})
	var hero := Entities.create_actor(s, {"name": "Rowan", "class_id": "fighter", "control": "player", "site_id": site, "at": 5})
	Entities.add_to_party(s, hero)
	var save_path := ProjectSettings.globalize_path("user://m7_crash_test.json")

	# Save turn 1, then save turn 2 (rotating turn 1 to .bak)
	s.turn = 1
	assert(V5Store.save_atomic(save_path, s))
	s.turn = 2
	assert(V5Store.save_atomic(save_path, s))
	var ok_load := V5Store.load_safe(save_path)
	assert(ok_load.ok and not ok_load.recovered_from_backup and int(ok_load.state.turn) == 2)

	# Simulate abrupt power-loss corruption of primary save file
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	f.store_string("{\"version\": 5, \"corrupt_truncated")
	f.close()
	var rec := V5Store.load_safe(save_path)
	assert(rec.ok and rec.recovered_from_backup and int(rec.state.turn) == 1)
	assert(Campaign.valid(rec.state))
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
	var seeded := await Region.seed_region(s, null)
	var hub: String = seeded.hub_id
	var hero := Entities.create_actor(s, {"name": "Rowan", "class_id": "paladin", "control": "player", "site_id": hub, "at": 4})
	Entities.add_to_party(s, hero)
	var npc := Entities.create_actor(s, {"name": "Elder Voss", "class_id": "cleric", "control": "npc", "site_id": hub, "at": 6})
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026

	s.turn = 3
	LongMemory.record_fact(s, "promise", "Rowan vowed to recover Elder Voss's bronze astrolabe.", {"site": hub, "actors": [hero, npc], "notable": true})
	for t in range(4, 201):
		s.turn = t
		LongMemory.record_fact(s, "event", "Turn %d: Patrols moved along the ridge road." % t, {"site": hub})
		if t % 25 == 0:
			Region.advance_offscreen_factions(s, 1)
			Schedules.sync_schedules(s)
	assert(LongMemory.total_facts(s) >= 198)
	var hits := LongMemory.retrieve(s, "bronze astrolabe", {"actors": [npc]}, 3)
	assert(not hits.is_empty() and "astrolabe" in hits[0].text)
	assert(Campaign.valid(s))
	return true
