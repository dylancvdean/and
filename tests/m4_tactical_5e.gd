extends SceneTree

const Campaign = preload("res://tests/rules_fixture.gd")
const Entities = preload("res://engine/entities.gd")
const Combat = preload("res://game/combat.gd")
const Crime = preload("res://game/crime.gd")

static func _spawn_foe(s: Dictionary, kind: String, site_id: String, at: int) -> String:
	return Entities.create_actor(s, {"name": kind.capitalize(), "class_id": "fighter", "control": "npc", "disposition": "hostile", "site_id": site_id, "at": at})

func _initialize():
	assert(_test_action_economy_reactions_and_autopilot())
	assert(_test_freeform_combat_stunt())
	assert(_test_stealth_lighting_and_surprise())
	assert(_test_surfaces_and_concentration())
	assert(_test_out_of_combat_spells())
	assert(_test_rest_economy_and_camp_supplies())
	print("PASS m4_tactical_5e")
	quit()

func _test_action_economy_reactions_and_autopilot() -> bool:
	var s := Campaign.new_campaign("Tactical Arena")
	var yard := Campaign.add_site(s, {"name": "Courtyard"})
	var cleric := Entities.create_actor(s, {"name": "Bram", "class_id": "cleric", "species_id": "human", "control": "player", "site_id": yard, "at": 2})
	var wizard := Entities.create_actor(s, {"name": "Lyra", "class_id": "wizard", "species_id": "elf", "control": "companion", "site_id": yard, "at": 4})
	s.actors[wizard].sheet.spellcasting.prepared = ["shield", "fire_bolt"]
	Entities.add_to_party(s, cleric)
	Entities.add_to_party(s, wizard)
	var orc := _spawn_foe(s, "orc", yard, 5)
	s.actors[wizard].sheet.hp = 4 # wounded for Healing Word test

	var rng := RandomNumberGenerator.new()
	rng.seed = 10
	var enc := Combat.start_encounter(s, yard, [orc], rng)
	assert(enc.ok)
	# Force cleric's turn first for deterministic action-economy check
	s.combat_active.order = [cleric, wizard, orc]
	s.combat_active.index = 0
	s.combat_active.turns[cleric] = Combat._fresh_turn_state(s.actors[cleric])

	# Split movement: move 10ft (2 hexes) -> Attack -> Bonus Action (Healing Word) -> move 10ft more!
	var m1 := Combat.move_in_combat(s, cleric, 4, rng)
	assert(m1.ok and m1.remaining_ft == 20)
	var atk := Combat.take_action(s, cleric, "attack", {"target_id": orc}, rng)
	assert(atk.ok and atk.remaining_ft == 20)
	var hw := Combat.take_action(s, cleric, "cast_spell", {"spell_id": "healing_word", "target_id": wizard}, rng)
	assert(hw.ok and hw.healed > 0 and s.actors[wizard].sheet.hp > 4)
	# Moving away from adjacent orc (hex 5) triggers Opportunity Attack!
	var m2 := Combat.move_in_combat(s, cleric, 2, rng)
	assert(m2.ok and m2.remaining_ft == 10 and m2.opportunity_attacks.size() == 1)

	# End turn -> wizard on AI Autopilot acts automatically
	assert(Combat.set_autopilot(s, wizard, true))
	assert(Combat.end_turn(s) == wizard)
	var auto := Combat.run_autopilot_turn(s, wizard, rng)
	assert(auto.ok and auto.op == "attack")
	assert(Campaign.valid(s))
	return true

func _test_freeform_combat_stunt() -> bool:
	var s := Campaign.new_campaign("Brazier Stunt")
	var hall := Campaign.add_site(s, {"name": "Taproom", "indoors": true})
	var hero := Entities.create_actor(s, {"name": "Rowan", "class_id": "fighter", "control": "player", "site_id": hall, "at": 10})
	Entities.add_to_party(s, hero)
	var bandit := _spawn_foe(s, "bandit", hall, 12)
	var brazier := Entities.add_prop(s, hall, {"kind": "brazier", "label": "Iron Brazier", "at": 11, "tags": ["light_source", "destructible"], "lit": true})
	Combat.apply_surface(s, hall, 12, "oil", 4)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	Combat.start_encounter(s, hall, [bandit], rng)
	s.combat_active.order = [hero, bandit]
	s.combat_active.index = 0
	var hp_before: int = s.actors[bandit].sheet.hp

	# Stunt: kick burning brazier onto oil slick at hex 12
	var stunt_plan := {
		"intent": "kick_brazier_onto_oil",
		"checks": [{"actor": hero, "kind": "skill", "skill": "athletics", "dc_tier": "trivial"}],
		"on_success": [{"op": "set_prop_state", "prop_id": brazier, "state": "break"}]
	}
	var res := Combat.take_action(s, hero, "stunt", {"cost": "action", "plan": stunt_plan, "combo_hex": 12, "combo_element": "fire"}, rng)
	assert(res.ok and res.combo.combo == "explosion" and res.combo.damage > 0)
	assert(s.sites[hall].surfaces["12"].kind == "fire")
	assert(s.actors[bandit].sheet.hp < hp_before)
	assert(Campaign.valid(s))
	return true

func _test_stealth_lighting_and_surprise() -> bool:
	var s := Campaign.new_campaign("Night Ambush")
	s.clock.hour = 23 # Night -> outdoors is darkness
	var woods := Campaign.add_site(s, {"name": "Dark Woods", "indoors": false})
	var rogue := Entities.create_actor(s, {
		"name": "Vex", "class_id": "rogue", "species_id": "elf",
		"abilities": {"str": 10, "dex": 18, "con": 12, "int": 12, "wis": 10, "cha": 10},
		"control": "player", "site_id": woods, "at": 3
	})
	Entities.add_to_party(s, rogue)
	var goblin := _spawn_foe(s, "goblin", woods, 6)
	assert(Combat.hex_lighting(s, woods, 3) == "darkness")
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var hide := Combat.attempt_hide(s, rogue, rng)
	assert(hide.ok and hide.hidden and "Hidden" in s.actors[rogue].sheet.conditions)
	var enc := Combat.start_encounter(s, woods, [goblin], rng, rogue)
	assert(enc.ok and enc.surprised and "Surprised" in s.actors[goblin].sheet.conditions)
	# Surprised goblin cannot act on Round 1
	s.combat_active.order = [goblin, rogue]
	s.combat_active.index = 0
	var blocked := Combat.take_action(s, goblin, "attack", {"target_id": rogue}, rng)
	assert(not blocked.ok and blocked.error == "surprised")
	assert(Campaign.valid(s))
	return true

func _test_surfaces_and_concentration() -> bool:
	var s := Campaign.new_campaign("Elements & Focus")
	var ruin := Campaign.add_site(s, {"name": "Flooded Vault", "indoors": true})
	var mage := Entities.create_actor(s, {"name": "Lyra", "class_id": "wizard", "level": 3, "control": "player", "site_id": ruin, "at": 2})
	Entities.add_to_party(s, mage)
	var guard := _spawn_foe(s, "knight", ruin, 5)
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	Combat.start_encounter(s, ruin, [guard], rng)
	s.combat_active.order = [mage, guard]
	s.combat_active.index = 0

	# Water + Ray of Frost -> Ice combo
	Combat.apply_surface(s, ruin, 5, "water", 4)
	var frost := Combat.take_action(s, mage, "cast_spell", {"spell_id": "ray_of_frost", "target_id": guard}, rng)
	assert(frost.ok and frost.combo.combo == "freeze" and s.sites[ruin].surfaces["5"].kind == "ice")

	# Grease (oil) + Fire Bolt -> Explosion combo
	s.combat_active.turns[mage] = Combat._fresh_turn_state(s.actors[mage])
	var grease := Combat.take_action(s, mage, "cast_spell", {"spell_id": "grease", "target_hex": 5}, rng)
	assert(grease.ok and s.sites[ruin].surfaces["5"].kind == "oil")
	s.combat_active.turns[mage] = Combat._fresh_turn_state(s.actors[mage])
	var fire := Combat.take_action(s, mage, "cast_spell", {"spell_id": "fire_bolt", "target_id": guard}, rng)
	assert(fire.ok and fire.combo.combo == "explosion")

	# Concentration on Hold Person drops when mage takes massive damage (CON save fails)
	s.combat_active.turns[mage] = Combat._fresh_turn_state(s.actors[mage])
	Combat.take_action(s, mage, "cast_spell", {"spell_id": "hold_person", "target_id": guard}, rng)
	assert(s.actors[mage].sheet.spellcasting.concentration == "hold_person")
	var hit := Combat._deal_damage(s, mage, 100, rng) # drops to 0 HP -> guaranteed concentration break
	assert(hit.dropped_concentration and s.actors[mage].sheet.spellcasting.concentration == "")
	assert("Paralyzed" not in s.actors[guard].sheet.conditions)
	assert(Campaign.valid(s))
	return true

func _test_out_of_combat_spells() -> bool:
	var s := Campaign.new_campaign("Utility Magic")
	var keep := Campaign.add_site(s, {"name": "Tower Keep", "indoors": true})
	var mage := Entities.create_actor(s, {"name": "Lyra", "class_id": "wizard", "level": 3, "control": "player", "site_id": keep, "at": 2})
	Entities.add_to_party(s, mage)
	var guard := Entities.create_actor(s, {"name": "Sentry", "class_id": "fighter", "control": "npc", "site_id": keep, "at": 4})
	var door := Entities.add_portal(s, keep, {"label": "Vault Door", "at": 3, "kind": "door", "locked_dc": 18})

	# Knock unlocks locked portal
	var kn := Combat.cast_utility_spell(s, mage, "knock", {"portal_id": door})
	assert(kn.ok and int(s.sites[keep].portals[door].locked_dc) == 0)
	# Invisibility hides actor from witnesses
	var inv := Combat.cast_utility_spell(s, mage, "invisibility", {"target_id": mage})
	assert(inv.ok and "Invisible" in s.actors[mage].sheet.conditions)
	assert(Crime.detect_witnesses(s, mage, 3, 6).is_empty())
	# Guidance applies Guided condition
	var gd := Combat.cast_utility_spell(s, mage, "guidance", {"target_id": mage})
	assert(gd.ok and "Guided" in s.actors[mage].sheet.conditions)
	assert(Campaign.valid(s))
	return true

func _test_rest_economy_and_camp_supplies() -> bool:
	var s := Campaign.new_campaign("Campfire")
	var camp := Campaign.add_site(s, {"name": "Waystation"})
	var hero := Entities.create_actor(s, {"name": "Rowan", "class_id": "wizard", "level": 3, "control": "player", "site_id": camp, "at": 1})
	Entities.add_to_party(s, hero)
	s.actors[hero].sheet.hp = 5
	s.actors[hero].sheet.spellcasting.slots["1"].cur = 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 2

	# Short rest heals via Hit Die and advances clock 1 hour (09:00 -> 10:00)
	var sr := Combat.short_rest(s, hero, rng)
	assert(sr.ok and sr.healed > 0 and s.clock.hour == 10)
	# Long rest fails without 40 camp supplies (starter only has 10)
	var fail_lr := Combat.long_rest(s, 40)
	assert(not fail_lr.ok and fail_lr.error == "insufficient_supplies")
	# Give 3 more camp supplies (total 40) -> Long rest succeeds, advances 8 hours (10:00 -> 18:00), restores HP & slots!
	for i in 3:
		var sup := Entities.spawn_item(s, "camp_supplies")
		Entities.give_item(s, hero, sup)
	var lr := Combat.long_rest(s, 40)
	assert(lr.ok and s.clock.hour == 18)
	assert(s.actors[hero].sheet.hp == s.actors[hero].sheet.max_hp)
	assert(s.actors[hero].sheet.spellcasting.slots["1"].cur == s.actors[hero].sheet.spellcasting.slots["1"].max)
	assert(Campaign.valid(s))
	return true
