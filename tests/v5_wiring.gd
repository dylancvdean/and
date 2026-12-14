extends SceneTree

const Campaign = preload("res://game/expedition.gd")
const V5Bridge = preload("res://game/v5_bridge.gd")
const Store = preload("res://engine/store.gd")

func _initialize():
	call_deferred("_run")

func _run():
	var game := Campaign.new(null)
	game.rng.seed = 42
	var s := await game.begin_story({"title": "Ashen Crown", "premise": "A stolen crown ignites war along the river.", "biome": "grove"})
	assert(not s.is_empty())
	assert(await game.initialize(s, false, "standard"))
	assert(Campaign.valid(s))

	# 1. Multi-NPC scene + v5 snapshot projection
	var snap := Campaign.snapshot(s, "host")
	assert(snap.npcs.size() >= 2, "Story site should have primary + ambient NPCs")
	assert(snap.has("v5_snap") and "host" in snap.v5_snap.actors)

	# 2. M1: SRD class switch + item equip
	var r_cls := await game.turn(s, "host", "/srd_class wizard", "", -1)
	assert(r_cls and "Wizard" in r_cls.state.journal.back())
	s = r_cls.state
	var r_eq := await game.turn(s, "host", "/equip host_longsword main_hand", "", -1)
	assert(r_eq and "equips" in r_eq.state.journal.back())
	s = r_eq.state

	# 3. M2: Grounding mode + composable effect command
	var r_gm := await game.turn(s, "host", "/grounding stream_fast", "", -1)
	assert(r_gm and r_gm.state.grounding_mode == "stream_fast")
	s = r_gm.state

	# 4. M3: Inline dialogue skill check with NPC
	var npc_id: String = str(snap.npcs[0].id)
	var r_dlg := await game.turn(s, "host", "/dialogue_check %s persuasion 5 Please share what you know." % npc_id, "", -1)
	assert(r_dlg and "d20 (" in r_dlg.state.journal.back() and "Persuasion" in r_dlg.state.journal.back())
	s = r_dlg.state

	# 5. M4: SRD spell casting + elemental surface + hide + rest
	var r_cast := await game.turn(s, "host", "/cast fireball 18", "", -1)
	assert(r_cast and "fire surface" in r_cast.state.journal.back())
	s = r_cast.state
	var snap2 := Campaign.snapshot(s, "host")
	assert(not snap2.v5_snap.surfaces.is_empty(), "Fireball should create a surface on the site")

	var r_hide := await game.turn(s, "host", "/hide", "", -1)
	assert(r_hide and "d20 (" in r_hide.state.journal.back())
	s = r_hide.state

	var r_rest := await game.turn(s, "host", "/rest long", "", -1)
	assert(r_rest and not r_rest.state.journal.back().is_empty())
	s = r_rest.state

	# 6. M5: Long-horizon episodic memory recall
	var recalled := V5Bridge.recalled_memory_block(s, "fireball persuasion")
	assert(not recalled.is_empty(), "LongMemory should recall recorded turns")

	# 7. M7: Store atomic .bak crash recovery
	var slot := "v5_wiring_bak_test"
	var st := Store.new(slot)
	assert(st.write(s))
	assert(st.write(s)) # ensures .bak exists
	var f := FileAccess.open(st.path, FileAccess.WRITE)
	f.store_string("{corrupt")
	f.close()
	var recovered = st.read()
	assert(recovered is Dictionary and recovered.turn == s.turn, "Store should recover from .bak")
	DirAccess.remove_absolute(st.path)
	DirAccess.remove_absolute(st.path + ".bak")

	assert(Campaign.valid(s))
	print("PASS v5_wiring (M1-M7 live runtime integration)")
	quit(0)
