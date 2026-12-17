extends SceneTree

const Campaign = preload("res://game/expedition.gd")
const Loom = preload("res://engine/loom.gd")
const Store = preload("res://engine/store.gd")

func _initialize():
	run.call_deferred()

func run():
	var game := Campaign.new(null)
	var before := Campaign.authored("res://content/harbor.xml")
	assert(await game.initialize(before,false,"standard"))
	assert((await game.weave_loom(before,3)).is_empty())
	before.party.host.at = before.scene.keeper
	before.at = before.scene.keeper
	before.chronicle.agenda.court = 1
	var before_hash := Loom.fingerprint(before)
	var action := {"actor":"host","seat":"host","target":"","tile":-1,"controlled":["host"],
		"action":"I stab %s twice" % before.residents[Campaign.Residents.local_id(before)].name}
	game.rng.seed = 56
	var current: Dictionary = (await game.run_table_turn(before,action)).state
	Loom.record(before,current,action)
	var tree: Dictionary = current.loom_history
	var head: Dictionary = tree.nodes[tree.head]
	var parent: String = head.parent
	var stable := "12345678901234567890123456789012"
	tree.nodes[stable] = tree.nodes[parent]
	tree.nodes.erase(parent)
	tree.order[0] = stable
	head.parent = stable
	assert(Campaign.valid(current))
	var saved := JSON.stringify(current)
	var rng_after := game.rng.state
	var offered := await game.weave_loom(current,5)
	var replays := offered.filter(func(branch): return branch.kind == "replay")
	assert(replays.size() == 5 and offered.size() == 6 and game.rng.state == rng_after and saved == JSON.stringify(current))
	var again := await game.weave_loom(current,5)
	for index in offered.size():
		assert(offered[index].prose == again[index].prose and offered[index].id != again[index].id)
	assert(not game.apply_loom(current,offered[0].id))
	assert(not game.apply_loom(current,"You teleport and receive a pearl."))
	var stale := current.duplicate(true)
	stale.guide = "Changed without advancing time."
	assert(not game.apply_loom(stale,again[0].id))
	stale.clarifications = {"host":{}}
	assert((await game.weave_loom(stale,5)).is_empty())
	offered = await game.weave_loom(current,5)
	var harmed := offered.filter(func(branch): return "attacked" in branch.prose)
	var failed := offered.filter(func(branch): return "Failure" in branch.prose)
	assert(not harmed.is_empty() and not failed.is_empty())
	var picked := game.apply_loom(current,harmed[0].id)
	assert(picked and Campaign.valid(picked.state) and not game.apply_loom(current,harmed[0].id))
	assert(picked.state.journal.back() == harmed[0].prose and picked.state.turn == current.turn)
	assert(picked.state.chronicle.facts.any(func(f): return f.kind == "harmed"))
	assert(picked.state.chronicle.agenda.court > before.chronicle.agenda.court)
	assert(saved == JSON.stringify(current) and before_hash == Loom.fingerprint(before))
	assert(picked.state.loom_history.nodes[picked.state.loom_history.head].parent == stable)

	var store := Store.new("loom_" + str(OS.get_process_id()))
	assert(store.write(picked.state))
	var restored: Dictionary = store.read()
	assert(Campaign.upgrade(restored) and restored == picked.state)
	# A v4 save can have a stale character sheet in every historical node.
	var legacy := restored.duplicate(true)
	make_legacy(legacy)
	for node in legacy.loom_history.nodes.values():
		make_legacy(node.state)
	assert(Campaign.upgrade(legacy))
	check_migrated(legacy)
	for node in legacy.loom_history.nodes.values():
		check_migrated(node.state)
	assert(store.write(legacy))
	var migrated: Dictionary = store.read()
	assert(Campaign.upgrade(migrated) and migrated == legacy)
	var old_branch: Dictionary = migrated.loom_history.nodes[stable].state
	var gear: Dictionary = old_branch.loadouts.host
	old_branch.items.axe = Campaign.Simulation.Items.create_instance("axe","greataxe")
	gear.inventory.append("axe")
	gear.equipment.main_hand = "axe"
	assert(gear.equipment.has("off_hand") and not Campaign.valid(migrated))
	assert(Campaign.upgrade(migrated) and not gear.equipment.has("off_hand"))
	assert("host_shield" in gear.inventory and gear.equipment.main_hand == "axe")
	var fresh := Campaign.new(null)
	assert(not fresh.apply_loom(restored,offered.back().id))
	var history := await fresh.weave_loom(restored,0)
	var root: Array = history.filter(func(branch): return branch.kind == "history" and branch.turn == 0)
	assert(root.size() == 1)
	var rewound: Dictionary = fresh.apply_loom(restored,root[0].id).state
	assert(Loom.fingerprint(rewound) == Loom.fingerprint(before) and Campaign.valid(rewound))
	assert(rewound.loom_history.nodes.size() == 3 and rewound.loom_history.head == stable)
	assert(rewound.chronicle.agenda == before.chronicle.agenda)
	var guided := restored.duplicate(true)
	guided.guide = "Current notes, not the notes from the original turn."
	var guided_choices := await fresh.weave_loom(guided,2)
	assert(guided_choices.filter(func(branch): return branch.kind == "replay").size() == 2)
	var guided_pick := fresh.apply_loom(guided,guided_choices[0].id)
	assert(guided_pick.state.guide == guided.guide)
	guided_choices = await fresh.weave_loom(guided,0)
	var guided_root: Dictionary = guided_choices.filter(func(branch): return branch.turn == 0)[0]
	assert(fresh.apply_loom(guided,guided_root.id).state.guide == guided.guide)
	DirAccess.remove_absolute(store.path)

	var advancing := rewound
	for i in 10:
		var next := Loom.snapshot(advancing).duplicate(true)
		assert(Campaign.push_entry(next,"Table: Time passes."))
		Loom.record(advancing,next,{})
		advancing = next
		assert(Campaign.valid(advancing) and advancing.loom_history.nodes.size() <= Loom.MAX_NODES)
	assert(advancing.loom_history.nodes.size() == Loom.MAX_NODES)
	var full_choices := await fresh.weave_loom(advancing,0)
	var oldest: Dictionary = full_choices[0]
	var oldest_state: Dictionary = fresh.apply_loom(advancing,oldest.id).state
	var oldest_id: String = oldest_state.loom_history.head
	var next_turn: Dictionary = (await game.run_table_turn(oldest_state,action)).state
	Loom.record(oldest_state,next_turn,action)
	assert(Campaign.valid(next_turn) and next_turn.loom_history.nodes.size() == Loom.MAX_NODES)
	assert(Loom.replay_source(next_turn).parent == oldest_id)
	assert((await fresh.weave_loom(next_turn,2)).any(func(branch): return branch.kind == "replay"))
	assert(store.write(restored) and not restored.has("timeline"))
	var app = preload("res://main.tscn").instantiate()
	app.args = PackedStringArray(["--offline","--creative","--slot=loom_" + str(OS.get_process_id())])
	get_root().add_child(app)
	assert(app.state.has("timeline") and Campaign.valid(app.state))
	assert(not Loom.replay_source(app.state).is_empty())
	var resumed: Array = await app.game.weave_loom(app.state,0)
	var resumed_root: Dictionary = resumed.filter(func(branch): return branch.turn == 0)[0]
	await app.request("/loom_pick " + resumed_root.id,"",-1,app.request_revision)
	assert(app.state.turn == 0 and app.state.timeline == store.read().timeline)
	DirAccess.remove_absolute(store.path)
	app.queue_free()
	print("PASS Loom seeded replay, isolated ledger and time, stale offers, save/reload, rewind and bounded history")
	quit()

func make_legacy(s: Dictionary):
	s.version = 4
	var old := {"actors":s.loadouts,"sites":{"court":{"surfaces":{"18":{"kind":"fire"}}}},
		"chronicle":s.memory.chronicle,"dossiers":s.memory.dossiers,"clock_minutes":880,"clock_turn":s.turn}
	old.actors.host.sheet = {"hp":999}
	for key in Campaign.Simulation.ROOT_DEFAULTS:
		if key != "loadouts":
			old[key] = s[key]
		s.erase(key)
	for key in ["memory","clock_minutes","clock_turn"]:
		s.erase(key)
	s.v5 = old

func check_migrated(s: Dictionary):
	assert(s.version == 5 and not s.has("v5") and not s.loadouts.host.has("sheet"))
	assert(s.clock_minutes == 880 and s.world.places.court.surfaces["18"].kind == "fire")
	var snapshot := Campaign.snapshot(s,"host")
	assert(snapshot.simulation.actors.host.sheet.hp == s.party.host.hp)
	assert(snapshot.defense == snapshot.simulation.actors.host.ac)
	var shield: String = s.loadouts.host.equipment.off_hand
	s.loadouts.host.equipment.erase("off_hand")
	assert(Campaign.Party.defense(s,"host") == snapshot.defense - 2)
	s.loadouts.host.equipment.off_hand = shield
