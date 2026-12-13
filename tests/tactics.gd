extends SceneTree

const Rules = preload("res://rules/fifth.gd")
const Character = preload("res://rules/fifth_character.gd")
const Party = preload("res://game/party.gd")
const World = preload("res://game/world.gd")
const Sites = preload("res://game/sites.gd")
const Stories = preload("res://game/stories.gd")
const Architect = preload("res://engine/architect.gd")
const Models = preload("res://inference/models.gd")
const Director = preload("res://game/director.gd")
const Expedition = preload("res://game/expedition.gd")
const Content = preload("res://engine/content.gd")
const Rulings = preload("res://game/rulings.gd")
const Grid = Party.Grid
const Companions = preload("res://game/companions.gd")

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
	assert(_path_opportunity_preview())
	assert(_shove_mark_and_spells())
	assert(_stabilize_and_dying_flow())
	assert(_enemy_archetypes_and_atmosphere())
	assert(_scaled_encounters_and_spell_tiers())
	assert(_ledge_cover_and_reactions())
	assert(_push_respects_room_edges())
	assert(_split_party_tactics())
	assert(_split_party_healing_plan())
	assert(_stabilization_and_approval())
	assert(_healer_rescues_stabilized_ally())
	assert(await _combat_approval_witnesses())
	assert(await _intents_consumables_ai_and_landmarks())
	print("PASS tactical combat, advantage, flanking, cover, opportunity attacks, shove, mark, spells, death saves, archetypes, intents, tactical AI and landmarks")
	quit()

func _scaled_encounters_and_spell_tiers() -> bool:
	var s := _state(["Mage","Guardian"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 1729
	s.scene.rocks = []
	assert(not Party.prepare_spell(s.party.p1,"ice_lance"))
	assert(Party.grant_xp(s.party.p1,6500) and Party.grant_xp(s.party.p2,6500))
	assert(s.party.p1.level == 5 and s.party.p1.higher_slots == [3,2,0])
	assert(Party.prepare_spell(s.party.p1,"chain_lightning"))
	assert(Party.resolve(s,"p1","challenge",rng))
	assert(Party.foes(s).size() == 3 and Party.valid(s))
	assert(Party.foe_trait(s,Party.HEXER) == "Arcane" and Party.foe_trait(s,Party.BRUTE) == "Crushing")
	assert(Party._foe_hp(s,Party.FOE) == 27)
	s.party.p1.at = 35
	s.party.p2.at = 63
	for i in Party.foes(s).size():
		var unit := Party._unit(s,Party.foes(s)[i].id)
		unit.at = [36,37,43][i]
	s.combat.initiative = {"p1":20,"p2":19,"@foe":4,"@hexer":3,"@brute":2}
	s.combat.order = ["p1","p2","@foe","@hexer","@brute"]
	s.combat.index = 0
	assert(Party.target(s,"p1",Party.BRUTE) and Party.foes(s).size() == 3)
	var loaded: Dictionary = JSON.parse_string(JSON.stringify(s))
	Party.upgrade(loaded)
	assert(Party.valid(loaded) and Party.focus(loaded) == Party.BRUTE)
	var cast := Party.resolve(loaded,"p1","chain_lightning",rng)
	assert(cast.count(" takes ") == 3 and Character.slot_count(loaded.party.p1,3) == 1, cast + str(loaded.party.p1.higher_slots))
	assert(loaded.party.p1.slots == s.party.p1.slots and Party.valid(loaded))
	var survivor: Dictionary = Party.foes(loaded)[0]
	assert(Party.target(loaded,"p2",survivor.id))
	loaded.party.p2.at = 32
	loaded.combat.at = 33
	loaded.combat.hp = loaded.combat.max_hp
	assert("Extra Attack" in Party.resolve(loaded,"p2","attack",rng))
	assert(Party.valid(loaded))
	Character.long_rest(loaded.party.p1)
	assert(loaded.party.p1.higher_slots == [3,2,0])
	var old := _state(["Mage"])
	Party.grant_xp(old.party.p1,900)
	old.party.p1.erase("higher_slots")
	old.party.p1.slots = 0
	Party.upgrade(old)
	assert(old.party.p1.higher_slots == [2,0,0] and old.party.p1.slots == 0 and Party.valid(old))
	assert(Rules.level(34000) == 8 and Character.higher_capacity(8,"Healer") == [3,3,2])
	return true

func _ledge_cover_and_reactions() -> bool:
	var s := _state(["Guardian","Mage"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 987
	s.scene.rocks = []
	s.scene.elevation = []
	s.scene.elevation.resize(Grid.count(s.scene))
	s.scene.elevation.fill(0)
	for height in [0,3,4,6]:
		s.scene.elevation[57] = height
		assert(Grid.cover(s.scene,56,58) == {0:0,3:2,4:5,6:-1}[height])
	s.scene.elevation[56] = 15
	s.scene.elevation[57] = 15
	assert(Party.resolve(s,"p1","challenge",rng))
	s.party.p1.at = 56
	s.party.p2.at = 63
	s.combat.at = 57
	s.combat.initiative = {"p1":20,"p2":19,"@foe":2}
	s.combat.order = ["p1","p2","@foe"]
	s.combat.index = 0
	assert("push" in Party.actions(s,"p1"))
	for seed in 100:
		rng.seed = seed
		if Character.check(s.party.p1,"athletics",11,rng).success:
			rng.seed = seed
			break
	var pushed := Party.resolve(s,"p1","push",rng)
	assert("1d6" in pushed and s.combat.at == 58 and "Prone" in Party.foe_effects(s))
	assert(Party.valid(s))
	s.scene.elevation.fill(0)
	s.combat.at = 27
	s.party.p2.at = 35
	s.combat.foe_effects.clear()
	assert(Party.provokes_oa(s,"p2",43).size() == 1)
	assert("Opportunity attack!" in Party.move(s,"p2",43,rng).outcome)
	assert(s.combat.reactions == [Party.FOE])
	assert(Party.move(s,"p2",35,rng) and Party.provokes_oa(s,"p2",43).is_empty())
	assert(Party.move(s,"p2",43,rng) and Party.valid(s))
	s.party.p1.at = 26
	var reaction := PackedStringArray()
	Party._ally_opportunity(s,s.combat,29,rng,reaction)
	assert("p1" in s.combat.reactions and reaction[0] == "Opportunity attack!")
	reaction.clear()
	assert(not Party._ally_opportunity(s,s.combat,29,rng,reaction) and reaction.is_empty())
	return true

func _push_respects_room_edges() -> bool:
	var s := _state(["Guardian","Ranger"])
	var rng := RandomNumberGenerator.new()
	s.scene.rocks = []
	assert(Party.resolve(s,"p1","challenge",rng))
	s.party.p1.at = 27
	s.party.p2.at = 63
	s.combat.at = 35
	s.combat.order = ["p1","p2",Party.FOE]
	s.combat.index = 0
	s.scene.rooms = []
	s.scene.rooms.resize(64)
	s.scene.rooms.fill(0)
	assert("push" in Party.actions(s,"p1"))
	s.scene.rooms[42] = 1
	assert(42 not in Grid.distances(s.scene,35,[],1))
	assert("push" not in Party.actions(s,"p1"))
	s.party.p1.at = 34
	s.scene.rooms[36] = 1
	assert(36 in Grid.distances(s.scene,35,[],1) and "push" in Party.actions(s,"p1"))
	return true

func _split_party_tactics() -> bool:
	var s := _state(["Guardian","Mage","Guardian"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 987
	s.scene.rocks = []
	s.world.places = {"quay":{"away":{"scene":s.scene.duplicate(true)}}}
	s.party.p1.site = "court"
	s.party.p2.site = "court"
	s.party.p3.site = "quay"
	assert(Party.grant_xp(s.party.p3,34000))
	s.party.p3.at = 58
	s.party.p3.following = "p2"
	assert(Party.resolve(s,"p1","challenge",rng))
	assert(s.combat.tier == 1 and s.combat.max_hp == Party._foe(s).hp + 6 and "p3" not in s.combat.order)
	s.party.p1.at = 56
	s.party.p2.at = 63
	s.combat.at = 57
	s.combat.initiative = {"p1":20,"p2":19,"@foe":2}
	s.combat.order = ["p1","p2",Party.FOE]
	s.combat.index = 0
	assert(not Party.flanking(s,"p1") and Companions.witnesses(s,"p1").is_empty())
	assert(not Party.provokes_oa(s,"p3",60) and "push" in Party.actions(s,"p1"))
	var reactions := PackedStringArray()
	Party._ally_opportunity(s,s.combat,55,rng,reactions)
	assert("p3" not in s.combat.reactions)
	s.combat.reactions.clear()
	var remote: Dictionary = s.party.p3.duplicate(true)
	for seed in 100:
		rng.seed = seed
		if Character.check(s.party.p1,"athletics",11,rng).success:
			rng.seed = seed
			break
	assert("pushes" in Party.resolve(s,"p1","push",rng) and s.combat.at == 58)
	assert(s.party.p3 == remote and Party.valid(s))

	Party._end(s)
	s.scene.rooms = []
	s.scene.rooms.resize(64)
	s.scene.rooms.fill(0)
	s.scene.rooms[42] = 1
	s.party.p1.at = 44
	s.party.p2.at = 35
	s.party.p2.following = "p1"
	var formation := Party.follow(s,"p1",[42,43,44],rng)
	assert(formation.left.is_empty() and formation.motions.size() == 1 and formation.motions[0].id == "p2")
	assert(formation.motions[0].path.slice(0,2) != [35,42] and s.party.p3 == remote)
	return true

func _split_party_healing_plan() -> bool:
	var s := _state(["Guardian","Healer","Guardian"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 987
	s.scene.rocks = []
	s.world.places = {"quay":{"away":{"scene":s.scene.duplicate(true)}}}
	s.party.p1.site = "court"
	s.party.p2.site = "court"
	s.party.p3.site = "quay"
	assert(Party.grant_xp(s.party.p2,900))
	assert(Party.prepare_spell(s.party.p2,"restoration"))
	assert(Party.resolve(s,"p1","challenge",rng))
	s.party.p1.at = 56
	s.party.p2.at = 57
	s.combat.at = 58
	s.combat.order = ["p2","p1",Party.FOE]
	s.combat.index = 0
	s.party.p1.hp = s.party.p1.max_hp - 1
	s.party.p3.hp = 1
	assert("restoration" in Party.actions(s,"p2") and "p3" not in s.combat.order)
	var plan := Party.plan_ai_turn(s,"p2")
	assert(plan.op != "restoration", "Only the ally at the quay is bloodied, but the Healer plans %s." % plan.op)
	s.party.p1.hp = 1
	assert(Party.plan_ai_turn(s,"p2").op == "restoration")
	return true

func _stabilization_and_approval() -> bool:
	var s := _state(["Guardian","Paladin","Mage"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 87
	s.scene.rocks = []
	assert(Party.resolve(s,"p1","challenge",rng))
	s.party.p1.at = 56
	s.party.p2.at = 57
	s.party.p3.at = 58
	s.party.p3.hp = 0
	s.combat.at = 0
	s.combat.initiative = {"p1":20,"p2":19,"p3":18,"@foe":2}
	s.combat.order = ["p1","p2","p3","@foe"]
	s.combat.index = 1
	for seed in 100:
		rng.seed = seed
		if Character.check(s.party.p2,"medicine",10,rng).success:
			rng.seed = seed
			break
	var saved := Party.resolve(s,"p2","stabilize",rng)
	assert("remains unconscious" in saved and "Death save" not in saved)
	assert(s.party.p3.hp == 0 and "Stabilized" in s.party.p3.conditions and Party.valid(s))
	s.party.p3.conditions.erase("Stabilized")
	s.combat.death_saves.p3 = {"s":0,"f":3}
	Party.upgrade(s)
	assert("Fallen" in s.party.p3.conditions and Party._heal(s.party.p3,10) == 0 and Party.valid(s))
	Party._end(s)
	Companions.record_action(s,"p1","aid")
	assert(Companions.public_view(s,"p1").p2.score == 2)
	assert("trust" not in Companions.public_view(s,"p1").p2.choices)
	Companions.record_action(s,"p1","promise_kept")
	assert("trust" in Companions.public_view(s,"p1").p2.choices)
	assert("earned my trust" in Companions.converse(s,"p1","p2","trust"))
	assert("p2" not in Companions.public_view(s,"p2"))
	assert("check_in" in Companions.public_view(s,"p2").p3.choices)
	assert(Companions.converse(s,"p2","p2","check_in").is_empty())
	var loaded: Dictionary = JSON.parse_string(JSON.stringify(s))
	assert(Companions.valid(loaded) and Companions.public_view(loaded,"p1").p2.score == 4)
	loaded.party.p2.at = 0
	assert(Companions.converse(loaded,"p1","p2","trust").is_empty())
	return true

func _combat_approval_witnesses() -> bool:
	var game := Expedition.new(null)
	for op in ["flee","attack"]:
		var s := _state(["Guardian","Mage","Ranger"])
		s.story = {}
		s.scene.rocks = []
		assert(Party.resolve(s,"p1","challenge",game.rng))
		s.at = 56
		s.party.p1.at = 56
		s.party.p2.at = 57
		s.party.p2.hp = 0
		s.party.p3.at = 48
		s.combat.at = 49
		s.combat.hp = 1
		s.combat.order = ["p1","p2","p3",Party.FOE]
		s.combat.index = 0
		for seed in 100:
			game.rng.seed = seed
			var rehearsal := s.duplicate(true)
			Party.resolve(rehearsal,"p1",op,game.rng)
			if rehearsal.combat.is_empty():
				game.rng.seed = seed
				break
		assert(await game.command(s,"p1","/op " + op))
		assert(s.combat.is_empty() and s.party.p2.hp > 0)
		var approval := Companions.public_view(s,"p1")
		assert(approval.p2.event.is_empty())
		assert(approval.p3.event == ("retreat" if op == "flee" else "victory"))
	return true

func _healer_rescues_stabilized_ally() -> bool:
	var s := _state(["Healer","Mage","Guardian"])
	var rng := RandomNumberGenerator.new()
	s.scene.rocks = []
	assert(Party.resolve(s,"p1","challenge",rng))
	s.party.p1.at = 56
	s.party.p2.at = 57
	s.party.p3.at = 58
	s.party.p2.hp = 0
	s.party.p2.conditions.append("Stabilized")
	s.combat.at = 0
	s.combat.order = ["p3","p1","p2",Party.FOE]
	s.combat.index = 0
	assert("stabilize" not in Party.actions(s,"p3"))
	s.combat.index = 1
	var triage := s.duplicate(true)
	triage.party.p3.at = 48
	triage.party.p3.hp = 0
	triage.combat.death_saves.p3 = {"s":0,"f":2}
	assert(Grid.melee_reach(triage.scene,56,57) and Grid.melee_reach(triage.scene,56,48))
	var rescue := Party.resolve(triage,"p1","stabilize",rng)
	assert("steadies Hero3's breathing" in rescue, rescue)
	assert(triage.party.p3.hp == 1 and "p3" not in triage.combat.death_saves)
	assert(triage.party.p2.hp == 0 and "Stabilized" in triage.party.p2.conditions)
	assert(Party.plan_ai_turn(s,"p1").op == "stabilize")
	assert("restores 1 HP" in Party.resolve(s,"p1","stabilize",rng))
	assert(s.party.p2.hp == 1 and "Stabilized" not in s.party.p2.conditions)
	return true

func _path_opportunity_preview() -> bool:
	var s := _state(["Guardian","Ranger"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 1729
	assert(Party.resolve(s,"p1","challenge",rng))
	s.party.p1.at = 34
	s.party.p2.at = 63
	s.combat.at = 27
	s.combat.order = ["p1","p2",Party.FOE]
	s.combat.index = 0
	s.scene.rocks = [25,26,28,29,42,43,44,45]
	var path := Party._path(s,"p1",37)
	assert(path == [34,35,36,37] and Party.provokes_oa(s,"p1",37).is_empty())
	assert(Party.path_opportunities(s,"p1",path).map(func(unit): return unit.id) == [Party.FOE])
	assert("Opportunity attack!" in Party.move(s,"p1",37,rng).outcome)
	return true

func _advantage_and_death_saves() -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var straight := Rules.d20(rng, true, true)
	assert(straight.note == "")
	var adv := Rules.d20(rng, true, false)
	assert("advantage" in adv.note)
	var dis := Rules.d20(rng, false, true)
	assert("disadvantage" in dis.note)
	# Critical successes & critical failures (fumbles)
	var atk_fumble := Rules.attack(1, 40, 10)
	assert(not atk_fumble.hit and atk_fumble.fumble and not atk_fumble.critical)
	var atk_crit := Rules.attack(20, 0, 30)
	assert(atk_crit.hit and atk_crit.critical and not atk_crit.fumble)
	var chk_fumble := Rules.check(1, 20, 10, true)
	assert(not chk_fumble.success and chk_fumble.fumble)
	var chk_crit := Rules.check(20, 0, 30, true)
	assert(chk_crit.success and chk_crit.critical)
	assert(Rules.check(1, 5, 6, false).success)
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

func _intents_consumables_ai_and_landmarks() -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2027
	# 1. Foe intents & bloodied state
	var s := _state(["Guardian", "Healer", "Mage"])
	s.world = {"id": "quay"}
	assert(Party.resolve(s, "p1", "challenge", rng))
	var intent := Party.foe_intent(s, "@foe")
	assert(intent.title == "Tidal Slam" and not intent.bloodied)
	s.combat.hp = 1
	var bloodied_intent := Party.foe_intent(s, "@foe")
	assert(bloodied_intent.bloodied and "Bloodied" in bloodied_intent.detail)
	# 2. Tactical AI planner: downed ally -> stabilize; cornered ranged -> disengage; healthy Healer -> bless
	s.combat.hp = s.combat.max_hp
	s.combat.initiative = {"p1": 20, "p2": 18, "p3": 16, "@foe": 4}
	s.combat.order = ["p1", "p2", "p3", "@foe"]
	s.combat.index = 1
	s.combat.at = 10
	s.party.p1.at = 56
	s.party.p1.hp = 0
	s.party.p2.at = 57
	var plan := Party.plan_ai_turn(s, "p2")
	assert(plan.op == "stabilize")
	# Cornered Mage next to foe chooses disengage (or smoke if carried)
	s.party.p1.hp = s.party.p1.max_hp
	s.combat.index = 2
	s.combat.at = 27
	s.party.p3.at = 26
	var mage_plan := Party.plan_ai_turn(s, "p3")
	assert(mage_plan.op == "disengage")
	# 3. Antitoxin & Smoke vial consumables
	s.party.p3.inventory.append(Party.ANTITOXIN)
	s.party.p3.inventory.append(Party.SMOKE)
	s.party.p3.conditions.append("Poisoned")
	assert("antitoxin" in Party.actions(s, "p3") and "smoke" in Party.actions(s, "p3"))
	var smoke_log := Party.resolve(s, "p3", "smoke", rng)
	assert("smoke vial" in smoke_log and "Warded & Disengaged" in smoke_log and "Disengaged" in s.party.p3.conditions)
	assert(Party.valid(s))
	s.combat.index = 2
	var anti_log := Party.resolve(s, "p3", "antitoxin", rng)
	assert("antitoxin" in anti_log and "Poisoned" not in s.party.p3.conditions)
	assert(Party.valid(s))
	# 4. Skill-checked landmarks & field loot
	var ls := _state(["Guardian", "Mage"])
	ls.party.p1.conditions.append("Poisoned")
	ls.party.p1.hit_dice = 0
	ls.residents = {"keeper": {"name": "Iona Reed", "goal": "Keep the tide channel open."}}
	ls.world = {
		"id": "court",
		"places": {
			"court": {
				"features": [
					{"kind": "cache", "at": 108, "used": false},
					{"kind": "tree", "at": 109, "used": false},
					{"kind": "tent", "at": 110, "used": false},
					{"kind": "ruin", "at": 111, "used": false}
				]
			}
		}
	}
	var cache_res := Sites.resolve(ls, {"at": 108}, "search", "p1", rng)
	assert("antitoxin" in cache_res.to_lower() and Party.ANTITOXIN in ls.party.p1.inventory)
	var tree_res := Sites.resolve(ls, {"at": 109}, "gather", "p1", rng)
	assert("poison" in tree_res.to_lower() and "Poisoned" not in ls.party.p1.conditions)
	var tent_res := Sites.resolve(ls, {"at": 110}, "shelter", "p1", rng)
	assert("Hit Die" in tent_res and ls.party.p1.hit_dice == 1)
	var ruin_res := Sites.resolve(ls, {"at": 111}, "decipher", "p2", rng)
	assert("Arcana" in ruin_res)
	assert(Party.valid(ls))
	# 5. Traditional D&D tavern opening introduces the actual party members inside the starting tavern
	var tpl: Dictionary = Stories.TEMPLATES[0]
	var story := {"title": tpl.title, "premise": tpl.premise, "biome": tpl.biome,
		"sites": {"court": {"name": "The Drowned Stag", "npc": "Ser Gareth Thorne", "role": "Oathbreaker knight", "description": "Rain drums against the panes."}}}
	var opening := Stories.tavern_opening(story, ls.party)
	assert("The Drowned Stag" in opening and "Hero1" in opening and "Hero2" in opening)
	# 6. Tavern interior labels on court + outdoor biome-coherent labels on quay
	ls.story = story
	ls.world.places.court.features.append_array([
		{"kind": "trap", "at": 112, "used": false},
		{"kind": "locked", "at": 113, "used": false},
		{"kind": "fallen", "at": 114, "used": false},
		{"kind": "spring", "at": 115, "used": false},
		{"kind": "secret", "at": 116, "used": false},
		{"kind": "banner", "at": 117, "used": false}
	])
	var tavern_labels := Sites.props(ls).map(func(p): return p.label)
	assert("Cellar strongbox" in tavern_labels and "Taproom bar" in tavern_labels and "War-map table" in tavern_labels)
	ls.world.id = "quay"
	ls.world.places.quay = {"features": ls.world.places.court.features}
	var outdoor_labels := Sites.props(ls).map(func(p): return p.label)
	assert("Mire snare" in outdoor_labels and "Moss-locked chest" in outdoor_labels and "Drowned standard" in outdoor_labels)
	ls.world.id = "court"
	ls.world.places.erase("quay")
	assert(Sites.resolve(ls, {"at": 112}, "disarm", "p1", rng) != "")
	assert(Sites.resolve(ls, {"at": 113}, "unlock", "p1", rng) != "")
	assert(Sites.resolve(ls, {"at": 114}, "examine", "p2", rng) != "")
	assert(Sites.resolve(ls, {"at": 115}, "drink", "p1", rng) != "")
	assert(Sites.resolve(ls, {"at": 116}, "uncover", "p2", rng) != "")
	assert(Sites.resolve(ls, {"at": 117}, "claim", "p1", rng) != "")
	assert(Party.valid(ls))
	# 7. Overworld party follow & formation
	ls.party.p1.at = 18
	ls.party.p2.at = 56
	Party.follow(ls, "p1", [56, 48, 40, 32, 24, 18])
	assert(ls.party.p2.at == 24)
	assert(Party.valid(ls))
	# 8. Clue Codex & discovered count
	var clues := Sites.discovered_lore(ls)
	assert(clues.size() >= 1)
	var prog := Sites.discovered_count(ls)
	assert(prog.done == prog.total and prog.total == 10)
	# 9. Out-of-combat spell preparation swap
	var mage: Dictionary = ls.party.p2
	assert(Party.prepare_spell(mage, "ward") != "")
	assert("ward" in Party.prepared(mage) and Party.prepared(mage).size() == 2)
	assert(Party.prepare_spell(mage, "ward") == "")
	assert(Party.prepare_spell(ls.party.p1, "ward") == "")
	assert(Party.valid(ls))
	var reloaded: Dictionary = JSON.parse_string(JSON.stringify(ls))
	Party.upgrade(reloaded)
	assert(Party.valid(reloaded))
	# 10. Whetstone oil, Starlight phial AoE, Sunburst AoE, and campfire rest banter
	var pair := _state(["Guardian", "Mage"])
	pair.world = {"id": "archive"}
	pair.party.p1.inventory.append(Party.OIL)
	pair.party.p1.inventory.append(Party.PHIAL)
	var oil_log := Party.resolve(pair, "p1", "oil", rng)
	assert("whetstone oil" in oil_log and "Sharpened" in pair.party.p1.conditions)
	var rest_check := _state(["Guardian", "Mage"])
	rest_check.party.p1.hp = 5
	var rest_log := Party.resolve(rest_check, "p1", "rest", rng)
	assert("Hero1" in rest_log and "Hero2" in rest_log and "After a long rest" in rest_log)
	assert(Party.resolve(pair, "p1", "challenge", rng))
	assert(pair.combat.other != {})
	pair.combat.initiative = {"p1": 20, "p2": 18, "@foe": 3, "@echo": 4}
	pair.combat.order = ["p1", "p2", "@echo", "@foe"]
	pair.combat.index = 0
	var hp1_before := int(pair.combat.hp)
	var hp2_before := int(pair.combat.other.hp)
	var phial_log := Party.resolve(pair, "p1", "phial", rng)
	assert("starlight phial" in phial_log and (pair.combat.is_empty() or int(pair.combat.hp) < hp1_before))
	if not pair.combat.is_empty() and pair.combat.other:
		assert(int(pair.combat.other.hp) < hp2_before)
	assert(Party.valid(pair))
	# 11. Procedural Area Architect: infers & validates blueprints + procedural map shapes & sizes
	var bp_tavern := Architect.infer("The Black Anvil Inn", "A smoky taproom with a roaring hearth.")
	assert(Architect.valid(bp_tavern) and bp_tavern.archetype == "tavern" and bp_tavern.indoors and bp_tavern.layout == "hall" and bp_tavern.scale == "compact")
	assert(Architect.shape_id(bp_tavern) == 4 and Architect.obstacle_count(bp_tavern) == 13)
	var bp_crypt := Architect.infer("Aldric's Reliquary", "Floodwater laps at the cracked sarcophagi.")
	assert(Architect.valid(bp_crypt) and bp_crypt.archetype == "crypt" and bp_crypt.layout == "chambers" and Architect.shape_id(bp_crypt) == 5)
	var bp_forge := Architect.infer("Hall of Bellows", "A deep dwarven furnace and iron anvil.")
	assert(Architect.valid(bp_forge) and bp_forge.archetype == "forge" and bp_forge.layout == "chambers")
	var bp_lib := Architect.infer("Sunken Scriptorium", "Tall shelves of damp ledgers and tomes.")
	assert(Architect.valid(bp_lib) and bp_lib.archetype == "library" and bp_lib.layout == "hall")
	var bp_pass := Architect.infer("Widow's Crag", "Wind-scoured snow along a narrow pass.", "frost")
	assert(Architect.valid(bp_pass) and bp_pass.archetype == "wilds" and bp_pass.layout == "passage" and Architect.shape_id(bp_pass) == 7)
	var bp_mire := Architect.infer("Gallowmire", "Crows perch above a sunken bog.", "grove")
	assert(Architect.valid(bp_mire) and bp_mire.layout == "isles" and Architect.shape_id(bp_mire) == 3)
	# Whole-word regression: 'thornwood', 'stagger', 'beginning' must NOT trigger tavern!
	var bp_thorn := Architect.infer("Thornwood Edge", "A staggering mist marks the beginning of the bog.", "grove")
	assert(bp_thorn.archetype == "wilds" and not bp_thorn.indoors)
	# Outer perimeter doorway on HALL has zero tiles further north (flush on exterior wall)
	var hall_scene := {"shape": 4}
	var north_door := Party.Grid.perimeter_tile(hall_scene, "north")
	var north_pt := Party.Grid.point(north_door, hall_scene)
	assert(north_pt.y == -2)
	assert(Architect.prop_name(bp_crypt, "shrine") == "Funerary altar")
	assert(Architect.prop_name(bp_lib, "secret") == "False bookcase")
	assert("trap" not in Architect.feature_kinds(bp_tavern))
	assert("trap" in Architect.feature_kinds(bp_crypt))
	# 12. Base-Model Coherence Config & DM Loom branching/commit
	var cfg := Models.sanitize({"base_temp": 9.9, "base_min_p": -1.0, "base_rep_penalty": 1.15, "loom_branches": 99, "review_guard": false})
	assert(cfg.base_temp == 1.8 and cfg.base_min_p == 0.0 and is_equal_approx(cfg.base_rep_penalty, 1.15) and cfg.loom_branches == 5 and not cfg.review_guard)
	var loom := Expedition.new(null)
	var loom_state := {"scene": {"name": "The Drowned Stag"}, "journal": ["Hero1: Look around\nTable: You scan the taproom.\nDM: Smoke curls near the rafters."]}
	var rolled := await loom.weave_loom(loom_state, 3)
	assert(rolled.size() == 3)
	assert(not loom.apply_loom(loom_state, "You teleport and receive a pearl."))
	var later := loom_state.duplicate(true)
	later.journal.append("Table: Time passes.")
	assert(not loom.apply_loom(later, rolled[0].id))
	var committed := loom.apply_loom(loom_state, rolled[0].id)
	assert(committed and rolled[0].prose in committed.state.journal.back())
	assert(not loom.apply_loom(loom_state, rolled[0].id))
	# Also appends DM line if latest entry only had a Table ruling
	var table_only := {"scene": {"name": "The Drowned Stag"}, "journal": ["Table: You light the hearth."]}
	var table_branches := await loom.weave_loom(table_only, 2)
	var appended := loom.apply_loom(table_only, table_branches[0].id)
	assert(appended and appended.state.journal.back().ends_with("\nDM: " + table_branches[0].prose))
	var successive: Dictionary = table_only.duplicate(true)
	var seen_prose := []
	for available in [2,2,2,2,1,0]:
		var choices := await loom.weave_loom(successive,2)
		assert(choices.size() == available)
		for choice in choices:
			assert(choice.prose not in seen_prose)
		if choices:
			seen_prose.append(choices[0].prose)
			successive = loom.apply_loom(successive,choices[0].id).state
			successive.journal.append("Table: Time passes.")
	# 13. Rogue, Paladin, Firebolt (Burning), Entangle (Restrained), Radiance
	var rp := _state(["Rogue", "Paladin", "Mage", "Healer"])
	rp.party.p3.build = {"base": Party.STATS.Mage.array, "dice": [], "gear": "Iron brooch", "kit": "Mystic kit", "spells": ["firebolt", "shimmer"]}
	rp.party.p4.build = {"base": Party.STATS.Healer.array, "dice": [], "gear": "Heart pendant", "kit": "Medic kit", "spells": ["entangle", "radiance"]}
	assert(Party.outfit(rp.party.p3, rp.party.p3.build) and Party.outfit(rp.party.p4, rp.party.p4.build))
	assert(Party.resolve(rp, "p1", "challenge", rng))
	rp.combat.initiative = {"p1": 20, "p2": 18, "p3": 16, "p4": 14, "@foe": 2}
	rp.combat.order = ["p1", "p2", "p3", "p4", "@foe"]
	rp.combat.index = 0
	rp.combat.max_hp = Party._foe_hp(rp, "@foe")
	rp.combat.hp = rp.combat.max_hp
	rp.combat.at = 27
	rp.party.p1.at = 26
	rp.party.p2.at = 35
	rp.party.p3.at = 34
	rp.party.p4.at = 42
	assert("sneak" in Party.actions(rp, "p1"))
	var sneak_log := Party.resolve(rp, "p1", "sneak", rng)
	assert("Sneak Attack" in sneak_log)
	if not rp.combat.is_empty():
		assert("smite" in Party.actions(rp, "p2"))
		var smite_log := Party.resolve(rp, "p2", "smite", rng)
		assert("Divine Smite" in smite_log and "Blessed" in rp.party.p2.conditions)
	if not rp.combat.is_empty():
		assert("firebolt" in Party.actions(rp, "p3"))
		var fb_log := Party.resolve(rp, "p3", "firebolt", rng)
		assert("Firebolt" in fb_log)
	if not rp.combat.is_empty():
		assert("entangle" in Party.actions(rp, "p4") and "radiance" in Party.actions(rp, "p4"))
		var rad_log := Party.resolve(rp, "p4", "radiance", rng)
		assert("Radiance" in rad_log)
	assert(Party.valid(rp))
	# 14. Fog-of-War discovery & XML World-Pack export/validation
	var xml_text := Content.export_xml({
		"scene": {"name": "Aldric's Reliquary", "shape": 5, "rocks": [12, 28]},
		"world": {"premise": "Seal the barrow.", "blueprint": bp_crypt, "exits": {"quay": 68}, "destinations": {"quay": "The Iron Menhirs"}},
		"npcs": [{"id": "archivist", "name": "Brother Halvor", "role": "Relic-keeper", "at": 18}],
		"props": [{"id": "site_110", "kind": "shrine", "label": "Funerary altar", "at": 110, "lit": false}]
	})
	var val := Content.validate_xml_string(xml_text)
	assert(val.ok and "1 exits, 1 entities" in val.summary)
	assert(not Content.validate_xml_string("<pack><broken></pack>").ok)
	# 15. Risk-tiered mishap damage on failed stunts & DM anti-repeat guard
	var stunt_s := _state(["Guardian"])
	stunt_s.survey = {"history": []}
	stunt_s.discretion = true
	stunt_s.journal = ["Rowan: Look down\nDM: Something stirs below the surface."]
	assert(not Director.is_narration(stunt_s, "Something stirs below the surface."))
	assert(Director.is_narration(stunt_s, "Cold water splashes across your boots."))
	var hurt := false
	for i in 30:
		stunt_s.party.p1.hp = stunt_s.party.p1.max_hp
		var dec := await Rulings.adjudicate(stunt_s, "p1", "I jump down the well", null, 0, rng)
		if not dec.success and "mishap damage" in dec.text and stunt_s.party.p1.hp < stunt_s.party.p1.max_hp:
			hurt = true
			break
	assert(hurt)

	# 16. Director v2 defect filter (opener, ngram, leak, ghost, ramble) and sentence trimming
	assert(Director.narration_defect(stunt_s, "Something stirs below the surface of the old courtyard.") == "opener")
	assert(Director.narration_defect(stunt_s, "You take 4 HP damage from the fall.") == "leak")
	stunt_s.journal.append("Rowan: Listen\nDM: Cold sea fog curls around the iron rim of the old stone well.")
	assert(Director.narration_defect(stunt_s, "Rain falls while sea fog curls around the iron rim tonight.") == "ngram")
	assert(Director._trim_sentences("First sentence. Second sentence. Third sentence. Fourth sentence.", 3) == "First sentence. Second sentence. Third sentence.")
	var ghost_s := stunt_s.duplicate(true)
	ghost_s.world = {"id": "quay"}
	ghost_s.story = {"sites": {
		"court": {"name": "Taproom", "description": "Warm tavern.", "npc": "Maren", "role": "barkeep"},
		"quay": {"name": "Quay", "description": "Wet pier.", "npc": "Voss", "role": "ferryman"}
	}}
	ghost_s.posts = {"keeper":"keeper","pilot":"pilot"}
	ghost_s.residents = {"keeper":{"name":"Maren","post":"keeper"},"pilot":{"name":"Voss","post":"pilot"}}
	assert(Director.narration_defect(ghost_s, "Maren pours an ale beside the wet pilings.", "I inspect the pier") == "ghost")
	assert(Director.narration_defect(ghost_s, "Voss coils a wet hawser beside the creaking pilings.", "I inspect the pier") == "")

	# 17. Expanded world catalog: 55+ interactive objects & 14 architectural archetypes
	assert(Sites.KINDS.size() >= 55)
	for k in Sites.KINDS.keys():
		assert(k in Sites.DONE)
		assert(Sites.KINDS[k].size() == 3)
	const Arch = preload("res://engine/architect.gd")
	assert(Arch.ARCHETYPES.size() >= 14)
	assert(Arch.FLOORS.size() >= 12)
	assert(Arch.FURNITURES.size() >= 14)
	for arch in Arch.ARCHETYPES:
		var bp: Dictionary = Arch.DEFAULTS[arch]
		assert(Arch.valid(bp))
		var fk := Arch.feature_kinds(bp)
		assert(fk.size() >= 6 and fk.size() <= Sites.NUMBER)
		for kind in fk:
			assert(kind in Sites.KINDS)
			assert(kind not in ["crystal", "banner"])
	assert(Arch.infer("Abbey of St. Jude", "Marble chapel with tall pews").archetype == "temple")
	assert(Arch.infer("Sunken Cistern", "Flooded brick sewer and iron sluice").archetype == "sewer")
	assert(Arch.infer("Apothecary Lab", "Bubbling alchemy workshop").archetype == "alchemist")
	assert(Arch.infer("Old Gaol", "Iron dungeon cells and shackles").archetype == "prison")
	assert(Arch.infer("Mistwood Cemetery", "Leaning headstones in wet dirt").archetype == "graveyard")

	# 18. Connected Quest Web (Notice Board -> Key -> Cellar -> Evidence -> Confrontation + Barter)
	const Quests = preload("res://game/quests.gd")
	var qs := _state(["Guardian"])
	qs.world = {"id": "court"}
	qs.story = {"title": "Barrow of the Drowned King", "biome": "grove", "premise": "Test premise"}
	var q := Quests.ensure(qs)
	assert(q.gold == 12 and not Quests.has_key(qs))
	assert("Quest Updated" in Quests.on_site(qs, "notice_board", qs.party.p1))
	assert(qs.quests.gold == 17)
	assert("Rusted Cellar Key" in Quests.on_site(qs, "fallen", qs.party.p1))
	assert(Quests.has_key(qs))
	assert("Aldric's Signet Letter" in Quests.on_site(qs, "cellar_door", qs.party.p1))
	assert(Quests.has_evidence(qs) and qs.quests.gold == 32)
	assert("Quest Completed" in Quests.on_talk(qs, "quay", qs.party.p1))
	assert(qs.quests.gold == 57)
	var bought := Quests.barter(qs, "p1", "oil")
	assert("Whetstone oil" in bought and qs.quests.gold == 51 and Party.OIL in qs.party.p1.inventory)

	# 19. Dynamic Mentioned-Location Materializer (mention apothecary -> route -> lazy alchemist map -> resident + barter -> return)
	const Stories = preload("res://game/stories.gd")
	const World = preload("res://game/world.gd")
	const Residents = preload("res://game/residents.gd")
	var exp_eng := Expedition.new(null)
	var ds: Dictionary = await exp_eng.begin_story(Stories.TEMPLATES[0])
	assert(await exp_eng.initialize(ds, false, "standard"))
	assert(Expedition.valid(ds))
	var found := await World.discover_mentioned_place(ds, "Try the old apothecary down the lane.", "Are there any stores nearby?", null)
	assert(found and found.id == "dyn_old_apothecary")
	Residents.register_resident(ds, found.id, found.spec)
	assert(Expedition.valid(ds))
	assert(found.id in World.public_view(ds).exits)
	var exit_tile: int = int(World.public_view(ds).exits[found.id])
	var walked := await exp_eng.turn(ds, "host", "walk", "", exit_tile)
	assert(walked and Expedition.valid(walked.state))
	var entered := await exp_eng.turn(walked.state, "host", "/travel " + found.id, "", -1)
	assert(entered and Expedition.valid(entered.state))
	var shop_s: Dictionary = entered.state
	assert(shop_s.world.id == found.id)
	assert(World.public_view(shop_s).blueprint.archetype == "alchemist")
	assert(World.public_view(shop_s).blueprint.indoors == true)
	assert("court" in World.public_view(shop_s).exits)
	assert(Residents.public_view(shop_s, "host")[0].name == "Ysolde")
	var shop_buy := await exp_eng.turn(shop_s, "host", "/barter antitoxin", "", -1)
	assert(shop_buy and Expedition.valid(shop_buy.state))
	return true
