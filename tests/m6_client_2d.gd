extends SceneTree

const Campaign = preload("res://tests/rules_fixture.gd")
const Entities = preload("res://engine/entities.gd")
const DiceTray = preload("res://client/dice_tray.gd")
const DialogueStage = preload("res://client/dialogue_stage.gd")
const PaperDoll = preload("res://client/paper_doll.gd")
const TradePanel = preload("res://client/trade_panel.gd")

func _initialize():
	assert(_test_zero_legacy_client_coupling())
	assert(_test_dice_tray_and_dialogue_stage_flow())
	assert(_test_paper_doll_and_trade_panel())
	print("PASS m6_client_2d")
	quit()

func _test_zero_legacy_client_coupling() -> bool:
	var files := [
		"res://client/dice_tray.gd",
		"res://client/dialogue_stage.gd",
		"res://client/paper_doll.gd",
		"res://client/trade_panel.gd"
	]
	for path in files:
		var src := FileAccess.get_file_as_string(path).to_lower()
		assert(not src.is_empty())
		for forbidden in ["pearl", "tide gate", "lantern reach", "shore", "survey", "quests.webs"]:
			assert(forbidden not in src)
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

func _test_paper_doll_and_trade_panel() -> bool:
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

	var trade := TradePanel.new()
	root.add_child(trade)
	trade.render_trade({
		"npc_id": "keeper", "npc_name": "Oswin", "npc_role": "Tinker", "gold_gp": 12,
		"wares": [{"id": "w1", "name": "Torch", "weight": 1.0, "price": 1}],
		"pack": [{"id": "p1", "name": "Dagger", "weight": 1.0, "price": 1}]
	})
	assert(trade.visible and trade.wares_box.get_child_count() == 1 and trade.pack_box.get_child_count() == 1)

	doll.queue_free()
	trade.queue_free()
	return true
