extends SceneTree

const Campaign = preload("res://game/campaign.gd")
const Entities = preload("res://engine/entities.gd")
const Prefabs = preload("res://engine/prefabs.gd")
const Combat = preload("res://game/combat.gd")
const World25D = preload("res://client/world_25d.gd")
const DiceTray = preload("res://client/dice_tray.gd")
const DialogueStage = preload("res://client/dialogue_stage.gd")
const PaperDoll = preload("res://client/paper_doll.gd")
const PresetEditor = preload("res://client/preset_editor.gd")
const NeuralAudio = preload("res://client/neural_audio.gd")
const LaunchMenuV5 = preload("res://client/launch_menu_v5.gd")

func _initialize():
	await _run_all()
	print("PASS m6_client_25d")
	quit()

func _run_all() -> void:
	assert(_test_zero_legacy_client_coupling())
	assert(_test_25d_world_camera_lighting_and_aoe())
	assert(_test_dice_tray_and_dialogue_stage_flow())
	assert(_test_paper_doll_preset_editor_and_audio())
	assert(await _test_launch_menu_layout_under_plain_node())

func _test_zero_legacy_client_coupling() -> bool:
	var files := [
		"res://client/world_25d.gd",
		"res://client/dice_tray.gd",
		"res://client/dialogue_stage.gd",
		"res://client/paper_doll.gd",
		"res://client/preset_editor.gd",
		"res://client/neural_audio.gd"
	]
	for path in files:
		var src := FileAccess.get_file_as_string(path).to_lower()
		assert(not src.is_empty())
		for forbidden in ["pearl", "tide gate", "lantern reach", "shore", "survey", "quests.webs"]:
			assert(forbidden not in src)
	return true

func _test_25d_world_camera_lighting_and_aoe() -> bool:
	var s := Campaign.new_campaign("2.5D Showcase")
	var tavern := Prefabs.populate_prefab(s, "tavern_hearth", {"name": "The Red Hearth", "description": "Warm firelight and oak beams."})
	var hero := Entities.create_actor(s, {"name": "Rowan", "class_id": "fighter", "control": "player", "site_id": tavern, "at": 24})
	var npc := Entities.create_actor(s, {"name": "Maren", "class_id": "bard", "control": "npc", "disposition": "friendly", "site_id": tavern, "at": 26})
	Entities.add_to_party(s, hero)
	Combat.apply_surface(s, tavern, 30, "fire", 3)
	var snap := Campaign.snapshot(s, hero)
	snap.site.layout = s.sites[tavern].layout.duplicate(true)

	var world := World25D.new()
	root.add_child(world)
	world.render_snapshot(snap)
	assert(world.actor_nodes.size() == 2)
	assert(world.wall_nodes.size() == 4)
	assert(world.lights_root.get_child_count() >= 1) # lit hearth OmniLight3D
	assert(world.surfaces_root.get_child_count() == 1)
	# Interior wall cutaway hides at least one front-facing wall
	var hidden_walls := 0
	for side in world.wall_nodes:
		if not world.wall_nodes[side].visible:
			hidden_walls += 1
	assert(hidden_walls >= 1)
	# Free 360° orbit & actor framing
	var yaw_before: float = world.orbit_yaw
	world.orbit_delta(1.2, -0.1, -2.0)
	assert(not is_equal_approx(world.orbit_yaw, yaw_before))
	assert(world.frame_actor(hero))
	# Tactical AoE hex preview
	var aoe_count := world.show_aoe_preview(25, 1, "sphere")
	assert(aoe_count == 9)
	world.clear_overlays()
	assert(world.overlays_root.get_child_count() == 0)
	world.queue_free()
	return true

func _test_dice_tray_and_dialogue_stage_flow() -> bool:
	var tray := DiceTray.new()
	root.add_child(tray)
	var finished := []
	tray.roll_finished.connect(func(r): finished.append(r))
	tray.present_roll({
		"actor_name": "Rowan", "skill": "persuasion", "dc": 15,
		"die": 8, "alt_die": 14, "mode": "advantage",
		"bonuses": [{"label": "+3 CHA", "value": 3}, {"label": "+1d4 Guidance", "value": 2}],
		"success": true
	})
	assert(tray.visible and tray.animating)
	# Instant Space/Click skip snaps directly to authoritative total (14 + 3 + 2 = 19)
	tray.skip_animation()
	assert(not tray.animating and finished.size() == 1)
	assert(finished[0].kept_die == 14 and finished[0].total == 19)
	assert(tray.verdict_label.text == "SUCCESS")

	var stage := DialogueStage.new()
	root.add_child(stage)
	stage.open_stage({
		"npc_id": "actor_002", "npc_name": "Maren", "disposition": "wary", "rapport": 1,
		"greeting": "What brings you here?",
		"angles": [
			{"id": "p1", "tag": "[Persuasion]", "skill": "persuasion", "text": "Ask about the watch."},
			{"id": "i1", "tag": "[Insight]", "skill": "insight", "text": "Read her expression."}
		]
	})
	assert(stage.visible and stage.angles_box.get_child_count() == 2)
	stage.begin_stream_reply()
	stage.append_stream_chunk("Keep your voice low—")
	stage.append_stream_chunk("the captain is watching.")
	assert(stage.transcript.text == "Keep your voice low—the captain is watching.")
	stage.show_interjections([{"name": "Aelric", "line": "She's telling the truth."}])
	stage.show_approval_shift("Aelric", 2)
	assert(stage.interjections_box.get_child_count() == 1)
	assert("approves (+2)" in stage.approval_toast.text)
	tray.queue_free()
	stage.queue_free()
	return true

func _test_paper_doll_preset_editor_and_audio() -> bool:
	var s := Campaign.new_campaign("UI Check")
	var site := Campaign.add_site(s, {"name": "Camp"})
	var hero := Entities.create_actor(s, {"name": "Rowan", "class_id": "fighter", "control": "player", "site_id": site, "at": 1})
	Entities.add_to_party(s, hero)
	var snap := Campaign.snapshot(s, hero)

	var doll := PaperDoll.new()
	root.add_child(doll)
	doll.render_actor(snap, hero, {"action": 1, "bonus_action": 1, "reaction": 1, "movement_ft": 30})
	assert("AC 18" in doll.stats_label.text)
	assert("Action: 1 · Bonus: 1 · Reaction: 1 · Move: 30 ft" == doll.economy_label.text)
	assert("Longsword" in doll.slot_labels["main_hand"].text)

	var editor := PresetEditor.new()
	root.add_child(editor)
	assert(editor.role_editors.size() == 5)
	assert(not editor.secrets_box.visible) # DM Secrets hidden by default!
	editor.peek_toggle.button_pressed = true
	assert(editor.secrets_box.visible)

	var audio := NeuralAudio.new()
	root.add_child(audio)
	assert(audio.set_ambience_bed("tavern_hearth"))
	assert(audio.play_sfx("dice_roll"))
	var os_res := audio.speak("Roll for initiative.", "profile1")
	assert(os_res.dispatched and os_res.backend == "os_tts")
	audio.configure_neural_tts("http://127.0.0.1:8880/v1/audio/speech")
	var neural_res := audio.speak("The lantern flickers.", "profile2")
	assert(neural_res.dispatched and neural_res.backend == "neural_local")

	doll.queue_free()
	editor.queue_free()
	audio.queue_free()
	return true

func _test_launch_menu_layout_under_plain_node() -> bool:
	var host_node := Node.new()
	root.add_child(host_node)
	var menu := LaunchMenuV5.new()
	host_node.add_child(menu)
	await process_frame
	assert(menu.size.x >= 600.0 and menu.size.y >= 400.0)
	assert(menu.pages.home.visible)
	assert(menu.pages.home.size.x > 400.0 and menu.pages.home.size.y > 300.0)
	for p in ["new", "resume", "models", "join", "home"]:
		menu.open_page(p)
		assert(menu.pages[p].visible)
	host_node.queue_free()
	return true
