extends SceneTree

const Campaign = preload("res://tests/rules_fixture.gd")
const Entities = preload("res://engine/entities.gd")
const Schedules = preload("res://game/schedules.gd")
const Crime = preload("res://game/crime.gd")
const Dialogue = preload("res://game/dialogue.gd")
const CompanionAI = preload("res://game/companion_ai.gd")

class MockDialogueProvider extends RefCounted:
	var next_plan := {}
	var next_line := "Keep your voice down—the watch has ears."

	func structured(prompt: String) -> Dictionary:
		if "opening greeting" in prompt:
			return {
				"greeting": "Maren sets down a pewter mug and studies your boots.",
				"angles": [
					{"id": "p1", "tag": "[Persuasion]", "skill": "persuasion", "dc_tier": "trivial", "text": "Promise to keep her name out of the watch ledger."},
					{"id": "i1", "tag": "[Intimidation]", "skill": "intimidation", "dc_tier": "very_hard", "text": "Threaten to hand her over to the captain."}
				]
			}
		return next_plan.duplicate(true)

	func generate(_chat: bool, prompt: String) -> String:
		if "Companion 1-line interjection" in prompt:
			return "Don't trust her smile, Rowan—she's hiding the ledger."
		if "Companion Conversation" in prompt:
			return "I haven't forgotten how you spared the dockhand back at the market."
		return next_line

func _initialize():
	await _run_all()
	print("PASS m3_living_scenes")
	quit()

func _run_all() -> void:
	assert(await _test_inline_dialogue_checks_and_escalation())
	assert(_test_crime_loop_all_branches())
	assert(_test_schedules_and_shop_locking())
	assert(await _test_companion_interjection_and_camp_scene())

func _test_inline_dialogue_checks_and_escalation() -> bool:
	var s := Campaign.new_campaign("Whispers in Highgate")
	var tavern := Campaign.add_site(s, {"name": "The Copper Flagon", "indoors": true})
	var hero := Entities.create_actor(s, {
		"name": "Rowan", "class_id": "bard", "species_id": "half_elf", "background_id": "noble",
		"abilities": {"str": 10, "dex": 12, "con": 12, "int": 12, "wis": 10, "cha": 18},
		"control": "player", "site_id": tavern, "at": 10
	})
	Entities.add_to_party(s, hero)
	var maren := Entities.create_actor(s, {"name": "Maren", "class_id": "rogue", "control": "npc", "faction_id": "syndicate", "disposition": "wary", "site_id": tavern, "at": 11})
	var guard := Entities.create_actor(s, {"name": "Syndicate Enforcer", "class_id": "fighter", "control": "npc", "faction_id": "syndicate", "disposition": "neutral", "site_id": tavern, "at": 12})
	var cellar_key := Entities.spawn_item(s, "iron_key", {"name": "Vault Key", "key_code": "vault_9"})
	Entities.give_item(s, maren, cellar_key)
	s.secrets.npcs[maren] = {"name": "Maren", "secret": "The ledger is hidden beneath the third cellar cask.", "reveal_dc": 12}

	var mock := MockDialogueProvider.new()
	var opened := await Dialogue.start_dialogue(s, hero, maren, mock)
	assert(opened.ok and opened.angles.size() == 2 and opened.angles[0].tag == "[Persuasion]")

	# Persuasion succeeds -> reveals secret from s.secrets and transfers real key item
	var rng := RandomNumberGenerator.new()
	rng.seed = 3 # guarantees easy/trivial persuasion pass with +6 CHA+prof
	mock.next_plan = {
		"intent": "persuade_for_key",
		"checks": [{"actor": hero, "kind": "skill", "skill": "persuasion", "dc_tier": "trivial"}],
		"on_success": [{"op": "transfer_item", "item_id": cellar_key, "from": maren, "to": hero}],
		"on_failure": [{"op": "shift_rapport", "actor": maren, "delta": -1}]
	}
	var res_ok := await Dialogue.speak(s, hero, maren, "Give me the vault key and I'll keep you clear of the watch.", mock, rng)
	assert(res_ok.ok and res_ok.execution.all_passed)
	assert(cellar_key in s.actors[hero].inventory)
	assert("third cellar cask" in res_ok.revealed_secret)
	assert(s.actors[maren].memory.secrets_revealed)

	# Failed Intimidation angle drops disposition and starts grid combat with Maren + allied Enforcer
	var low_cha := Entities.create_actor(s, {
		"name": "Brutus", "class_id": "fighter", "abilities": {"str": 16, "dex": 10, "con": 14, "int": 8, "wis": 8, "cha": 6},
		"control": "companion", "site_id": tavern, "at": 13
	})
	var rng_fail := RandomNumberGenerator.new()
	rng_fail.seed = 1 # low roll vs very_hard (DC 20) with -2 CHA
	var intimidate_angle: Dictionary = opened.angles[1]
	var res_fail := await Dialogue.speak(s, low_cha, maren, intimidate_angle.text, mock, rng_fail, intimidate_angle)
	assert(res_fail.ok and not res_fail.execution.all_passed)
	assert(res_fail.combat_started and maren in s.combat_active.hostiles and guard in s.combat_active.hostiles)
	assert(Campaign.valid(s))
	return true

func _test_crime_loop_all_branches() -> bool:
	var s := Campaign.new_campaign("Shadow Alley")
	var market := Campaign.add_site(s, {"name": "Market Square"})
	var thief := Entities.create_actor(s, {
		"name": "Vex", "class_id": "rogue", "abilities": {"str": 10, "dex": 16, "con": 12, "int": 12, "wis": 10, "cha": 18},
		"control": "player", "site_id": market, "at": 10, "gold_gp": 100
	})
	Entities.add_to_party(s, thief)
	var guard1 := Entities.create_actor(s, {"name": "Watchman Kael", "class_id": "fighter", "control": "npc", "faction_id": "watch", "disposition": "neutral", "site_id": market, "at": 12, "gold_gp": 10})
	var guard2 := Entities.create_actor(s, {"name": "Watchman Sera", "class_id": "fighter", "control": "npc", "faction_id": "watch", "disposition": "neutral", "site_id": market, "at": 13, "gold_gp": 10})
	var goblet := Entities.spawn_item(s, "silver_goblet")
	Entities.give_item(s, thief, goblet)

	# 1. Unseen crime (blocked LOS) succeeds silently
	var silent := Crime.report_crime(s, thief, "theft", 10, {"radius": 6}, func(_a, _b): return false)
	assert(not silent.caught and silent.silent)

	# 2. Witnessed crime -> Talk branch (Persuasion passes)
	var caught1 := Crime.report_crime(s, thief, "trespass", 10, {"radius": 6, "fine_gp": 20})
	assert(caught1.caught and s.has("confrontation"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var talk_res := Crime.resolve_confrontation(s, "talk", rng, "persuasion")
	assert(talk_res.ok and talk_res.branch == "talk" and not s.has("confrontation"))

	# 3. Witnessed crime -> Pay Fine branch (transfers GP & returns stolen item)
	Crime.report_crime(s, thief, "theft", 10, {"radius": 6, "fine_gp": 25, "stolen_item_id": goblet, "victim_id": guard1})
	var fine_res := Crime.resolve_confrontation(s, "pay_fine", rng)
	assert(fine_res.ok and fine_res.branch == "pay_fine")
	assert(s.actors[thief].gold_gp == 75 and goblet in s.actors[guard1].inventory)

	# 4. Witnessed crime -> Bribe branch
	Crime.report_crime(s, thief, "vandalism", 10, {"radius": 6, "fine_gp": 20})
	var bribe_res := Crime.resolve_confrontation(s, "bribe", rng)
	assert(bribe_res.ok and bribe_res.branch == "bribe" and s.actors[thief].gold_gp == 51)

	# 5. Witnessed crime -> Surrender (Jail + Confiscated Weapon + Locked Cell Door)
	Crime.report_crime(s, thief, "theft", 10, {"radius": 6, "fine_gp": 20})
	var jail_res := Crime.resolve_confrontation(s, "surrender", rng)
	assert(jail_res.ok and jail_res.branch == "surrender" and s.actors[thief].captive)
	var jail_site: String = jail_res.jail_site
	assert(int(s.sites[jail_site].portals[jail_res.cell_door].locked_dc) == 14)
	assert(s.sites[jail_site].props[jail_res.evidence_chest].contents.size() >= 1)

	# 6. Witnessed crime -> Fight branch starts combat with both allied watchmen
	s.actors[thief].site_id = market
	s.actors[thief].at = 10
	s.actors[thief].captive = false
	Crime.report_crime(s, thief, "assault", 10, {"radius": 6})
	var fight_res := Crime.resolve_confrontation(s, "fight", rng)
	assert(fight_res.ok and fight_res.branch == "fight")
	assert(guard1 in s.combat_active.hostiles and guard2 in s.combat_active.hostiles)
	assert(Campaign.valid(s))
	return true

func _test_schedules_and_shop_locking() -> bool:
	var s := Campaign.new_campaign("Clockwork Market")
	var square := Campaign.add_site(s, {"name": "Market Square"})
	var quarters := Campaign.add_site(s, {"name": "Merchant Quarters", "indoors": true})
	var shop_door := Entities.add_portal(s, square, {"label": "Apothecary Door", "at": 4, "to_site": quarters, "to_tile": 1, "kind": "door", "locked_dc": 0})
	var merchant := Entities.create_actor(s, {
		"name": "Hilda", "class_id": "bard", "control": "npc", "site_id": square, "at": 5,
		"schedule": [
			{"phase": "day", "site_id": square, "at": 5, "activity": "tending stall", "lock_portal": {"site_id": square, "portal_id": shop_door, "locked": false}},
			{"phase": "night", "site_id": quarters, "at": 2, "activity": "sleeping", "lock_portal": {"site_id": square, "portal_id": shop_door, "locked": true, "dc": 14}}
		]
	})
	s.clock.hour = 10
	Schedules.sync_schedules(s)
	assert(s.actors[merchant].site_id == square and int(s.sites[square].portals[shop_door].locked_dc) == 0)
	s.clock.hour = 22
	var moved := Schedules.sync_schedules(s)
	assert(moved.size() == 1 and s.actors[merchant].site_id == quarters and int(s.sites[square].portals[shop_door].locked_dc) == 14)
	assert(Campaign.valid(s))
	return true

func _test_companion_interjection_and_camp_scene() -> bool:
	var s := Campaign.new_campaign("Bonds of Iron")
	var dock := Campaign.add_site(s, {"name": "South Dock"})
	var hero := Entities.create_actor(s, {"name": "Rowan", "class_id": "fighter", "control": "player", "site_id": dock, "at": 1})
	var paladin := Entities.create_actor(s, {"name": "Aelric", "class_id": "paladin", "species_id": "human", "bio": "Sworn to defend the weak.", "control": "companion", "site_id": dock, "at": 2})
	Entities.add_to_party(s, hero)
	Entities.add_to_party(s, paladin)
	var npc := Entities.create_actor(s, {"name": "Dockhand", "class_id": "rogue", "control": "npc", "site_id": dock, "at": 3})

	var mock := MockDialogueProvider.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	# Dialogue with moral_tag triggers 1-line companion interjection
	var talk := await Dialogue.speak(s, hero, npc, "Take this coin and run before the watch arrives.", mock, rng, {}, "mercy")
	assert(talk.ok and talk.interjections.size() == 1 and talk.interjections[0].name == "Aelric")

	# Two merciful/aid acts reach QUEST_UNLOCK_THRESHOLD (4) -> unlocks Aelric's personal quest & camp scene
	var sh1 := CompanionAI.record_moral_event(s, hero, "mercy", "Rowan spared the dockhand at South Dock.")
	assert(sh1.size() == 1 and sh1[0].delta == 2 and sh1[0].approval == 2)
	var sh2 := CompanionAI.record_moral_event(s, hero, "aid", "Rowan shielded the dockhand from the watch.")
	assert(sh2.size() == 1 and sh2[0].approval == 4 and not sh2[0].unlocked_quest.is_empty())
	assert(sh2[0].unlocked_quest in s.quests)

	# AI-voiced camp conversation references the exact memory & clears camp_scene_ready
	var camp := await CompanionAI.converse(s, hero, paladin, "How are you holding up after today?", mock, true)
	assert(camp.ok and camp.approval == 4 and "dockhand" in camp.reply.to_lower())
	assert(not s.companion_bonds[paladin][hero].camp_scene_ready)
	assert(Campaign.valid(s))
	return true
