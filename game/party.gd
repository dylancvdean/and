extends RefCounted

const Rules = preload("res://rules/fifth.gd")
const Character = preload("res://rules/fifth_character.gd")
const SKILLS = Character.SKILLS
const Grid = preload("res://engine/grid.gd")
const FOE = "@foe"
const SPEED = 6
const RANGE = {"Guardian":1, "Healer":4, "Mage":6}
const ROLES = ["Guardian", "Mage", "Healer"]
const STATS = {
	"Guardian": {"hp":13, "gain":9, "ac":16, "die":10, "skill":"rally",
		"array":[15,12,14,8,13,10], "boosts":{"str":1, "con":2},
		"skills":["athletics","survival"], "saves":["str","con"], "primary":"str"},
	"Mage": {"hp":8, "gain":6, "ac":12, "die":6, "skill":"burst",
		"array":[8,14,13,15,12,10], "boosts":{"int":2, "con":1},
		"skills":["arcana","investigation"], "saves":["int","wis"], "primary":"int"},
	"Healer": {"hp":10, "gain":7, "ac":14, "die":8, "skill":"mend",
		"array":[12,10,14,8,15,13], "boosts":{"wis":2, "cha":1},
		"skills":["medicine","insight"], "saves":["wis","cha"], "primary":"wis"}
}
const PALETTE = ["5bccbf", "ed9785", "94baef", "f3cf68", "ac9af2", "afd77f"]
const CHARM = "Tide charm"
const TONIC = "Tonic"
const ENCOUNTERS = {
	"court": {"name":"Mist wisp", "hp":9, "ac":12, "die":4, "dex":1},
	"quay": {"name":"Brine shade", "hp":13, "ac":13, "die":6, "dex":2},
	"archive": {"name":"Ink revenant", "hp":15, "ac":14, "die":6, "dex":0},
	"fen": {"name":"Glass eel", "hp":18, "ac":12, "die":8, "dex":3}
}
const DIFFICULTY = {"story":-2, "standard":0, "perilous":2}

static func _foe(s: Dictionary) -> Dictionary:
	var world = s.get("world", {})
	if not world is Dictionary:
		return ENCOUNTERS.court
	return ENCOUNTERS.get(world.get("id", "court"), ENCOUNTERS.court)

static func _adjust(s: Dictionary) -> int:
	return DIFFICULTY.get(s.get("difficulty", "standard"), 0)

static func create(name: String, role: String, ai: bool) -> Dictionary:
	name = name.strip_edges()
	if not _text(name, 32) or role not in ROLES:
		return {}
	var color := (name + role).hash() % PALETTE.size()
	var member := {"name": name, "role": role, "ai": ai, "hp": STATS[role].hp,
		"max_hp": STATS[role].hp, "level": 1, "xp": 0, "focus": 2, "max_focus": 2,
		"inventory": [TONIC], "equipment": [], "at": 56,
		"appearance": PALETTE[color], "voice": "profile%d" % (name.hash() % 8 + 1)}
	_add_sheet(member)
	return member

static func _add_sheet(member: Dictionary):
	var stats: Dictionary = STATS[member.role]
	member.abilities = Character.scores(stats.array, stats.boosts)
	member.skills = stats.skills.duplicate()
	member.saves = stats.saves.duplicate()
	member.hit_dice = member.level
	member.max_slots = Character.slots(member.level, member.role != "Guardian")
	member.slots = member.max_slots
	member.conditions = []

static func upgrade(s: Dictionary):
	if not s.get("party") is Dictionary:
		return
	if s.get("combat") is Dictionary and s.combat and not s.combat.has("remaining"):
		s.combat.remaining = SPEED
	for member in s.party.values():
		if not member is Dictionary or member.get("role") not in ROLES or not _number(member.get("level"),1,4):
			continue
		var fields := ["abilities","skills","saves","hit_dice","max_slots","slots","conditions"]
		if not fields.any(func(key): return member.has(key)):
			_add_sheet(member)

static func check(member: Dictionary, skill: String, dc: int, rng: RandomNumberGenerator) -> Dictionary:
	return Character.check(member, skill, dc, rng)

static func _needs_rest(p: Dictionary) -> bool:
	return p.hp < p.max_hp or p.focus < p.max_focus or p.hit_dice < p.level or p.slots < p.max_slots or not p.conditions.is_empty()

static func armor(member: Dictionary) -> int:
	return STATS[member.role].ac + (1 if CHARM in member.equipment else 0)

static func current(s: Dictionary) -> String:
	return "" if s.combat.is_empty() else s.combat.order[int(s.combat.index)]

static func attack_range(s: Dictionary, actor: String) -> int:
	return RANGE[s.party[actor].role] if actor in s.party else 0

static func distance(s: Dictionary, actor: String) -> int:
	if not s.combat or actor not in s.party:
		return -1
	return Grid.route(s.party[actor].at, s.combat.at, s.scene.rocks).size() - 1

# Allies can pass one another on the narrow causeway, but cannot share a
# destination. The foe blocks the entire path, including any intermediate step.
static func _path(s: Dictionary, actor: String, tile: int) -> Array:
	if not Grid.cell(tile) or not s.combat or actor not in s.party or actor != current(s):
		return []
	if s.combat.remaining <= 0 or s.party.values().any(func(p): return p.at == tile):
		return []
	var path := Grid.route(s.party[actor].at, tile, s.scene.rocks + [int(s.combat.at)])
	return path if path.size() - 1 <= s.combat.remaining else []

static func reachable(s: Dictionary, actor: String) -> Array:
	var tiles := []
	if s.combat and current(s) == actor and s.combat.remaining > 0:
		for tile in Grid.SIZE * Grid.SIZE:
			if _path(s, actor, tile):
				tiles.append(tile)
	return tiles

static func move(s: Dictionary, actor: String, tile: int) -> Dictionary:
	var path := _path(s,actor,tile)
	if path.is_empty():
		return {}
	var cost := path.size() - 1
	s.combat.remaining = int(s.combat.remaining) - cost
	s.party[actor].at = tile
	s.at = tile
	return {"path":path, "outcome":"%s moves %d tiles. %d movement left." % [
		s.party[actor].name, cost, s.combat.remaining]}

static func _approach(s: Dictionary, actor: String) -> int:
	# Stop at the first tile in range, or as close as this turn permits.
	var path := Grid.route(s.party[actor].at,s.combat.at,s.scene.rocks)
	var goal := path.size() - 1 - attack_range(s, actor)
	if goal <= 0:
		return -1
	var steps := mini(goal, s.combat.remaining)
	for i in range(steps,0,-1):
		if _path(s,actor,path[i]):
			return path[i]
	# An ally occupies the ideal tile. Step around them if there is room.
	for i in range(steps+1, mini(path.size()-1, int(s.combat.remaining)+1)):
		if _path(s,actor,path[i]):
			return path[i]
	# Another approach may be open even when an ally occupies the tile
	# between this actor and the foe. Prefer the closest legal endpoint.
	var best := -1
	var gap := path.size() - 1
	for tile in reachable(s,actor):
		var candidate := Grid.route(tile,s.combat.at,s.scene.rocks).size() - 1
		if candidate > 0 and candidate < gap:
			gap = candidate
			best = tile
	return best

static func actions(s: Dictionary, actor: String) -> Array:
	if not s.party.has(actor):
		return []
	var member: Dictionary = s.party[actor]
	var ops := []
	if s.combat.is_empty():
		if not s.cleared and _spawn(s) >= 0:
			ops.append("challenge")
		if member.hp < member.max_hp and member.hit_dice > 0:
			ops.append("short_rest")
		if s.party.values().any(_needs_rest):
			ops.append("rest")
		if CHARM in member.equipment:
			ops.append("unequip")
		elif CHARM in member.inventory:
			ops.append("equip")
	else:
		if current(s) != actor:
			return []
		var gap := distance(s,actor)
		var in_range := gap > 0 and gap <= attack_range(s,actor)
		if in_range:
			ops.append("attack")
		elif _approach(s,actor) >= 0:
			ops.append("advance")
		ops.append("guard")
		var wounded: bool = s.party.values().any(func(p): return p.hp < p.max_hp)
		var usable: bool = (member.role != "Healer" or wounded) and (member.role != "Mage" or in_range)
		if member.focus > 0 and usable:
			ops.append(STATS[member.role].skill)
		if member.slots > 0:
			if member.role == "Mage" and in_range:
				ops.append("shimmer")
			elif member.role == "Healer" and s.party.values().any(func(p): return "Warded" not in p.conditions):
				ops.append("ward")
		ops.append("flee")
	if member.hp < member.max_hp and TONIC in member.inventory:
		ops.append("potion")
	return ops

# The authority calls this on its uncommitted copy. Reject before consuming RNG.
static func resolve(s: Dictionary, actor: String, op: String, rng: RandomNumberGenerator) -> String:
	if op not in actions(s, actor):
		return ""
	var member: Dictionary = s.party[actor]
	var log := PackedStringArray()
	match op:
		"challenge":
			_begin(s, rng, log)
			_advance(s, rng, log)
			return " ".join(log)
		"rest":
			for p in s.party.values():
				Character.long_rest(p)
				p.focus = p.max_focus
			return "After a long rest the party recovers health, focus and spell slots."
		"short_rest":
			var gained := Character.short_rest(member, STATS[member.role].die, rng)
			return "%s spends one Hit Die during a short rest and recovers %d HP." % [member.name, gained]
		"equip":
			member.inventory.erase(CHARM)
			member.equipment.append(CHARM)
			return "%s equips the tide charm (+1 AC)." % member.name
		"unequip":
			member.equipment.erase(CHARM)
			member.inventory.append(CHARM)
			return "%s puts the tide charm away." % member.name
		"potion":
			member.inventory.erase(TONIC)
			var recovered := _heal(member, Rules.roll(rng, 2, 4) + 2)
			log.append("%s drinks a tonic and recovers %d HP." % [member.name, recovered])
		"flee":
			_end(s)
			return "The party escapes into the mist."
		"advance":
			var step := move(s,actor,_approach(s,actor))
			log.append("%s advances to tile %d." % [member.name,step.path.back()])
		"attack":
			var mod := Character.modifier(member.abilities, STATS[member.role].primary)
			var hit := Rules.strike(rng, mod + Character.proficiency(member.level), _foe(s).ac + _adjust(s), 8, mod, "Poisoned" in member.conditions)
			_apply_hit(member, s.combat, hit, log)
		"ward":
			Character.spend_slot(member)
			for ally in s.party.values():
				if "Warded" not in ally.conditions:
					ally.conditions.append("Warded")
			log.append("%s weaves a ward. Each ally halves the next hit." % member.name)
		"shimmer":
			Character.spend_slot(member)
			var damage := Rules.roll(rng, 3, 4) + 3
			s.combat.hp = maxi(0, s.combat.hp - damage)
			log.append("%s calls down a shimmer of starlight for %d damage." % [member.name, damage])
		"guard":
			s.combat.guards.append(actor)
			log.append("%s guards against the next wave." % member.name)
		"burst":
			member.focus -= 1
			var save := Rules.check(Rules.roll(rng, 1, 20), _foe(s).dex, 13)
			var damage := Rules.roll(rng, 3, 6)
			if save.success:
				damage = floori(damage * 0.5)
			s.combat.hp = maxi(0, s.combat.hp - damage)
			log.append("%s casts Sunburst for %d damage. Save %s." % [member.name, damage, save.report])
		"mend":
			member.focus -= 1
			var patient := _weakest(s.party)
			var recovered := _heal(patient, Rules.roll(rng, 1, 8) + 3)
			log.append("%s restores %d HP to %s." % [member.name, recovered, patient.name])
		"rally":
			member.focus -= 1
			# Initiative order stays stable when loading saves with sorted keys.
			for id in s.combat.order:
				if id != FOE:
					_heal(s.party[id], Rules.roll(rng, 1, 6) + 1)
			s.combat.guards.append(actor)
			log.append("%s rallies the party, restoring health and drawing the next wave." % member.name)
	if not s.combat.is_empty():
		if s.combat.hp <= 0:
			_award(s)
			log.append("The mist clears. Each ally gains 300 XP, a tonic and a tide charm.")
		else:
			_advance(s, rng, log)
	return " ".join(log)

static func _heal(member: Dictionary, points: int) -> int:
	var gained := mini(points, member.max_hp - member.hp)
	member.hp += gained
	return gained

static func _weakest(party: Dictionary) -> Dictionary:
	var ids := party.keys()
	ids.sort()
	var weakest: Dictionary = party[ids[0]]
	for id in ids:
		var p: Dictionary = party[id]
		if p.hp * weakest.max_hp < weakest.hp * p.max_hp:
			weakest = p
	return weakest

static func _order(initiative: Dictionary) -> Array:
	var order := initiative.keys()
	order.sort_custom(func(a,b):
		return a < b if initiative[a] == initiative[b] else initiative[a] > initiative[b])
	return order

static func _begin(s: Dictionary, rng: RandomNumberGenerator, log: PackedStringArray):
	var ids: Array = s.party.keys()
	ids.sort()
	var foe := _foe(s)
	var initiative := {FOE: Rules.roll(rng, 1, 20) + foe.dex}
	for id in ids:
		var p: Dictionary = s.party[id]
		var die := Rules.roll(rng, 1, 20)
		if "Poisoned" in p.conditions:
			die = mini(die, Rules.roll(rng, 1, 20))
		initiative[id] = die + Character.modifier(p.abilities, "dex")
	var hp: int = foe.hp + 6 * (ids.size() - 1)
	s.combat = {"name": foe.name, "hp": hp, "max_hp": hp,
		"at": _spawn(s), "round": 1, "order": _order(initiative),
		"index": -1, "initiative": initiative, "guards": [], "remaining": SPEED}
	var rolls := PackedStringArray()
	for id in s.combat.order:
		var who: String = s.combat.name if id == FOE else s.party[id].name
		rolls.append("%s %d" % [who, initiative[id]])
	log.append("Initiative — %s." % ", ".join(rolls))

static func _spawn(s: Dictionary) -> int:
	var used := [s.scene.keeper, s.scene.gate, s.scene.relic]
	for p in s.party.values():
		used.append(p.at)
	for tile in Grid.SIZE * Grid.SIZE:
		if tile not in used and not Grid.route(56, tile, s.scene.rocks).is_empty():
			return tile
	for tile in [s.scene.gate, s.scene.relic, s.scene.keeper]:
		if not s.party.values().any(func(p): return p.at == tile):
			return tile
	return -1

static func _advance(s: Dictionary, rng: RandomNumberGenerator, log: PackedStringArray):
	var fight: Dictionary = s.combat
	while true:
		fight.index += 1
		if fight.index == fight.order.size():
			fight.round += 1
			fight.index = 0
		var id := current(s)
		if id == FOE:
			_wave(s, rng, log)
			if s.party.values().all(func(p): return p.hp == 0):
				_end(s)
				log.append("The tide washes the party ashore. Rest before trying again.")
				return
		elif s.party[id].hp > 0:
			fight.guards.erase(id)
			fight.remaining = SPEED
			return

static func _wave(s: Dictionary, rng: RandomNumberGenerator, log: PackedStringArray):
	var guards: Array = s.combat.guards
	var id := ""
	var route := []
	# A reachable guard draws attention. Otherwise pursue the closest
	# conscious adventurer, breaking ties in initiative order.
	for target in guards + s.combat.order:
		if target == FOE or s.party[target].hp <= 0:
			continue
		var blocked: Array = s.scene.rocks.duplicate()
		var tile: int = s.party[target].at
		for p in s.party.values():
			if p.at != tile:
				blocked.append(int(p.at))
		var path := Grid.route(s.combat.at,tile,blocked)
		if path and (route.is_empty() or path.size() < route.size()):
			id = target
			route = path
			if id in guards:
				break
	var guarded := id in guards
	guards.clear()
	if route.size() < 2:
		return
	var steps := mini(4, route.size()-2)
	if steps:
		s.combat.at = route[steps]
		log.append("%s closes in on %s." % [s.combat.name, s.party[id].name])
	if route.size() > steps + 2:
		return
	var victim: Dictionary = s.party[id]
	var hit := Rules.strike(rng, 3 + _adjust(s), armor(victim), _foe(s).die, 1, guarded)
	if hit.hit and "Warded" in victim.conditions:
		hit.damage = floori(hit.damage / 2.0)
		victim.conditions.erase("Warded")
	_apply_hit(s.combat, victim, hit, log)
	if hit.damage > 0 and s.combat.name == ENCOUNTERS.fen.name and "Poisoned" not in victim.conditions:
		var save := Character.save(victim, "con", 12, rng)
		if not save.success:
			victim.conditions.append("Poisoned")
		log.append(save.report + (" · Resisted." if save.success else " · Poisoned until a long rest."))

static func _apply_hit(attacker: Dictionary, victim: Dictionary, hit: Dictionary, log: PackedStringArray):
	victim.hp = maxi(0, victim.hp - hit.damage)
	var result := "misses"
	if hit.hit:
		result = "critically hits" if hit.critical else "hits"
	var damage := " for %d damage" % hit.damage if hit.hit else ""
	log.append("%s %s %s%s (%s)." % [attacker.name, result, victim.name, damage, hit.report])

static func _award(s: Dictionary):
	s.cleared = true
	for p in s.party.values():
		p.xp += 300
		p.hit_dice += Rules.level(p.xp) - p.level
		p.level = Rules.level(p.xp)
		p.max_slots = Character.slots(p.level, p.role != "Guardian")
		p.slots = p.max_slots
		p.max_hp = STATS[p.role].hp + (p.level - 1) * STATS[p.role].gain
		p.max_focus = p.level + 1
		p.hp = p.max_hp
		p.focus = p.max_focus
		p.inventory.append(TONIC)
		p.inventory.append(CHARM)
	_end(s)

static func _end(s: Dictionary):
	for member in s.party.values():
		member.conditions.erase("Warded")
		member.hp = maxi(1, member.hp)
	s.combat = {}

static func _text(value, limit: int) -> bool:
	return value is String and value.length() <= limit and not value.strip_edges().is_empty() and "\n" not in value and "\r" not in value

static func _number(value, lower: int, upper: int) -> bool:
	# Godot decodes JSON numbers as floats.
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and lower <= value and value <= upper and int(value) == value

static func _valid_member(p, fighting: bool) -> bool:
	if not p is Dictionary or not _text(p.get("name"), 32) or not p.get("ai") is bool:
		return false
	if p.get("role") not in ROLES or not Grid.cell(p.get("at")):
		return false
	if not _text(p.get("voice"), 256) or not p.get("appearance") is String:
		return false
	if p.appearance.length() != 6 or not p.appearance.is_valid_html_color():
		return false
	if not _number(p.get("xp"), 0, 10000000):
		return false
	var level := Rules.level(p.xp)
	var stats: Dictionary = STATS[p.role]
	if not p.get("abilities") is Dictionary or p.abilities.size() != 6:
		return false
	var expected := Character.scores(stats.array, stats.boosts)
	for ability in expected:
		if p.abilities.get(ability) != expected[ability]:
			return false
	if p.get("skills") != stats.skills or p.get("saves") != stats.saves:
		return false
	var slots := Character.slots(level, p.role != "Guardian")
	if p.get("max_slots") != slots or not _number(p.get("slots"), 0, slots) or not _number(p.get("hit_dice"), 0, level):
		return false
	if not p.get("conditions") is Array or p.conditions.size() > 2:
		return false
	for status in p.conditions:
		if status not in ["Poisoned","Warded"] or p.conditions.count(status) != 1 or (status == "Warded" and not fighting):
			return false
	var max_hp: int = STATS[p.role].hp + (level - 1) * STATS[p.role].gain
	if p.get("level") != level or p.get("max_hp") != max_hp or p.get("max_focus") != level + 1:
		return false
	if not _number(p.get("hp"), 0 if fighting else 1, max_hp) or not _number(p.get("focus"), 0, level + 1):
		return false
	if not p.get("inventory") is Array or not p.get("equipment") in [[], [CHARM]]:
		return false
	if not p.inventory.all(func(item): return item in [TONIC, CHARM]):
		return false
	var wins := int(p.xp / 300)
	return p.inventory.count(CHARM) + p.equipment.size() <= wins and p.inventory.count(TONIC) <= wins + 1

static func valid(s: Dictionary) -> bool:
	if not s.get("party") is Dictionary or s.party.size() not in range(1, 5):
		return false
	if not s.get("combat") is Dictionary or not s.get("cleared") is bool:
		return false
	var fight: Dictionary = s.combat
	for id in s.party:
		if id == FOE or not _text(id, 64) or not _valid_member(s.party[id], not fight.is_empty()):
			return false
	if fight.is_empty():
		return true
	var foe := _foe(s)
	if s.cleared or fight.get("name") != foe.name or not Grid.cell(fight.get("at")):
		return false
	if not s.get("scene") is Dictionary or not s.scene.get("rocks") is Array or fight.at in s.scene.rocks:
		return false
	if not _number(fight.get("remaining"), 0, SPEED):
		return false
	if not s.scene.rocks.all(func(tile): return Grid.cell(tile)):
		return false
	for id in s.party:
		if distance(s,id) < 1:
			return false
	var max_hp: int = foe.hp + 6 * (s.party.size() - 1)
	if fight.get("max_hp") != max_hp or not _number(fight.get("hp"), 1, max_hp):
		return false
	if not _number(fight.get("round"), 1, 10000000) or not _number(fight.get("index"), 0, s.party.size()):
		return false
	if not fight.get("initiative") is Dictionary or fight.initiative.size() != s.party.size() + 1:
		return false
	for id in s.party.keys() + [FOE]:
		var bonus: int = foe.dex if id == FOE else Character.modifier(s.party[id].abilities,"dex")
		if not _number(fight.initiative.get(id), 1 + bonus, 20 + bonus):
			return false
	if fight.get("order") != _order(fight.initiative) or not fight.get("guards") is Array:
		return false
	var actor := current(s)
	if actor == FOE or s.party[actor].hp == 0:
		return false
	for id in fight.guards:
		if not s.party.has(id) or id == actor or s.party[id].hp == 0 or fight.guards.count(id) != 1:
			return false
	return true
