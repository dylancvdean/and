extends SceneTree

const Party = preload("res://game/party.gd")
const Rules = preload("res://rules/fifth.gd")
const Character = preload("res://rules/fifth_character.gd")

func _state(size := 3) -> Dictionary:
	var party := {}
	for n in size:
		var id := "p" + str(n + 1)
		party[id] = Party.create("Hero " + id, Party.ROLES[n % 3], n > 0)
	return {"party":party, "scene":{"gate":6, "keeper":18, "relic":37, "rocks":[3,12,28]},
		"combat":{}, "cleared":false}

func _initialize():
	assert(not Rules.attack(1, 40, 10).hit)
	assert(Rules.attack(20, 0, 30).critical)
	assert(Rules.attack(7, 5, 12).hit)
	assert(not Rules.attack(6, 5, 12).hit)
	assert(Rules.level(299) == 1 and Rules.level(300) == 2)
	assert(Rules.level(899) == 2 and Rules.level(900) == 3)
	assert(Rules.level(2699) == 3 and Rules.level(2700) == 4)
	assert(Party.create("", "Mage", true).is_empty())
	assert(Party.create("Name", "unknown", true).is_empty())
	assert(_validation())
	assert(_characters())
	assert(_builds())
	assert(_spells())
	assert(_abilities())
	assert(_movement())
	assert(_paired())
	assert(_paired_rounds())
	assert(_campaign())
	assert(_rescue())
	print("PASS party, movement, initiative, targets, abilities, saves, conditions, spells, rests, validation, deterministic reload, progression and loot")
	quit()

func _builds():
	var rng := RandomNumberGenerator.new()
	rng.seed = 872
	assert(Character.kept([2,6,2,4]) == 12)
	var dice := Character.roll_abilities(rng)
	rng.seed = 872
	assert(dice == Character.roll_abilities(rng))
	var build := {"dice":dice,"base":dice.map(Character.kept),"gear":"Heart pendant","kit":"Mystic kit","spells":["renew","ward"]}
	var s := _state(2)
	var mage = s.party.p2
	assert(Party.outfit(mage,JSON.parse_string(JSON.stringify(build))))
	assert(Party.valid(s) and mage.inventory == [Party.DRAUGHT, Party.DRAUGHT])
	assert(mage.max_hp == Party.STATS.Mage.die + Character.modifier(mage.abilities,"con") + 2)
	assert(Party.armor(mage) == 12)
	var max_hp: int = mage.max_hp
	for patch in [{"spells":["renew","renew"]},{"spells":["renew","burst"]},{"spells":[]},{"gear":"Unknown"},{"kit":"Unknown"},{"base":[18,18,18,18,18,18]},{"dice":[]},{"dice":[[1]]}]:
		var invalid := s.duplicate(true)
		invalid.party.p2.build.merge(patch,true)
		assert(not Party.valid(invalid))
	var bad := s.duplicate(true)
	bad.party.p2.build.dice[0][0] = 6.5
	assert(not Party.valid(bad))
	bad = s.duplicate(true)
	bad.party.p2.abilities.con += 1
	assert(not Party.valid(bad))
	bad = s.duplicate(true)
	bad.party.p2.inventory.append(Party.TONIC)
	assert(not Party.valid(bad))
	bad = s.duplicate(true)
	bad.party.p2.equipment.append(Party.CHARM)
	assert(not Party.valid(bad))
	mage.focus = 1
	assert(Party.resolve(s,"p2","draught",rng))
	assert(mage.focus == 2 and mage.inventory.size() == 1 and Party.valid(s))
	assert(not Party.resolve(s,"p2","draught",rng))
	assert(Party.resolve(s,"p2","challenge",rng))
	s.combat.order = ["p2","p1","@foe"]
	s.combat.initiative = {"p2":15,"p1":10,"@foe":2}
	s.combat.index = 0
	s.combat.at = 16
	s.party.p1.hp = 1
	assert("shimmer" not in Party.actions(s,"p2"))
	assert(Party.resolve(s,"p2","renew",rng))
	assert(mage.slots == 1 and s.party.p1.hp > 1 and Party.valid(s))
	Party._award(s)
	assert(Party.valid(s) and mage.max_hp > max_hp and mage.level == 2)
	assert(Party.resolve(s,"p2","equip",rng) and Party.valid(s))
	assert(Party.armor(mage) == 13 and "Heart pendant" in mage.equipment)
	assert(Party.resolve(s,"p2","unequip",rng) and Party.valid(s))
	s = _state(1)
	var ranger := Party.create("Fenn","Ranger",false)
	s.party.p1 = ranger
	var bonus := Party.attack_bonus(ranger)
	assert(not Party.outfit(ranger,build))
	build.merge({"gear":"Hawk ring","kit":"Medic kit","base":Party.STATS.Ranger.array,"dice":[],"spells":[]},true)
	assert(Party.outfit(ranger,build) and Party.valid(s))
	assert(Party.attack_bonus(ranger) == bonus+1 and ranger.max_slots == 0)
	assert(Party.resolve(s,"p1","challenge",rng))
	s.combat.at = 16
	assert(Party.resolve(s,"p1","volley",rng))
	assert(Party.valid(s) and (s.cleared or ranger.focus == 1))
	return true

func _characters():
	var s := _state()
	var mage: Dictionary = s.party.p2
	var rng := RandomNumberGenerator.new()
	rng.seed = 345
	assert(Character.modifier(mage.abilities, "str") == -1)
	assert(Character.modifier(mage.abilities, "int") == 3)
	assert(Character.scores([15,15,13,12,10,8],{}).is_empty())
	assert(Character.proficiency(4) == 2 and Character.proficiency(5) == 3)
	assert(Party.check(mage, "arcana", 6, rng).success)
	assert(not Party.check(mage, "invalid", 10, rng))
	assert(not Character.save(mage, "con", 23, rng).success)
	assert(Character.save(mage, "int", 6, rng).success)
	mage.conditions.append("Poisoned")
	assert("disadvantage" in Party.check(mage, "investigation", 15, rng).report)
	assert("disadvantage" not in Character.save(mage, "int", 15, rng).report)
	mage.hp = 1
	mage.slots -= 1
	assert(Party.resolve(s, "p2", "short_rest", rng))
	assert(mage.hp > 1 and mage.slots == 1 and mage.hit_dice == 0)
	assert(not Party.resolve(s, "p2", "short_rest", rng))
	s.camp_supplies = 40
	assert(Party.resolve(s, "p2", "rest", rng))
	assert(mage.conditions.is_empty() and mage.slots == mage.max_slots and mage.hit_dice == 1)
	var sheet := ["abilities","skills","saves","hit_dice","slots","max_slots","conditions"]
	for key in sheet:
		mage.erase(key)
	assert(not Party.valid(s))
	Party.upgrade(s)
	assert(Party.valid(s))
	mage.slots = 0
	Party.upgrade(s)
	assert(mage.slots == 0)
	mage.erase("hit_dice")
	Party.upgrade(s)
	assert(not Party.valid(s))
	return true

func _spells():
	var s := _state()
	var rng := RandomNumberGenerator.new()
	rng.seed = 104
	assert(Party.resolve(s, "p1", "challenge", rng))
	s.combat.initiative = {"p1":8, "p2":18, "p3":20, "@foe":2}
	s.combat.order = ["p3","p2","p1","@foe"]
	s.combat.index = 0
	s.combat.at = 16
	assert(Party.resolve(s, "p3", "ward", rng))
	assert(s.party.p3.slots == 1)
	for p in s.party.values():
		assert(p.conditions == ["Warded"])
	assert(Party.resolve(s, "p2", "shimmer", rng))
	assert(s.party.p2.slots == 1 and s.combat.hp < s.combat.max_hp)
	assert(Party.resolve(s, "p1", "flee", rng))
	for p in s.party.values():
		assert(not p.conditions)
	assert(Party.valid(s))
	var poisoned := false
	for i in 50:
		s = _state(1)
		s.world = {"id":"fen"}
		s.party.p1.at = 8
		assert(Party.resolve(s, "p1", "challenge", rng))
		if s.party.p1.conditions.has("Poisoned"):
			poisoned = true
			break
	assert(poisoned)
	return true

func _validation():
	var s := _state()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	assert(Party.valid(s))
	assert(Party.current(s).is_empty())
	for field in s.party.p1:
		var bad := s.duplicate(true)
		bad.party.p1.erase(field)
		assert(not Party.valid(bad), field)
	for change in [{"hp":32}, {"focus":1.5}, {"equipment":["Tide charm"]}, {"xp":-1}, {"at":64}, {"inventory":["gold"]}]:
		var bad := s.duplicate(true)
		bad.party.p1.merge(change,true)
		assert(not Party.valid(bad))
	assert(Party.resolve(s, "p1", "challenge", rng))
	assert(Party.valid(s))
	for field in s.combat:
		var bad := s.duplicate(true)
		bad.combat.erase(field)
		assert(not Party.valid(bad), field)
	for change in [{"index":0.7}, {"hp":0}, {"order":[]}, {"initiative":{}}, {"guards":["nobody"]}, {"at":3}]:
		var bad := s.duplicate(true)
		bad.combat.merge(change,true)
		assert(not Party.valid(bad))
	var before := JSON.stringify(s)
	var previous := rng.state
	var other := "p2" if Party.current(s) == "p1" else "p1"
	assert(not Party.resolve(s, other, "attack", rng))
	assert(not Party.resolve(s, Party.current(s), "challenge", rng))
	assert(before == JSON.stringify(s) and previous == rng.state)
	assert(Party.resolve(s, Party.current(s), "flee", rng))
	assert(not s.cleared and Party.valid(s) and s.combat.is_empty())
	return true

func _abilities():
	var rng := RandomNumberGenerator.new()
	rng.seed = 97
	var s := _state()
	assert(Party.resolve(s, "p1", "challenge", rng))
	# Choose initiative values so every role gets a turn before the foe.
	s.combat.initiative = {"p1":20, "p2":18, "p3":17, "@foe":2}
	s.combat.order = ["p1","p2","p3","@foe"]
	s.combat.index = 0
	s.combat.at = 16
	assert(Party.resolve(s, "p1", "rally", rng))
	assert(s.party.p1.focus == 1 and s.combat.guards == ["p1"])
	assert(Party.resolve(s, "p2", "burst", rng))
	assert(s.party.p2.focus == 1 and s.combat.hp < s.combat.max_hp)
	s.party.p2.hp = 0
	assert(Party.resolve(s, "p3", "mend", rng))
	assert(s.party.p3.focus == 1 and s.party.p2.hp > 0)
	assert(s.combat.guards.is_empty() and s.combat.round == 2)
	assert(Party.resolve(s, "p1", "guard", rng))
	assert(s.combat.guards == ["p1"])
	s.party.p2.focus = 0
	assert(not Party.resolve(s, "p2", "burst", rng))
	assert(Party.resolve(s, "p2", "flee", rng))
	s.party.p2.hp = 1
	assert(Party.resolve(s, "p2", "potion", rng))
	assert(s.party.p2.hp > 1 and s.party.p2.inventory.is_empty())
	s.camp_supplies = 40
	assert(Party.resolve(s, "p1", "rest", rng))
	assert(s.party.p2.hp == s.party.p2.max_hp and s.party.p2.focus == s.party.p2.max_focus)
	return true

func _movement():
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var s := _state(3)
	assert(Party.reachable(s,"p1").is_empty())
	assert(Party.distance(s,"p1") == -1)
	assert(Party.resolve(s,"p1","challenge",rng))
	s.combat.initiative = {"p1":20, "p2":18, "p3":17, "@foe":2}
	s.combat.order = ["p1","p2","p3","@foe"]
	s.combat.index = 0
	s.combat.at = 0
	s.party.p2.at = 57
	s.scene.rocks = [48,50]
	assert(Party.attack_range(s,"p1") == 1)
	assert(Party.attack_range(s,"p2") == 6)
	assert(Party.attack_range(s,"p3") == 4)
	assert(Party.distance(s,"p1") == 7)
	assert(Party.reachable(s,"p2").is_empty())
	assert(not Party.move(s,"p2",49))
	var available := Party.reachable(s,"p1")
	assert(49 in available and 48 not in available and 57 not in available)
	var before := JSON.stringify(s)
	for tile in [0,-1,64,48,57,56,7]:
		assert(not Party.move(s,"p1",tile))
	assert(not Party.resolve(s,"p1","attack",rng))
	assert(JSON.stringify(s) == before)
	var result := Party.move(s,"p1",49)
	assert(result.path == [56,49] and s.combat.remaining == 5)
	assert(Party.current(s) == "p1" and s.at == 49)
	assert(Party.valid(s))
	var loaded = JSON.parse_string(JSON.stringify(s))
	Party.upgrade(loaded)
	assert(loaded.combat.remaining == 5 and Party.valid(loaded))
	assert(Party.move(loaded,"p1",9))
	assert(loaded.combat.remaining == 0 and not Party.reachable(loaded,"p1"))
	assert(not Party.move(loaded,"p1",8))
	assert(not "advance" in Party.actions(loaded,"p1"))
	assert(Party.resolve(loaded,"p1","guard",rng))
	assert(loaded.combat.remaining == Party.SPEED)
	assert(not "burst" in Party.actions(loaded,"p2"))
	assert(not "shimmer" in Party.actions(loaded,"p2"))
	assert(Party.resolve(loaded,"p2","advance",rng))
	assert(Party.distance(loaded,"p2") == 6)
	assert(Party.current(loaded) == "p3")
	assert(Party.resolve(loaded,"p3","guard",rng))
	assert(loaded.combat.at != 0 and Party.valid(loaded))
	assert(Party.distance(loaded,"p1") == 1)
	assert("attack" in Party.actions(loaded,"p1"))
	assert(not Party.move(loaded,"p1",loaded.combat.at))
	loaded.combat.remaining = 7
	assert(not Party.valid(loaded))
	loaded.combat.erase("remaining")
	Party.upgrade(loaded)
	assert(loaded.combat.remaining == Party.SPEED and Party.valid(loaded))
	loaded.combat.at = loaded.party.p1.at
	assert(not Party.valid(loaded))
	return true

func _campaign():
	var s := _state(4)
	var rng := RandomNumberGenerator.new()
	var replay := RandomNumberGenerator.new()
	rng.seed = 105
	for place in ["court", "quay", "archive", "fen"]:
		s.world = {"id":place}
		s.cleared = false
		assert(Party.resolve(s, "p1", "challenge", rng))
		var restored: Dictionary = JSON.parse_string(JSON.stringify(s))
		replay.state = rng.state
		for i in 60:
			if s.combat.is_empty():
				break
			assert(Party.valid(restored))
			var id := Party.current(s)
			var op: String = Party.actions(s,id)[0]
			var text := Party.resolve(s,id,op,rng)
			assert(text and Party.resolve(restored,id,op,replay) == text)
			assert(Party.valid(s) and Party.valid(restored))
		assert(s.cleared and restored.cleared)
		assert(not Party.resolve(s,"p1","challenge",rng))
	assert(s.party.p1.xp == 1200 and s.party.p1.level == 3)
	var base := Party.armor(s.party.p1)
	assert(Party.resolve(s,"p1","equip",rng))
	assert(Party.armor(s.party.p1) == base + 1)
	assert(not Party.resolve(s,"p1","equip",rng))
	assert(Party.resolve(s,"p1","unequip",rng))
	assert(Party.armor(s.party.p1) == base and Party.valid(s))
	return true

func _paired():
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	for first in [Party.FOE,Party.ECHO]:
		var s := _state(2)
		s.world = {"id":"archive"}
		assert(Party.foes(s).is_empty() and Party.focus(s) == "")
		assert(not Party.target(s,"p1",first))
		assert(Party.resolve(s,"p1","challenge",rng))
		assert(Party.valid(s))
		assert(Party.foes(s).size() == 2)
		assert(Party.foes(s)[0].id == Party.FOE)
		assert(Party.foes(s)[1].id == Party.ECHO)
		assert(Party.foes(s)[0].at != Party.foes(s)[1].at)
		# Force initiative adversaries on opposite sides of the acting member.
		s.combat.initiative = {"p1":9,"p2":18,"@foe":20,"@echo":14}
		s.combat.order = ["@foe","p2","@echo","p1"]
		s.combat.index = 1
		s.party.p2.at = 42
		assert(Party.target(s,"p2",Party.FOE))
		s.combat.at = 43
		s.combat.hp = 1
		s.combat.other.at = 32
		s.combat.other.hp = 1
		assert(Party.valid(s))
		var untouched := JSON.stringify(s)
		assert(not Party.target(s,"p1",Party.ECHO))
		assert(not Party.target(s,"p2","missing"))
		var public := Party.foes(s)
		public[0].hp = 0
		assert(JSON.stringify(s) == untouched)
		var choices := Party.reachable(s,"p2")
		assert(43 not in choices and 32 not in choices)
		assert(Party.target(s,"p2",Party.ECHO))
		assert(Party.distance(s,"p2") == 3)
		assert(Party.reachable(s,"p2") == choices)
		assert(Party.current(s) == "p2" and s.combat.remaining == Party.SPEED)
		assert(Party.target(s,"p2",first))
		assert(Party.focus(s) == first)
		for change in [{"id":first},{"hp":0},{"at":s.combat.at},{"at":3},{"max_hp":500},{"name":"Unknown"},{"index":0}]:
			var bad := s.duplicate(true)
			bad.combat.other.merge(change,true)
			assert(not Party.valid(bad))
		s = JSON.parse_string(JSON.stringify(s))
		Party.upgrade(s)
		assert(Party.valid(s) and Party.focus(s) == first)
		assert(Party.resolve(s,"p2","shimmer",rng))
		assert(Party.valid(s) and not s.cleared)
		assert(Party.current(s) == "p1")
		assert(s.party.p2.xp == 0 and s.party.p2.inventory.size() == 1)
		assert(Party.foes(s).size() == 1 and Party.focus(s) != first)
		assert(first not in s.combat.initiative and first not in s.combat.order)
		assert(not Party.target(s,"p1",first))
		assert(Party.resolve(s,"p1","guard",rng))
		assert(Party.current(s) == "p2" and Party.valid(s))
		assert(Party.resolve(s,"p2","shimmer",rng))
		assert(s.cleared and s.party.p2.xp == 300 and Party.foes(s).is_empty())
		assert(Party.valid(s))
	# A saved single-foe fight in the fen must stay a single-foe fight.
	var old := _state(1)
	old.world = {"id":"fen"}
	assert(Party.resolve(old,"p1","challenge",rng))
	assert(Party.target(old,"p1",Party.FOE))
	old.combat.erase("id")
	old.combat.erase("other")
	old.combat.order.erase(Party.ECHO)
	old.combat.initiative.erase(Party.ECHO)
	old.combat.index = old.combat.order.find("p1")
	Party.upgrade(old)
	assert(Party.valid(old) and Party.foes(old).size() == 1)
	return true

func _rescue():
	var s := _state(1)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	s.difficulty = "perilous"
	s.party.p1.hp = 1
	assert(Party.resolve(s, "p1", "challenge", rng))
	for i in 100:
		if not s.combat:
			break
		assert(Party.resolve(s, "p1", "guard", rng))
	assert(s.combat.is_empty() and not s.cleared and Party.valid(s))
	assert(s.party.p1.hp == 1 and s.party.p1.xp == 0)
	return true

func _paired_rounds():
	# Exercise different speeds, initiative ties, statuses and turn skips
	# across both paired sites and parties of one to four adventurers.
	for trial in 24:
		var rng := RandomNumberGenerator.new()
		rng.seed = 700 + trial
		var s := _state(1 + trial % 4)
		s.world = {"id":"archive" if trial < 12 else "fen"}
		s.difficulty = ["story","standard","perilous"][trial % 3]
		assert(Party.resolve(s,"p1","challenge",rng))
		for i in 80:
			assert(Party.valid(s))
			if not s.combat:
				break
			var id := Party.current(s)
			var enemies := Party.foes(s)
			if enemies.size() == 2 and i % 3 == 1:
				assert(Party.target(s,id,enemies[1].id))
			var actions := Party.actions(s,id)
			var op: String = actions[0]
			if "shimmer" in actions:
				op = "shimmer"
			elif "rally" in actions and s.party[id].hp < 5:
				op = "rally"
			assert(Party.resolve(s,id,op,rng))
		assert(not s.combat and Party.valid(s))
		for p in s.party.values():
			assert(p.xp == (300 if s.cleared else 0))
	return true
