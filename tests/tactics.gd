extends SceneTree

const Rules = preload("res://rules/fifth.gd")
const Character = preload("res://rules/fifth_character.gd")
const Party = preload("res://game/party.gd")
const World = preload("res://game/world.gd")
const Sites = preload("res://game/sites.gd")

func _state(roles := ["Guardian", "Mage", "Healer", "Ranger"]) -> Dictionary:
	var party := {}
	for i in roles.size():
		var id := "p" + str(i + 1)
		party[id] = Party.create("Hero" + str(i + 1), roles[i], i > 0)
	return {
		"party": party,
		"scene": {"gate": 6, "keeper": 18, "relic": 37, "rocks": [3, 12, 28, 49]},
		"combat": {},
		"cleared": false,
		"world": {"id": "court"},
		"difficulty": "standard"
	}

func _initialize():
	assert(_advantage_and_death_saves())
	assert(_flanking_cover_and_oa())
	assert(_shove_mark_and_spells())
	assert(_stabilize_and_dying_flow())
	assert(_enemy_archetypes_and_atmosphere())
	print("PASS tactical combat, advantage, flanking, cover, opportunity attacks, shove, mark, spells, death saves, archetypes and atmosphere")
	quit()

func _advantage_and_death_saves() -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var straight := Rules.d20(rng, true, true)
	assert(straight.note == "")
	var adv := Rules.d20(rng, true, false)
	assert("advantage" in adv.note)
	var dis := Rules.d20(rng, false, true)
	assert("disadvantage" in dis.note)
	var saw_revive := false
	var saw_fail := false
	var saw_success := false
	for i in 200:
		var ds := Rules.death_save(rng)
		if ds.revive:
			saw_revive = true
		elif ds.fail > 0:
			saw_fail = true
		elif ds.success > 0:
			saw_success = true
	assert(saw_revive and saw_fail and saw_success)
	return true

func _flanking_cover_and_oa() -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	var s := _state(["Guardian", "Ranger"])
	assert(Party.resolve(s, "p1", "challenge", rng))
	s.combat.initiative = {"p1": 20, "p2": 18, "@foe": 2}
	s.combat.order = ["p1", "p2", "@foe"]
	s.combat.index = 0
	s.combat.at = 27
	s.party.p1.at = 26
	s.party.p2.at = 35
	# Rock at 28 is adjacent to foe at 27 -> half cover vs ranged!
	assert(Party.has_cover(s, 27))
	assert(not Party.has_cover(s, 63))
	# Both p1 (26) and p2 (35) are adjacent to foe (27) -> flanking!
	assert(Party.flanking(s, "p1"))
	var hit_log := Party.resolve(s, "p1", "attack", rng)
	assert("Flanking" in hit_log and "(advantage)" in hit_log)
	assert(Party.valid(s))
	# Now p2 is adjacent to foe (27). Moving away to 43 provokes an OA!
	assert(Party.provokes_oa(s, "p2", 43).size() == 1)
	var move_res := Party.move(s, "p2", 43, rng)
	assert("Opportunity attack!" in move_res.outcome)
	assert(Party.valid(s))
	# Reset p2 next to foe and test Disengage: no OA and slips back safely.
	s = _state(["Guardian", "Ranger"])
	assert(Party.resolve(s, "p1", "challenge", rng))
	s.combat.initiative = {"p1": 20, "p2": 18, "@foe": 2}
	s.combat.order = ["p1", "p2", "@foe"]
	s.combat.index = 0
	s.combat.at = 27
	s.party.p1.at = 26
	assert("disengage" in Party.actions(s, "p1"))
	var dis_log := Party.resolve(s, "p1", "disengage", rng)
	assert("disengages" in dis_log and "Opportunity attack!" not in dis_log)
	assert("Disengaged" in s.party.p1.conditions)
	assert(Party.valid(s))
	return true

func _shove_mark_and_spells() -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	var s := _state(["Guardian", "Mage", "Healer", "Ranger"])
	# Give Mage frostbite and Healer bless
	s.party.p2.build = {"base": Party.STATS.Mage.array, "dice": [], "gear": "Iron brooch", "kit": "Mystic kit", "spells": ["shimmer", "frostbite"]}
	s.party.p3.build = {"base": Party.STATS.Healer.array, "dice": [], "gear": "Heart pendant", "kit": "Medic kit", "spells": ["renew", "bless"]}
	assert(Party.outfit(s.party.p2, s.party.p2.build))
	assert(Party.outfit(s.party.p3, s.party.p3.build))
	assert(Party.resolve(s, "p1", "challenge", rng))
	s.combat.initiative = {"p1": 20, "p2": 18, "p3": 16, "p4": 14, "@foe": 2}
	s.combat.order = ["p1", "p2", "p3", "p4", "@foe"]
	s.combat.index = 0
	s.combat.hp = 60
	s.combat.max_hp = Party._foe_hp(s, "@foe")
	s.combat.hp = s.combat.max_hp
	s.combat.at = 27
	s.party.p1.at = 26
	s.party.p2.at = 34
	s.party.p3.at = 35
	s.party.p4.at = 42
	assert("shove" in Party.actions(s, "p1"))
	var shove_log := Party.resolve(s, "p1", "shove", rng)
	assert("shove" in shove_log.to_lower())
	assert("frostbite" in Party.actions(s, "p2"))
	var frost_log := Party.resolve(s, "p2", "frostbite", rng)
	assert("Frostbite" in frost_log)
	assert("bless" in Party.actions(s, "p3"))
	var bless_log := Party.resolve(s, "p3", "bless", rng)
	assert("blessing" in bless_log and "Blessed" in s.party.p1.conditions)
	assert("mark" in Party.actions(s, "p4"))
	var mark_log := Party.resolve(s, "p4", "mark", rng)
	assert("marks" in mark_log and "Marked" in Party.foe_effects(s))
	# JSON round-trip validation
	var loaded: Dictionary = JSON.parse_string(JSON.stringify(s))
	Party.upgrade(loaded)
	assert(Party.valid(loaded))
	return true

func _stabilize_and_dying_flow() -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = 909
	var s := _state(["Guardian", "Healer"])
	assert(Party.resolve(s, "p1", "challenge", rng))
	s.combat.initiative = {"p1": 20, "p2": 18, "@foe": 2}
	s.combat.order = ["p1", "p2", "@foe"]
	s.combat.index = 1
	s.combat.at = 10
	s.party.p1.at = 56
	s.party.p2.at = 57
	s.party.p1.hp = 0
	assert("stabilize" in Party.actions(s, "p2"))
	var stab_log := Party.resolve(s, "p2", "stabilize", rng)
	assert("restores 1 HP" in stab_log and s.party.p1.hp == 1)
	assert(Party.valid(s))
	# Now test death save firing when p1 is downed and turn cycles past p1
	s.party.p1.hp = 0
	s.combat.index = 1
	var guard_log := Party.resolve(s, "p2", "guard", rng)
	assert("Death save" in guard_log)
	assert(Party.valid(s))
	return true

func _enemy_archetypes_and_atmosphere() -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337
	# Archive Ink Revenant has range 3 and can attack from distance 3 without closing to melee!
	var s := _state(["Guardian"])
	s.world = {"id": "archive"}
	assert(Party.resolve(s, "p1", "challenge", rng))
	assert(Party.foe_trait(s, "@foe") == "Arcane")
	assert(Party._foe(s, "@foe").range == 3)
	# Atmosphere cycles cleanly through 4 phases
	var seen := {}
	for t in [0, 8, 16, 24]:
		var phase := World.atmosphere(t)
		seen[phase.id] = phase.label
	assert(seen.size() == 4)
	return true
