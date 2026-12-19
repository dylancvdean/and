extends RefCounted

const Combat = preload("res://game/combat.gd")
const Schedules = preload("res://game/schedules.gd")
const Items = preload("res://rules/items.gd")
const Rules = preload("res://rules/fifth.gd")
const Character = preload("res://rules/fifth_character.gd")
const SKILLS = Character.SKILLS
const Grid = preload("res://game/board.gd")
const FOE = "@foe"
const ECHO = "@echo"
const HEXER = "@hexer"
const BRUTE = "@brute"
const FOE_IDS = [FOE,ECHO,HEXER,BRUTE]
const ECHO_STATS = {"name":"Salt echo", "hp":6, "ac":10, "die":4, "dex":2, "range":1, "speed":5, "trait":"Skirmisher", "effect":""}
const REINFORCEMENTS = {
	HEXER: {"name":"Veil hexer","hp":9,"ac":11,"die":6,"dex":1,"str":-1,"con":0,"range":5,"speed":3,"trait":"Arcane","effect":""},
	BRUTE: {"name":"Stonebound brute","hp":14,"ac":13,"die":8,"dex":0,"str":3,"con":3,"range":1,"speed":3,"trait":"Crushing","effect":"prone"}
}
const SPEED = 6
const RANGE = {"Guardian":1, "Healer":4, "Mage":6, "Ranger":7, "Rogue":1, "Paladin":1}
const Classes = preload("res://rules/srd_classes.gd")
const ROLE_TO_SRD = {
	"Guardian": "fighter",
	"Mage": "wizard",
	"Healer": "cleric",
	"Ranger": "ranger",
	"Paladin": "paladin",
	"Rogue": "rogue"
}

const ROLES = ["Guardian", "Mage", "Healer", "Ranger", "Rogue", "Paladin"]
const STATS = {
	"Ranger": {"hp":12, "gain":8, "ac":14, "die":10, "weapon":8, "skill":"volley",
		"array":[12,15,14,8,13,10], "boosts":{"dex":2, "wis":1},
		"skills":["stealth","survival"], "saves":["str","dex"], "primary":"dex"},
	"Guardian": {"hp":13, "gain":9, "ac":16, "die":10, "weapon":10, "skill":"rally",
		"array":[15,12,14,8,13,10], "boosts":{"str":1, "con":2},
		"skills":["athletics","survival"], "saves":["str","con"], "primary":"str"},
	"Mage": {"hp":8, "gain":6, "ac":12, "die":6, "weapon":6, "skill":"burst",
		"array":[8,14,13,15,12,10], "boosts":{"int":2, "con":1},
		"skills":["arcana","investigation"], "saves":["int","wis"], "primary":"int"},
	"Healer": {"hp":10, "gain":7, "ac":14, "die":8, "weapon":8, "skill":"mend",
		"array":[12,10,14,8,15,13], "boosts":{"wis":2, "cha":1},
		"skills":["medicine","insight"], "saves":["wis","cha"], "primary":"wis"},
	"Rogue": {"hp":10, "gain":7, "ac":14, "die":8, "weapon":8, "skill":"sneak",
		"array":[10,15,12,13,14,8], "boosts":{"dex":2, "int":1},
		"skills":["stealth","sleight of hand"], "saves":["dex","int"], "primary":"dex"},
	"Paladin": {"hp":13, "gain":9, "ac":16, "die":10, "weapon":10, "skill":"smite",
		"array":[15,10,14,8,12,13], "boosts":{"str":2, "cha":1},
		"skills":["athletics","persuasion"], "saves":["wis","cha"], "primary":"str"}
}
const CONDITIONS = ["Hidden", "Invisible", "Guided", "Poisoned", "Warded", "Prone", "Blessed", "Frightened", "Disengaged", "Stabilized", "Fallen", "Sharpened"]
const COMBAT_CONDITIONS = ["Warded", "Prone", "Frightened", "Disengaged", "Stabilized", "Fallen"]
const FOE_EFFECTS = ["Prone", "Chilled", "Marked", "Burning", "Restrained"]
const PALETTE = ["5bccbf", "ed9785", "94baef", "f3cf68", "ac9af2", "afd77f"]
const BACKGROUNDS = {
	"Scout":"perception", "Diplomat":"persuasion", "Performer":"performance",
	"Historian":"history", "Courier":"acrobatics", "Naturalist":"nature"
}
const VOICES = ["profile1","profile2","profile3","profile4","profile5","profile6","profile7","profile8"]
const CHARM = "Tide charm"
const STORY_CHARM = "Ward charm"
const STORY_FOES = {
	"grove":{"court":"Barrow warg","quay":"Briar reaver","archive":"Oath-bound knight","fen":"Mire basilisk","echo":"Hollow shade"},
	"ember":{"court":"Cinder hound","quay":"Slag stalker","archive":"Rune golem","fen":"Magma wyrmling","echo":"Ember imp"},
	"frost":{"court":"Frost worg","quay":"Ice stalker","archive":"Rime knight","fen":"Glacier wyrm","echo":"Snow wraith"}
}
const TONIC = "Tonic"
const DRAUGHT = "Focus draught"
const ANTITOXIN = "Antitoxin"
const SMOKE = "Smoke vial"
const OIL = "Whetstone oil"
const PHIAL = "Starlight phial"
const SUPPLY_CATALOG = {
	TONIC:"tonic", DRAUGHT:"focus_draught", ANTITOXIN:"antitoxin", SMOKE:"smoke_vial",
	OIL:"whetstone_oil", PHIAL:"starlight_phial", "Healing draught":"healing_draught"
}
const GEAR = {"Iron brooch":"+1 AC","Heart pendant":"+2 HP","Hawk ring":"+1 attack rolls"}
const SUPPLIES = {"Field kit":[TONIC,DRAUGHT],"Medic kit":[TONIC,TONIC],"Mystic kit":[DRAUGHT,DRAUGHT]}
const Spells = preload("res://rules/srd_spells.gd")
const SPELLS = Spells.COMBAT_DESCRIPTIONS
const SPELL_TIERS = Spells.SPELL_TIERS
const SPELLBOOK = Spells.SPELLBOOK
const OFFENSIVE_SPELLS = Spells.OFFENSIVE_SPELLS
const ENCOUNTERS = {
	"court": {"name":"Mist wisp", "hp":9, "ac":12, "die":4, "dex":1, "range":1, "speed":4, "trait":"Chilling", "effect":"frighten"},
	"quay": {"name":"Brine shade", "hp":13, "ac":13, "die":6, "dex":2, "range":1, "speed":4, "trait":"Crushing", "effect":"prone"},
	"archive": {"name":"Ink revenant", "hp":15, "ac":14, "die":6, "dex":0, "range":3, "speed":3, "trait":"Arcane", "effect":""},
	"fen": {"name":"Glass eel", "hp":18, "ac":12, "die":8, "dex":3, "range":1, "speed":4, "trait":"Venomous", "effect":"poison"}
}
const DIFFICULTY = {"story":-2, "standard":0, "perilous":2}

static func _foe(s: Dictionary, id := "") -> Dictionary:
	var world = s.get("world", {})
	if not world is Dictionary:
		return ENCOUNTERS.court
	id = id if id else focus(s)
	if id == FOE and s.get("combat",{}).has("resident"):
		return s.combat.profile
	if id in REINFORCEMENTS:
		return REINFORCEMENTS[id]
	var echo := id == ECHO
	var site = world.get("id","court")
	var stats: Dictionary = ECHO_STATS if echo else ENCOUNTERS.get(site, ENCOUNTERS.court)
	if not s.has("story"):
		return stats
	var biome = s.story.get("biome") if s.story is Dictionary else null
	var names: Dictionary = STORY_FOES.get(biome,STORY_FOES.grove)
	return stats.merged({"name":names.echo if echo else names.get(site,"Hunter")},true)

static func _charm(s: Dictionary) -> String:
	return STORY_CHARM if s.has("story") else CHARM

static func _multiple(s: Dictionary) -> bool:
	return s.get("world") is Dictionary and s.world.get("id") in ["archive", "fen"]

static func _foe_hp(s: Dictionary, id: String) -> int:
	if s.get("combat",{}).has("resident"):
		return _foe(s,id).hp
	return _foe(s,id).hp + (6 if id == FOE else 2) * (local(s).size() - 1) + 3 * (_tier(s) - 1)

static func _tier(s: Dictionary) -> int:
	return int(s.get("combat",{}).get("tier",1))

static func _party_level(s: Dictionary) -> int:
	var present := local(s)
	var total := 0
	for member in present.values():
		total += int(member.level)
	return floori(float(total) / maxi(1,present.size()))

static func _foe_ac(s: Dictionary, id := "") -> int:
	return int(_foe(s,id).ac) + _adjust(s) + (_tier(s) - 1) / 3

static func _foe_bonus(s: Dictionary) -> int:
	return 3 + _adjust(s) + (_tier(s) - 1) / 2

static func local(s: Dictionary) -> Dictionary:
	var site: String = s.get("world",{}).get("id","")
	var present := {}
	for id in s.party:
		if s.party[id] is Dictionary and s.party[id].get("site",site) == site:
			present[id] = s.party[id]
	return present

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

static func _trained(role: String, background: String) -> Array:
	var skills: Array = STATS[role].skills.duplicate()
	if background in BACKGROUNDS:
		skills.append(BACKGROUNDS[background])
	return skills

static func bio_ok(text) -> bool:
	if not text is String or text.length() > 240 or "<|" in text or "|>" in text:
		return false
	for c in text:
		if c.unicode_at(0) < 32:
			return false
	return true

static func customize(member: Dictionary, background: String, bio: String, appearance: String, voice: String) -> bool:
	if member.get("role") not in ROLES or (background != "" and background not in BACKGROUNDS):
		return false
	var color := appearance.trim_prefix("#").to_lower()
	if color.length() != 6 or not color.is_valid_html_color() or voice not in VOICES or not bio_ok(bio):
		return false
	member.background = background
	member.bio = bio.strip_edges()
	member.skills = _trained(member.role,background)
	member.appearance = color
	member.voice = voice
	return true

static func prepared(member: Dictionary) -> Array:
	if member.has("build"):
		return member.build.spells
	if member.has("spells"):
		return member.spells
	return {"Mage":["shimmer","frostbite"],"Healer":["ward","renew"],"Paladin":["bless","radiance"]}.get(member.role,[])

static func prepare_spell(member: Dictionary, spell: String) -> String:
	if spell not in available_spells(member):
		return ""
	var current_list: Array = prepared(member).duplicate()
	if spell in current_list:
		return ""
	if current_list.size() >= 2:
		current_list.pop_front()
	current_list.append(spell)
	if member.has("build"):
		member.build.spells = current_list
	else:
		member.spells = current_list
	return "%s prepares %s (%s)." % [member.name, spell.capitalize(), ", ".join(current_list).capitalize()]

static func available_spells(member: Dictionary) -> Array:
	var higher := Character.higher_capacity(member.level,member.role)
	var book: Array = SPELLBOOK.get(member.role,[])
	return book.filter(func(spell): return spell not in SPELL_TIERS or higher[SPELL_TIERS[spell]-2] > 0)

static func slot_summary(member: Dictionary) -> String:
	var tiers := PackedStringArray(["1: %d/%d" % [member.slots,member.max_slots]])
	var higher := Character.higher_capacity(member.level,member.role)
	for i in higher.size():
		if higher[i] > 0:
			tiers.append("%d: %d/%d" % [i+2,Character.slot_count(member,i+2),higher[i]])
	return " · ".join(tiers)

static func build_scores(role: String, build) -> Dictionary:
	if not build is Dictionary or build.size() != 5 or not build.get("gear") in GEAR or not build.get("kit") in SUPPLIES:
		return {}
	var spells = build.get("spells")
	if not spells is Array or spells.size() != (2 if role in SPELLBOOK else 0):
		return {}
	for spell in spells:
		if spell not in SPELLS or spells.count(spell) != 1:
			return {}
	return Character.assigned(build.get("base"),build.get("dice"),STATS[role].boosts)

static func health(role: String, level: int, abilities: Dictionary, gear: String) -> int:
	var stats: Dictionary = STATS[role]
	var standard := Character.scores(stats.array,stats.boosts)
	var delta := Character.modifier(abilities,"con") - Character.modifier(standard,"con")
	return maxi(1,stats.hp+delta) + (level-1)*maxi(1,stats.gain+delta) + (2 if gear == "Heart pendant" else 0)

static func outfit(member: Dictionary, build) -> bool:
	var abilities := build_scores(member.role,build)
	if not abilities or build.spells.any(func(spell): return spell in SPELL_TIERS and spell not in available_spells(member)):
		return false
	member.build = build.duplicate(true)
	member.abilities = abilities
	member.inventory = SUPPLIES[build.kit].duplicate()
	member.equipment = [build.gear]
	member.max_hp = health(member.role,member.level,abilities,build.gear)
	member.hp = member.max_hp
	return true

static func _add_sheet(member: Dictionary):
	var stats: Dictionary = STATS[member.role]
	member.abilities = Character.scores(stats.array, stats.boosts)
	member.skills = _trained(member.role,member.get("background","") if member.get("background") is String else "")
	member.saves = stats.saves.duplicate()
	member.hit_dice = member.level
	member.max_slots = Character.slots(member.level, member.role in SPELLBOOK)
	Character.refill(member)
	member.conditions = []

static func upgrade(s: Dictionary):
	if not s.get("party") is Dictionary:
		return
	if s.get("combat") is Dictionary and s.combat and not s.combat.has("remaining"):
		s.combat.remaining = SPEED
	# A saved fight stays a single encounter, even at a newly paired site.
	if s.get("combat") is Dictionary and s.combat and not s.combat.has("id") and not s.combat.has("other"):
		s.combat.id = FOE
		s.combat.other = {}
	if s.get("combat") is Dictionary and s.combat:
		if not s.combat.has("death_saves"):
			s.combat.death_saves = {}
		if not s.combat.has("foe_effects"):
			s.combat.foe_effects = {}
		if not s.combat.has("reactions"):
			s.combat.reactions = []
		if not s.combat.has("reserves"):
			s.combat.reserves = []
		if not s.combat.has("tier"):
			s.combat.tier = 1
		for id in s.combat.death_saves if s.combat.death_saves is Dictionary else {}:
			var tally = s.combat.death_saves[id]
			if tally is Dictionary and tally.get("f") == 3 and id in s.party and s.party[id] is Dictionary and s.party[id].get("hp") == 0 and s.party[id].get("conditions") is Array and "Fallen" not in s.party[id].conditions:
				s.party[id].conditions.erase("Stabilized")
				s.party[id].conditions.append("Fallen")
	for member in s.party.values():
		if not member is Dictionary or member.get("role") not in ROLES or not _number(member.get("level"),1,Rules.LEVEL_XP.size()):
			continue
		var fields := ["abilities","skills","saves","hit_dice","max_slots","slots","conditions"]
		if not fields.any(func(key): return member.has(key)):
			_add_sheet(member)
		if not member.has("higher_slots"):
			member.higher_slots = Character.higher_capacity(member.level,member.role)

static func check(member: Dictionary, skill: String, dc: int, rng: RandomNumberGenerator, house_crits := false) -> Dictionary:
	return Character.check(member, skill, dc, rng, false, false, house_crits)

static func supply_count(s: Dictionary, id: String, label: String) -> int:
	var count: int = s.party[id].inventory.count(label)
	for iid in s.get("loadouts",{}).get(id,{}).get("inventory",[]):
		if s.items[iid].catalog_id == SUPPLY_CATALOG[label]:
			count += int(s.items[iid].qty)
	return count

static func give_supply(s: Dictionary, id: String, label: String) -> void:
	# Character drafts have no campaign item registry until they join the party.
	if id not in s.get("loadouts",{}):
		s.party[id].inventory.append(label)
		return
	var catalog: String = SUPPLY_CATALOG[label]
	var base := "%s_supply_%s" % [id,catalog]
	var iid := base
	var index := 1
	while iid in s.items:
		index += 1
		iid = "%s_%d" % [base,index]
	s.items[iid] = Items.create_instance(iid,catalog)
	s.loadouts[id].inventory.append(iid)

static func import_supplies(s: Dictionary, id: String) -> void:
	var pc: Dictionary = s.party[id]
	for label in pc.get("inventory",[]).duplicate():
		if label in SUPPLY_CATALOG:
			pc.inventory.erase(label)
			give_supply(s,id,label)

static func usable_items(s: Dictionary, id: String) -> Dictionary:
	var result := {}
	for label in s.party[id].inventory:
		if label in SUPPLY_CATALOG:
			result[label] = Items.CATALOG[SUPPLY_CATALOG[label]].use
	for iid in s.get("loadouts",{}).get(id,{}).get("inventory",[]):
		var template := Items.template(s.items[iid])
		if template.has("use"):
			result[iid] = template.use
	return result

static func _consume(s: Dictionary, id: String, op: String, preferred: String) -> Dictionary:
	var choices := usable_items(s,id)
	var key := preferred
	# The general Heal action uses the cheapest equivalent dose first.
	if key.is_empty():
		var cost := 2147483647
		for iid in choices:
			if choices[iid] != op:
				continue
			var price: int = s.get("items",{}).get(iid,{}).get("value_gp",0)
			if price < cost:
				key = iid
				cost = price
	if choices.get(key) != op:
		return {}
	if key in SUPPLY_CATALOG:
		s.party[id].inventory.erase(key)
		return Items.CATALOG[SUPPLY_CATALOG[key]]
	var item: Dictionary = s.items[key]
	var template := Items.template(item)
	item.qty -= 1
	if item.qty == 0:
		s.loadouts[id].inventory.erase(key)
		s.items.erase(key)
	return template

static func _camp(s: Dictionary) -> Dictionary:
	# Inventory and item references are shared so payment removes real supplies.
	return {"actors":s.get("loadouts",{}),"items":s.get("items",{}),
		"party_ids":local(s).keys(),"camp_supplies":s.get("camp_supplies",0)}

static func supplies(s: Dictionary) -> int:
	return Combat.supply_total(_camp(s))

static func _rest_clock(s: Dictionary, minutes: int) -> void:
	s.clock_minutes = Schedules.elapsed_minutes(s) + minutes
	s.clock_turn = int(s.get("turn",0)) + 1

static func attack_bonus(member: Dictionary) -> int:
	var mod := Character.modifier(member.abilities,STATS[member.role].primary)
	return mod + Character.proficiency(member.level) + int("Hawk ring" in member.equipment)

# Basic attacks use the main hand up close and the ranged slot at distance.
# Class abilities have their own reach and never inherit a bow's range.
static func weapon(s: Dictionary, id: String, melee := false) -> Dictionary:
	var pc: Dictionary = s.party[id]
	if id not in s.get("loadouts",{}):
		var stat: String = STATS[pc.role].primary
		return {"name":"Attack","ability":stat,"attack_bonus":attack_bonus(pc),
			"dice":[1,STATS[pc.role].weapon],"damage_bonus":Character.modifier(pc.abilities,stat),
			"range":[RANGE[pc.role],RANGE[pc.role]],"properties":[]}
	var equipment: Dictionary = s.loadouts[id].equipment
	var cls: Dictionary = Classes.CLASSES[ROLE_TO_SRD[pc.role]]
	var sheet := {"abilities":pc.abilities,"level":pc.level,"proficiencies":{"weapons":cls.weapons}}
	var slot := "ranged" if not melee and equipment.has("ranged") else "main_hand"
	var profile := Items.attack_profile({"sheet":sheet,"equipment":equipment},s.items,slot)
	profile.attack_bonus += int("Hawk ring" in pc.equipment)
	return profile

static func current_weapon(s: Dictionary, id: String) -> Dictionary:
	var adjacent: bool = not s.get("combat",{}).is_empty() and id in local(s) and _attack_gap(s,id) == 1
	return weapon(s,id,adjacent)

static func _weapon_strike(pc: Dictionary, profile: Dictionary, rng: RandomNumberGenerator, ac: int,
		disadvantage: bool, advantage := false, high := 0, extra := 0) -> Dictionary:
	var unseen: bool = "Hidden" in pc.conditions or "Invisible" in pc.conditions
	pc.conditions.erase("Hidden")
	pc.conditions.erase("Invisible")
	if pc.get("concentration") == "invisibility":
		pc.erase("concentration")
	var bless := Rules.roll(rng,1,4) if "Blessed" in pc.conditions else 0
	var sharpened := 2 if "Sharpened" in pc.conditions else 0
	var hit := Rules.strike(rng,profile.attack_bonus + high,ac,profile.dice[1],profile.damage_bonus,
		disadvantage,advantage or unseen,bless,extra + sharpened,profile.dice[0])
	hit.report += " · " + profile.name
	if unseen:
		hit.report += " · Unseen attacker"
	if bless:
		hit.report += " · +%d Bless" % bless
	if hit.hit and sharpened:
		hit.report += " · +2 Sharpened"
	return hit

static func loses_concentration(pc: Dictionary, damage: int, rng: RandomNumberGenerator) -> bool:
	var spell: String = pc.get("concentration","")
	if not spell or damage <= 0:
		return false
	if pc.hp > 0 and Character.save(pc,"con",maxi(10,damage / 2),rng).success:
		return false
	pc.conditions.erase({"guidance":"Guided","invisibility":"Invisible"}.get(spell,""))
	pc.erase("concentration")
	return true

static func armor(member: Dictionary) -> int:
	return STATS[member.role].ac + int("Iron brooch" in member.equipment) + (1 if CHARM in member.equipment or STORY_CHARM in member.equipment else 0)

static func defense(s: Dictionary, id: String) -> int:
	var pc: Dictionary = s.party[id]
	if id not in s.get("loadouts",{}):
		return armor(pc)
	var actor := {"sheet":{"abilities":pc.abilities},"equipment":s.loadouts[id].equipment}
	return Items.armor_class(actor,s.items) + armor(pc) - int(STATS[pc.role].ac)

static func current(s: Dictionary) -> String:
	return "" if s.combat.is_empty() else s.combat.order[int(s.combat.index)]

static func focus(s: Dictionary) -> String:
	return s.combat.get("id", "")

static func _record(unit: Dictionary) -> Dictionary:
	return {"id":unit.id, "name":unit.name, "hp":unit.hp, "max_hp":unit.max_hp, "at":unit.at}

static func foes(s: Dictionary) -> Array:
	var units := []
	for unit in _units(s):
		units.append(_record(unit))
	return units

static func _units(s: Dictionary) -> Array:
	var fight: Dictionary = s.combat
	if fight.is_empty():
		return []
	var units := [fight]
	if fight.get("other"):
		units.append(fight.other)
	units.append_array(fight.get("reserves",[]))
	units.sort_custom(func(a,b): return FOE_IDS.find(a.get("id",FOE)) < FOE_IDS.find(b.get("id",FOE)))
	return units

static func _unit(s: Dictionary, id: String) -> Dictionary:
	for unit in _units(s):
		if unit.get("id",FOE) == id:
			return unit
	return {}

static func _off_focus(s: Dictionary) -> Array:
	return _units(s).filter(func(unit): return unit.id != focus(s))

static func _foe_tiles(s: Dictionary, except := "") -> Array:
	return _units(s).filter(func(unit): return unit.id != except and unit.hp > 0).map(func(unit): return int(unit.at))

static func _focus_on(s: Dictionary, unit: Dictionary, keep_old: bool):
	var fight: Dictionary = s.combat
	var others := _off_focus(s)
	others.erase(unit)
	if keep_old:
		others.append(_record(fight))
	fight.merge(unit,true)
	fight.other = {} if others.is_empty() else others.pop_front()
	if fight.has("reserves") or not others.is_empty():
		fight.reserves = others

static func target(s: Dictionary, actor: String, id: String) -> bool:
	if actor not in s.party or current(s) != actor or s.party[actor].hp <= 0:
		return false
	var fight: Dictionary = s.combat
	if fight.id == id:
		return fight.hp > 0
	var unit := _unit(s,id)
	if not unit or unit.hp <= 0:
		return false
	_focus_on(s,unit,true)
	return true

static func attack_range(s: Dictionary, actor: String) -> int:
	return weapon(s,actor).range[0] if actor in s.party else 0

static func distance(s: Dictionary, actor: String) -> int:
	if not s.combat or actor not in s.party:
		return -1
	if not s.scene.has("elevation"):
		return Grid.path(s.scene,s.party[actor].at,s.combat.at).size()-1
	return _attack_gap(s,actor)

static func _attack_gap(s: Dictionary, actor: String) -> int:
	return range_to(s.scene,s.party[actor].at,s.combat.at)

static func range_to(scene: Dictionary, from: int, to: int) -> int:
	if Grid.melee_reach(scene,from,to):
		return 1
	if from == to or not Grid.line_of_sight(scene,from,to):
		return -1
	if not scene.has("elevation"):
		return Grid.path(scene,from,to).size() - 1
	return maxi(2,maxi(Grid.hex_distance(scene,from,to),ceili(absi(Grid.elevation(scene,from)-Grid.elevation(scene,to))/5.0)))

static func foe_effects(s: Dictionary, foe_id := "") -> Array:
	if not s.get("combat") is Dictionary or s.combat.is_empty():
		return []
	var id := foe_id if foe_id else focus(s)
	return s.combat.get("foe_effects", {}).get(id, [])

static func _add_foe_effect(s: Dictionary, foe_id: String, effect: String):
	var effects: Dictionary = s.combat.foe_effects
	if not effects.has(foe_id):
		effects[foe_id] = []
	if effect not in effects[foe_id]:
		effects[foe_id].append(effect)

static func _clear_foe_effect(s: Dictionary, foe_id: String, effect: String):
	var effects: Dictionary = s.combat.foe_effects
	if effects.has(foe_id):
		effects[foe_id].erase(effect)
		if effects[foe_id].is_empty():
			effects.erase(foe_id)

static func foe_trait(s: Dictionary, foe_id := "") -> String:
	return _foe(s, foe_id).get("trait", "")

static func foe_bloodied(s: Dictionary, foe_id := "") -> bool:
	if not s.get("combat") is Dictionary or s.combat.is_empty():
		return false
	var id := foe_id if foe_id else focus(s)
	var unit := _unit(s,id)
	if unit.is_empty():
		return false
	return int(unit.hp) * 2 <= int(unit.max_hp)

static func foe_intent(s: Dictionary, foe_id := "") -> Dictionary:
	if not s.get("combat") is Dictionary or s.combat.is_empty():
		return {}
	var id := foe_id if foe_id else focus(s)
	var stats := _foe(s, id)
	var bloodied := foe_bloodied(s, id)
	var title := "Strike"
	var detail := "Melee d%d+%d" % [int(stats.die), 2 if bloodied else 1]
	match stats.get("effect", ""):
		"frighten":
			title = "Chill Gaze"
			detail = "Melee · WIS DC 11 vs Fear"
		"prone":
			title = "Tidal Slam"
			detail = "Melee · STR DC 12 vs Prone"
		"poison":
			title = "Venom Fang"
			detail = "Melee · CON DC 12 vs Poison"
		_:
			if int(stats.get("range", 1)) > 1:
				title = "Arcane Bolt"
				detail = "Ranged (%d) · d%d+%d" % [int(stats.range), int(stats.die), 2 if bloodied else 1]
			elif stats.get("trait", "") == "Skirmisher":
				title = "Flanking Dart"
				detail = "Fast (%d) · d%d+%d" % [int(stats.speed), int(stats.die), 2 if bloodied else 1]
	if bloodied:
		detail += " · Bloodied +1 dmg"
	return {"title": title, "detail": detail, "bloodied": bloodied}

static func has_cover(s: Dictionary, tile: int) -> bool:
	if not s.get("scene") is Dictionary or not s.scene.get("rocks") is Array:
		return false
	for rock in s.scene.rocks:
		if Grid.neighbors(s.scene, tile).has(int(rock)):
			return true
	return false

static func flanking(s: Dictionary, actor: String, from_tile := -1, foe_id := "") -> bool:
	if not s.get("combat") is Dictionary or s.combat.is_empty() or actor not in local(s):
		return false
	var target_id := foe_id if foe_id else focus(s)
	var foe_tile := int(_unit(s,target_id).get("at", -1))
	if foe_tile < 0:
		return false
	var origin: int = int(s.party[actor].at) if from_tile < 0 else from_tile
	if not Grid.melee_reach(s.scene, origin, foe_tile):
		return false
	for id in local(s):
		if id != actor and s.party[id].hp > 0 and Grid.melee_reach(s.scene, int(s.party[id].at), foe_tile):
			return true
	return false

static func threatened_by(s: Dictionary, tile: int) -> Array:
	var threats := []
	if not s.get("combat") is Dictionary or s.combat.is_empty():
		return threats
	for unit in foes(s):
		if unit.hp > 0 and Grid.melee_reach(s.scene, tile, int(unit.at)):
			threats.append(unit)
	return threats

static func provokes_oa(s: Dictionary, actor: String, to_tile: int, from_tile := -1) -> Array:
	if not s.get("combat") is Dictionary or s.combat.is_empty() or actor not in local(s):
		return []
	if "Disengaged" in s.party[actor].conditions:
		return []
	var origin := int(s.party[actor].at) if from_tile < 0 else from_tile
	var threats := []
	for unit in threatened_by(s, origin):
		if not Grid.melee_reach(s.scene, to_tile, int(unit.at)) and _can_react(s,unit.id):
			threats.append(unit)
	return threats

static func path_opportunities(s: Dictionary, actor: String, path: Array) -> Array:
	var threats := []
	var seen := {}
	for i in range(1,path.size()):
		for unit in provokes_oa(s,actor,int(path[i]),int(path[i-1])):
			if not seen.has(unit.id):
				threats.append(unit)
				seen[unit.id] = true
	return threats

static func _can_react(s: Dictionary, id: String) -> bool:
	if id in s.combat.get("reactions",[]):
		return false
	var effects := foe_effects(s,id) if id not in s.party else s.party[id].conditions as Array
	return "Restrained" not in effects and "Prone" not in effects

static func _spend_reaction(s: Dictionary, id: String):
	if not s.combat.has("reactions"):
		s.combat.reactions = []
	s.combat.reactions.append(id)

static func _opportunity(s: Dictionary, actor: String, tile: int, rng: RandomNumberGenerator, log: PackedStringArray) -> bool:
	var member: Dictionary = s.party[actor]
	for unit in provokes_oa(s,actor,tile):
		_spend_reaction(s,unit.id)
		var hit := Rules.strike(rng,_foe_bonus(s),defense(s,actor),_foe(s,unit.id).die,1,"Chilled" in foe_effects(s,unit.id))
		log.append("Opportunity attack!")
		_hit_member(s,actor,unit,hit,log,rng)
		if member.hp <= 0:
			s.combat.remaining = 0
			return true
	return false

static func _can_stabilize(member: Dictionary, patient: Dictionary) -> bool:
	return patient.hp <= 0 and "Fallen" not in patient.conditions and (member.role == "Healer" or "Stabilized" not in patient.conditions)

static func _downed_adjacent(s: Dictionary, actor: String) -> String:
	if not s.get("combat") is Dictionary or s.combat.is_empty() or actor not in s.party:
		return ""
	var origin := int(s.party[actor].at)
	var ids: Array = local(s).keys()
	ids.sort()
	var stabilized := ""
	for id in ids:
		if id == actor or not _can_stabilize(s.party[actor],s.party[id]):
			continue
		if origin == int(s.party[id].at) or Grid.melee_reach(s.scene,origin,int(s.party[id].at)):
			if "Stabilized" not in s.party[id].conditions:
				return id
			if stabilized.is_empty():
				stabilized = id
	return stabilized

static func plan_ai_turn(s: Dictionary, actor: String) -> Dictionary:
	if s.get("combat", {}).is_empty() or current(s) != actor or actor not in s.party:
		return {"move": -1, "op": "", "say": "I'll stay close."}
	var pc: Dictionary = s.party[actor]
	var move_tile := -1
	var tiles := reachable(s, actor)
	var threatened := threatened_by(s, int(pc.at)).size() > 0
	var is_melee: bool = attack_range(s, actor) == 1
	# 1. Consider moving adjacent to a downed ally if not already adjacent
	var downed_id := ""
	var ids: Array = local(s).keys()
	ids.sort()
	for id in ids:
		if id != actor and _can_stabilize(pc,s.party[id]):
			downed_id = id
			break
	if downed_id and _downed_adjacent(s, actor).is_empty() and not threatened:
		for tile in tiles:
			if Grid.melee_reach(s.scene, tile, int(s.party[downed_id].at)) and provokes_oa(s, actor, tile).is_empty():
				move_tile = tile
				break
	# 2. Melee hero seeks flanking position without provoking OA
	if move_tile < 0 and is_melee and not flanking(s, actor) and not threatened:
		for tile in tiles:
			if flanking(s, actor, tile) and provokes_oa(s, actor, tile).is_empty():
				move_tile = tile
				break
	# 3. Ranged hero seeks half-cover tile within attack range without provoking OA
	if move_tile < 0 and not is_melee and not threatened and Grid.cover(s.scene,s.combat.at,pc.at) <= 0:
		var reach := attack_range(s, actor)
		for tile in tiles:
			var gap := range_to(s.scene, tile, int(s.combat.at))
			if gap > 1 and gap <= reach and Grid.cover(s.scene,s.combat.at,tile) > 0 and provokes_oa(s, actor, tile).is_empty():
				move_tile = tile
				break
	# Evaluate best action from the planned position (using a lightweight copy if moving)
	var sim := s
	if move_tile >= 0:
		sim = s.duplicate(true)
		sim.party[actor].at = move_tile
		sim.at = move_tile
	var choices := actions(sim, actor)
	if choices.is_empty():
		return {"move": move_tile, "op": "", "say": "Holding position."}
	var hurt_ally: bool = local(sim).values().any(func(p): return p.hp * 2 <= p.max_hp)
	var frightened_party: bool = sim.party.values().any(func(p): return "Frightened" in p.conditions)
	var healthy_foe: bool = int(sim.combat.hp) * 2 > int(sim.combat.max_hp)
	if "stabilize" in choices:
		return {"move": move_tile, "op": "stabilize", "say": "Hold on—I've got you!"}
	for spell in ["dawn_aegis","mass_mend","restoration","gravity_well","chain_lightning","ice_lance","oathshield"]:
		if spell in choices and (spell in OFFENSIVE_SPELLS or hurt_ally or spell == "oathshield"):
			return {"move": move_tile, "op": spell, "say": "%s!" % spell.capitalize()}
	if "push" in choices and Grid.fall_dice(sim.scene,sim.combat.at,_push_tile(sim,actor),true) > 0:
		return {"move": move_tile, "op": "push", "say": "Over the edge!"}
	if hurt_ally and "renew" in choices:
		return {"move": move_tile, "op": "renew", "say": "Light mend your wounds!"}
	if hurt_ally and "mend" in choices:
		return {"move": move_tile, "op": "mend", "say": "Stay on your feet—I'll mend that."}
	if "antitoxin" in choices and ("Poisoned" in pc.conditions or "Frightened" in pc.conditions):
		return {"move": move_tile, "op": "antitoxin", "say": "Clearing my head with antitoxin."}
	if "potion" in choices and pc.hp * 5 <= pc.max_hp * 2:
		return {"move": move_tile, "op": "potion", "say": "Taking a tonic before this gets worse."}
	if not is_melee and threatened:
		if "smoke" in choices:
			return {"move": move_tile, "op": "smoke", "say": "Dropping smoke—watch your flank!"}
		if "disengage" in choices:
			return {"move": move_tile, "op": "disengage", "say": "Too close—slipping back!"}
	if "bless" in choices and int(sim.combat.round) == 1:
		return {"move": move_tile, "op": "bless", "say": "Steady hands—blessing on the company."}
	if "rally" in choices and (hurt_ally or frightened_party):
		return {"move": move_tile, "op": "rally", "say": "On me! Hold the line!"}
	if "mark" in choices and healthy_foe:
		return {"move": move_tile, "op": "mark", "say": "Target marked—every shot counts now."}
	if "frostbite" in choices and healthy_foe and "Chilled" not in foe_effects(sim):
		return {"move": move_tile, "op": "frostbite", "say": "Let's chill its stride!"}
	if "ward" in choices and hurt_ally:
		return {"move": move_tile, "op": "ward", "say": "Weaving a ward—brace for the blow!"}
	if "sneak" in choices and (flanking(sim, actor) or "Prone" in foe_effects(sim) or "Restrained" in foe_effects(sim)):
		return {"move": move_tile, "op": "sneak", "say": "Found an opening—striking from the blind side!"}
	if "smite" in choices:
		return {"move": move_tile, "op": "smite", "say": "By oath and steel—smite them down!"}
	if "entangle" in choices and healthy_foe and "Restrained" not in foe_effects(sim):
		return {"move": move_tile, "op": "entangle", "say": "Pinning it down with iron-briars!"}
	if "radiance" in choices and hurt_ally:
		return {"move": move_tile, "op": "radiance", "say": "Radiant light—strike our foe and mend our own!"}
	if "firebolt" in choices and "Burning" not in foe_effects(sim):
		return {"move": move_tile, "op": "firebolt", "say": "Firebolt!"}
	if "volley" in choices:
		return {"move": move_tile, "op": "volley", "say": "Loose!"}
	if "burst" in choices:
		return {"move": move_tile, "op": "burst", "say": "Shield your eyes!"}
	if "shimmer" in choices:
		return {"move": move_tile, "op": "shimmer", "say": "Starlight never misses."}
	if "shove" in choices and flanking(sim, actor) and healthy_foe:
		return {"move": move_tile, "op": "shove", "say": "Knock it off balance!"}
	if "attack" in choices:
		var line := "Striking from the flank!" if flanking(sim, actor) else ("Taking aim from cover." if Grid.cover(sim.scene,sim.combat.at,sim.party[actor].at) > 0 else "Engaging the foe!")
		return {"move": move_tile, "op": "attack", "say": line}
	if "advance" in choices:
		return {"move": move_tile, "op": "advance", "say": "Closing the distance!"}
	return {"move": move_tile, "op": choices[0], "say": "Standing guard."}

# Allies can pass one another on the narrow causeway, but cannot share a
# destination. Living foes block every step of a movement path.
static func _path(s: Dictionary, actor: String, tile: int) -> Array:
	if not Grid.cell(tile,Grid.count(s.scene)) or not s.combat or actor not in s.party or actor != current(s):
		return []
	if s.combat.remaining <= 0 or local(s).values().any(func(p): return p.at == tile):
		return []
	var blocked := _foe_tiles(s)
	var path := Grid.path(s.scene,s.party[actor].at,tile,blocked)
	return path if Grid.path_cost(s.scene,path) <= s.combat.remaining else []

static func reachable(s: Dictionary, actor: String) -> Array:
	if not s.combat or current(s) != actor or s.combat.remaining <= 0:
		return []
	var blocked := _foe_tiles(s)
	var distances := Grid.distances(s.scene,s.party[actor].at,blocked,s.combat.remaining)
	for ally in local(s).values():
		distances.erase(int(ally.at))
	var tiles := distances.keys()
	tiles.sort()
	return tiles

static func move(s: Dictionary, actor: String, tile: int, rng: RandomNumberGenerator = null, before_cleanup := Callable()) -> Dictionary:
	var path := _path(s,actor,tile)
	if path.is_empty():
		return {}
	return _traverse(s,actor,path,rng,{},before_cleanup)

static func jump_options(s: Dictionary, actor: String) -> Dictionary:
	var member: Dictionary = s.party[actor]
	if member.hp <= 0 or (s.combat and current(s) != actor):
		return {}
	var blocked := foes(s).map(func(unit): return int(unit.at))
	for p in local(s).values():
		blocked.append(int(p.at))
	var options := {}
	var budget: int = s.combat.remaining if s.combat else -1
	for tile in Grid.count(s.scene):
		var plan := Grid.jump_plan(s.scene,member.at,tile,member.abilities.str,budget,blocked,member.get("runup",0) >= 2)
		if plan:
			options[tile] = plan
	return options

static func climb_options(s: Dictionary, actor: String) -> Array:
	var member: Dictionary = s.party[actor]
	if member.hp <= 0 or (s.combat and current(s) != actor):
		return []
	var blocked: Array = foes(s).map(func(unit): return int(unit.at))
	if s.combat:
		for p in local(s).values():
			blocked.append(int(p.at))
	var options := []
	for tile in Grid.neighbors(s.scene,member.at):
		if tile not in blocked and Grid.occupiable(s.scene,tile) and Grid.edge_kind(s.scene,member.at,tile) == "climb":
			if not s.combat or Grid.step_cost(s.scene,member.at,tile) <= s.combat.remaining:
				options.append(tile)
	return options

static func jump(s: Dictionary, actor: String, tile: int, rng: RandomNumberGenerator) -> Dictionary:
	var plan: Dictionary = jump_options(s,actor).get(tile,{})
	if plan.is_empty():
		return {}
	return _traverse(s,actor,[int(s.party[actor].at),tile],rng,plan)

static func walk(s: Dictionary, actor: String, path: Array, rng: RandomNumberGenerator) -> Dictionary:
	return _traverse(s,actor,path,rng)

static func _traverse(s: Dictionary, actor: String, path: Array, rng: RandomNumberGenerator, jump_plan := {}, before_cleanup := Callable()) -> Dictionary:
	var member: Dictionary = s.party[actor]
	var tile: int = path.back()
	var cost := int(jump_plan.cost) if jump_plan else Grid.path_cost(s.scene,path)
	var log := PackedStringArray()
	if s.combat:
		s.combat.remaining = int(s.combat.remaining) - cost
	if jump_plan:
		member.runup = 0
		if jump_plan.dc:
			var check := Character.check(member,"athletics",int(jump_plan.dc),rng)
			log.append(check.report)
			if not check.success:
				log.append("%s falls short and stays at the takeoff hex." % member.name)
				return {"path":[int(member.at)],"outcome":" ".join(log)}
	var completed := [path[0]]
	for i in range(1,path.size()):
		var dest: int = path[i]
		var source: int = path[i-1]
		if s.combat and rng and _opportunity(s,actor,dest,rng,log):
			_advance(s,rng,log,before_cleanup)
			return {"path":completed,"outcome":" ".join(log),"ended_turn":true}
		if not jump_plan:
			member.runup = _runup(s.scene,member,source,dest)
		completed.append(dest)
		member.at = dest
		s.at = dest
		var dice := Grid.fall_dice(s.scene,source,dest,not jump_plan.is_empty())
		if dice and rng:
			_fall(member,dice,rng,log,0 if s.combat else 1)
			if s.combat and "Prone" not in member.conditions:
				member.conditions.append("Prone")
			if s.combat and member.hp <= 0:
				_event(s,"combat_down",[],member,"was downed by a fall")
				s.combat.guards.erase(actor)
				_advance(s,rng,log,before_cleanup)
				return {"path":completed,"outcome":" ".join(log),"ended_turn":true}
	if jump_plan:
		log.append("%s jumps to hex %d." % [member.name,tile])
	if not s.combat:
		return {"path":completed,"outcome":" ".join(log)}
	var summary := "%s moves %d tiles. %d movement left." % [member.name, cost, s.combat.remaining]
	var cover := Grid.cover(s.scene,s.combat.at,tile)
	if cover > 0:
		summary += " Cover (+%d AC vs ranged)." % cover
	if flanking(s, actor, tile):
		summary += " Flanking position!"
	log.append(summary)
	return {"path":completed, "outcome":" ".join(log)}

static func _approach(s: Dictionary, actor: String) -> int:
	if s.scene.has("elevation") or _attack_gap(s,actor) < 0:
		var origin: int = s.party[actor].at
		var foe: int = s.combat.at
		var best := -1
		var score := 2147483647
		var original_gap := Grid.hex_distance(s.scene,origin,foe)
		for tile in reachable(s,actor):
			var range_from := range_to(s.scene,tile,foe)
			var gap := Grid.hex_distance(s.scene,tile,foe)
			var in_range := range_from > 0 and range_from <= attack_range(s,actor)
			var value := Grid.path_cost(s.scene,_path(s,actor,tile)) if in_range else 100 + gap
			if (in_range or gap < original_gap) and value < score:
				best = tile
				score = value
		return best
	# Stop at the first tile in range, or as close as this turn permits.
	var path := Grid.path(s.scene,s.party[actor].at,s.combat.at)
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
	var distances := Grid.distances(s.scene,s.combat.at)
	for tile in reachable(s,actor):
		var candidate: int = distances.get(tile,-1)
		if candidate > 0 and candidate < gap:
			gap = candidate
			best = tile
	return best

static func actions(s: Dictionary, actor: String) -> Array:
	if actor not in local(s):
		return []
	var member: Dictionary = s.party[actor]
	var ops := []
	if s.combat.is_empty():
		if not s.cleared and _spawn(s) >= 0:
			ops.append("challenge")
		if member.hp > 0 and member.hp < member.max_hp and member.hit_dice > 0 and s.get("short_rests_today",0) < Combat.MAX_SHORT_RESTS:
			ops.append("short_rest")
		if supplies(s) >= Combat.LONG_REST_COST:
			ops.append("rest")
		if _charm(s) in member.equipment:
			ops.append("unequip")
		elif _charm(s) in member.inventory:
			ops.append("equip")
	else:
		if current(s) != actor:
			return []
		var gap := _attack_gap(s,actor)
		var in_range := gap > 0 and gap <= attack_range(s,actor)
		if in_range:
			ops.append("attack")
		elif _approach(s,actor) >= 0:
			ops.append("advance")
		if gap == 1 and "Prone" not in foe_effects(s):
			ops.append("shove")
		if gap == 1 and _push_tile(s,actor) >= 0:
			ops.append("push")
		if threatened_by(s, int(member.at)).size() > 0 and "Disengaged" not in member.conditions:
			ops.append("disengage")
		if _downed_adjacent(s, actor):
			ops.append("stabilize")
		ops.append("guard")
		var wounded: bool = local(s).values().any(func(p): return p.hp < p.max_hp and "Fallen" not in p.conditions)
		var spell_range: bool = gap > 0 and gap <= RANGE[member.role]
		var usable: bool = (member.role != "Healer" or wounded) and (member.role not in ["Mage","Ranger","Rogue","Paladin"] or (spell_range if member.role == "Mage" else in_range))
		if member.focus > 0 and usable:
			ops.append(STATS[member.role].skill)
		if member.role == "Ranger" and member.focus > 0 and in_range and "Marked" not in foe_effects(s):
			ops.append("mark")
		for spell in prepared(member):
			if Character.slot_count(member,Spells.combat_tier(spell)) <= 0:
				continue
			if spell in OFFENSIVE_SPELLS and not spell_range:
				continue
			if spell == "ward" and not local(s).values().any(func(p): return "Warded" not in p.conditions):
				continue
			if spell == "bless" and not local(s).values().any(func(p): return "Blessed" not in p.conditions):
				continue
			if spell in ["renew","restoration","mass_mend","dawn_aegis"] and not wounded:
				continue
			ops.append(spell)
		ops.append("flee")
		ops.append("pass")
	var uses := usable_items(s,actor).values()
	if member.hp < member.max_hp and "potion" in uses:
		ops.append("potion")
	if member.focus < member.max_focus and "draught" in uses:
		ops.append("draught")
	if "antitoxin" in uses and ("Poisoned" in member.conditions or "Frightened" in member.conditions or member.hp < member.max_hp):
		ops.append("antitoxin")
	if not s.combat.is_empty() and "smoke" in uses and ("Warded" not in member.conditions or "Disengaged" not in member.conditions):
		ops.append("smoke")
	if "oil" in uses and "Sharpened" not in member.conditions:
		ops.append("oil")
	if not s.combat.is_empty() and "phial" in uses:
		ops.append("phial")
	return ops

# The authority calls this on its uncommitted copy. Reject before consuming RNG.
static func resolve(s: Dictionary, actor: String, op: String, rng: RandomNumberGenerator, before_cleanup := Callable(), item_id := "") -> String:
	if op not in actions(s, actor):
		return ""
	var member: Dictionary = s.party[actor]
	var supply := {}
	if op in ["potion","antitoxin","draught","oil","phial","smoke"]:
		supply = _consume(s,actor,op,item_id)
		if not supply:
			return ""
	if op == STATS[member.role].skill or op == "mark":
		member.focus -= 1
	if op in SPELLS and not Character.spend_slot(member,Spells.combat_tier(op)):
		return ""
	member.runup = 0
	var log := PackedStringArray()
	match op:
		"challenge":
			_begin(s, rng, log)
			_advance(s,rng,log,before_cleanup)
			return " ".join(log)
		"rest":
			var stores := _camp(s)
			if not Combat.spend_supplies(stores,Combat.LONG_REST_COST):
				return ""
			s.camp_supplies = stores.camp_supplies
			s.short_rests_today = 0
			_rest_clock(s,480)
			var resting := PackedStringArray()
			for p in local(s).values():
				Character.long_rest(p)
				p.focus = p.max_focus
				resting.append(p.name)
			var camp := _camp_banter(s)
			return (camp + " " if camp else "") + "After a long rest at %s, %s recover health, focus and spell slots. Eight hours pass and 40 camp supplies are spent." % [
				s.scene.get("name","the current site"),", ".join(resting)]
		"short_rest":
			_rest_clock(s,60)
			s.short_rests_today = s.get("short_rests_today",0) + 1
			var gained := Character.short_rest(member, STATS[member.role].die, rng)
			return "%s spends one Hit Die during a one-hour short rest and recovers %d HP." % [member.name, gained]
		"equip":
			member.inventory.erase(_charm(s))
			member.equipment.append(_charm(s))
			return "%s equips the %s (+1 AC)." % [member.name,_charm(s).to_lower()]
		"unequip":
			member.equipment.erase(_charm(s))
			member.inventory.append(_charm(s))
			return "%s puts the %s away." % [member.name,_charm(s).to_lower()]
		"draught":
			member.focus = mini(member.max_focus,member.focus + supply.effect.focus)
			log.append("%s drinks a draught and restores 1 focus." % member.name)
		"potion", "antitoxin":
			var cleared := []
			for bad in supply.effect.get("clear_conditions",[]):
				if bad in member.conditions:
					member.conditions.erase(bad)
					cleared.append(bad.to_lower())
			var dice: Array = supply.effect.heal_dice
			var recovered := _heal(member,Rules.roll(rng,dice[0],dice[1]) + int(supply.effect.get("heal_flat",0)))
			var cured_note := " clearing " + " and ".join(cleared) if cleared else ""
			log.append("%s uses %s%s and recovers %d HP." % [member.name,supply.name.to_lower(),cured_note,recovered])
		"smoke":
			for buff in supply.effect.conditions:
				if buff not in member.conditions:
					member.conditions.append(buff)
			log.append("%s shatters a smoke vial! Obscured (Warded & Disengaged)." % member.name)
		"oil":
			for buff in supply.effect.conditions:
				if buff not in member.conditions:
					member.conditions.append(buff)
			log.append("%s coats their arms in whetstone oil (+2 damage on attacks until a long rest)." % member.name)
		"phial":
			var dice: Array = supply.effect.damage_dice
			var splash := Rules.roll(rng,dice[0],dice[1]) + int(supply.effect.damage_flat)
			s.combat.hp = maxi(0, int(s.combat.hp) - splash)
			var msg := "%s hurls a starlight phial, searing %s for %d radiant damage" % [member.name, s.combat.name, splash]
			for unit in _off_focus(s):
				var splash2 := Rules.roll(rng,dice[0],dice[1]) + int(supply.effect.damage_flat)
				unit.hp = maxi(0, int(unit.hp) - splash2)
				msg += " and %s for %d damage" % [unit.name, splash2]
			log.append(msg + "!")
		"flee":
			_event(s,"retreat",[actor],member,"led the party in retreat")
			if before_cleanup.is_valid():
				before_cleanup.call()
			_end(s)
			return "The party retreats." if s.has("story") else "The party escapes into the mist."
		"advance":
			var step := move(s,actor,_approach(s,actor),rng,before_cleanup)
			if step.get("ended_turn",false):
				return step.outcome
			if step:
				if step.outcome:
					log.append(step.outcome)
				log.append("%s advances to tile %d." % [member.name,step.path.back()])
		"disengage":
			if "Disengaged" not in member.conditions:
				member.conditions.append("Disengaged")
			var retreat := _retreat_tile(s, actor)
			if retreat >= 0:
				log.append("%s disengages." % member.name)
				var step := move(s,actor,retreat,rng,before_cleanup)
				log.append(step.outcome)
				if step.get("ended_turn",false):
					return " ".join(log)
			else:
				log.append("%s disengages, guarding every step against opportunity attacks." % member.name)
		"shove", "push":
			var stats := _foe(s)
			var shove_dc := 10 + maxi(int(stats.dex),int(stats.get("str",stats.dex))) + _adjust(s)
			var check_res := Character.check(member, "athletics", shove_dc, rng)
			if check_res.success:
				if op == "push":
					var dest := _push_tile(s,actor)
					var dice := Grid.fall_dice(s.scene,s.combat.at,dest,true)
					s.combat.at = dest
					log.append("%s pushes %s to tile %d! (%s)" % [member.name,s.combat.name,dest,check_res.report])
					if dice:
						_event(s,"ledge_shove",[actor],s.combat,"was shoved off a ledge")
						_add_foe_effect(s,focus(s),"Prone")
						_fall(s.combat,dice,rng,log)
						if s.combat.hp == 0:
							_event(s,"fall_death",[actor],s.combat,"died from the fall")
				else:
					_add_foe_effect(s, focus(s), "Prone")
					log.append("%s shoves %s prone! (%s)" % [member.name, s.combat.name, check_res.report])
			else:
				log.append("%s tries to shove %s, who holds steady (%s)." % [member.name, s.combat.name, check_res.report])
		"stabilize":
			var downed_id := _downed_adjacent(s, actor)
			var patient: Dictionary = s.party[downed_id]
			if member.role == "Healer":
				patient.hp = 1
				patient.conditions.erase("Stabilized")
				s.combat.death_saves.erase(downed_id)
				_event(s,"aid",[actor],patient,"was steadied")
				log.append("%s steadies %s's breathing and restores 1 HP." % [member.name, patient.name])
			else:
				var med := Character.check(member, "medicine", 10, rng)
				if med.success:
					patient.conditions.append("Stabilized")
					s.combat.death_saves.erase(downed_id)
					_event(s,"aid",[actor],patient,"was stabilized")
					log.append("%s stabilizes %s, who remains unconscious but no longer rolls death saves (%s)." % [member.name, patient.name, med.report])
				else:
					log.append("%s struggles to bind %s's wounds (%s)." % [member.name, patient.name, med.report])
		"mark":
			_add_foe_effect(s, focus(s), "Marked")
			log.append("%s marks %s as prey (+1d6 damage on weapon hits)." % [member.name, s.combat.name])
		"attack":
			var profile := current_weapon(s,actor)
			var gap := _attack_gap(s, actor)
			var effects := foe_effects(s)
			var flank := flanking(s, actor)
			var adv: bool = flank or (gap == 1 and "Prone" in effects) or "Restrained" in effects
			var dis: bool = "Poisoned" in member.conditions or "Frightened" in member.conditions or "Prone" in member.conditions or (gap > 1 and "Prone" in effects)
			var cover := Grid.cover(s.scene,member.at,s.combat.at) if gap > 1 else 0
			var target_ac := _foe_ac(s) + cover
			var mark_bonus := Rules.roll(rng, 1, 6) if "Marked" in effects else 0
			var high := Grid.high_ground(s.scene,member.at,s.combat.at) if gap > 1 else 0
			var hit := _weapon_strike(member,profile,rng,target_ac,dis,adv,high,mark_bonus)
			var notes := PackedStringArray()
			if high:
				notes.append("High ground +%d" % high)
			if flank:
				notes.append("Flanking")
			if "Prone" in effects and gap == 1:
				notes.append("Prone target")
			if cover:
				notes.append("Cover +%d AC" % cover)
			if hit.hit and mark_bonus:
				notes.append("+%d Mark" % mark_bonus)
			if notes.size():
				hit.report += " · " + ", ".join(notes)
			_apply_hit(member, s.combat, hit, log)
			if member.level >= 5 and member.role in ["Guardian","Paladin","Ranger"] and s.combat.hp > 0:
				mark_bonus = Rules.roll(rng,1,6) if "Marked" in effects else 0
				var followup := _weapon_strike(member,profile,rng,target_ac,dis,adv,high,mark_bonus)
				followup.report += " · Extra Attack"
				_apply_hit(member,s.combat,followup,log)
		"ice_lance", "chain_lightning", "gravity_well", "restoration", "mass_mend", "dawn_aegis", "oathshield":
			_cast_higher(s,actor,op,rng,log)
		"renew":
			var patient_id := _weakest_id(local(s))
			var patient: Dictionary = s.party[patient_id]
			var recovered := _heal(patient, Rules.roll(rng,2,8)+2)
			_clear_dying(s, patient_id)
			log.append("%s renews %s for %d HP." % [member.name,patient.name,recovered])
		"bless":
			for ally in local(s).values():
				if ally.hp > 0 and "Blessed" not in ally.conditions:
					ally.conditions.append("Blessed")
			log.append("%s invokes a blessing. Allies add 1d4 to attacks and saving throws." % member.name)
		"frostbite":
			var save := _spell_save(s,member,op,s.combat,rng)
			var damage := Rules.roll(rng, 2, 6)
			if save.success:
				damage = floori(damage * 0.5)
				log.append("%s casts Frostbite on %s for %d cold damage (resisted chill · %s)." % [member.name, s.combat.name, damage, save.report])
			else:
				_add_foe_effect(s, focus(s), "Chilled")
				log.append("%s freezes %s with Frostbite for %d cold damage! Chilled (disadvantage on next attack · %s)." % [member.name, s.combat.name, damage, save.report])
			s.combat.hp = maxi(0, s.combat.hp - damage)
		"firebolt":
			var damage := Rules.roll(rng, 2, 10)
			s.combat.hp = maxi(0, s.combat.hp - damage)
			_add_foe_effect(s, focus(s), "Burning")
			log.append("%s hurls a Firebolt at %s for %d fire damage! Target is Burning (1d4/turn)." % [member.name, s.combat.name, damage])
		"entangle":
			var save := _spell_save(s,member,op,s.combat,rng)
			if save.success:
				log.append("%s conjures grasping roots, but %s breaks free (%s)." % [member.name, s.combat.name, save.report])
			else:
				_add_foe_effect(s, focus(s), "Restrained")
				log.append("%s entangles %s in iron-briars! Restrained (speed 0, attacks gain advantage · %s)." % [member.name, s.combat.name, save.report])
		"radiance":
			var dmg := Rules.roll(rng, 2, 6)
			s.combat.hp = maxi(0, s.combat.hp - dmg)
			var patient_id := _weakest_id(local(s))
			var patient: Dictionary = s.party[patient_id]
			var healed := _heal(patient, Rules.roll(rng, 1, 6))
			_clear_dying(s, patient_id)
			log.append("%s calls down Guiding Radiance on %s for %d radiant damage and mends %s for %d HP." % [member.name, s.combat.name, dmg, patient.name, healed])
		"sneak":
			var profile := current_weapon(s,actor)
			var effects := foe_effects(s)
			var adv: bool = flanking(s, actor) or "Prone" in effects or "Restrained" in effects
			var high := Grid.high_ground(s.scene,member.at,s.combat.at) if _attack_gap(s,actor) > 1 else 0
			var sneak_dice := maxi(2,ceili(member.level / 2.0))
			var cover := Grid.cover(s.scene,member.at,s.combat.at) if _attack_gap(s,actor) > 1 else 0
			var hit := _weapon_strike(member,profile,rng,_foe_ac(s)+cover,"Poisoned" in member.conditions,adv,high,Rules.roll(rng,sneak_dice,6))
			hit.report += " · Sneak Attack (+%dd6)" % sneak_dice
			_apply_hit(member, s.combat, hit, log)
		"smite":
			var mod := Character.modifier(member.abilities, "str")
			var sharp := 2 if "Sharpened" in member.conditions else 0
			var dmg := maxi(1, Rules.roll(rng, 2, 8) + mod + sharp)
			s.combat.hp = maxi(0, s.combat.hp - dmg)
			member.conditions.erase("Frightened")
			if "Blessed" not in member.conditions:
				member.conditions.append("Blessed")
			log.append("%s strikes %s with Divine Smite for %d radiant damage and stands Blessed!" % [member.name, s.combat.name, dmg])
		"volley":
			var mark_bonus := Rules.roll(rng, 1, 6) if "Marked" in foe_effects(s) else 0
			var damage := maxi(1,Rules.roll(rng,2,6)+Character.modifier(member.abilities,"dex")+mark_bonus)
			s.combat.hp = maxi(0,s.combat.hp-damage)
			var note := " (+%d Mark)" % mark_bonus if mark_bonus else ""
			log.append("%s strikes %s with a volley for %d damage%s." % [member.name,s.combat.name,damage,note])
		"ward":
			for ally in local(s).values():
				if "Warded" not in ally.conditions:
					ally.conditions.append("Warded")
			log.append("%s weaves a ward. Each ally halves the next hit." % member.name)
		"shimmer":
			var damage := Rules.roll(rng, 3, 4) + 3
			s.combat.hp = maxi(0, s.combat.hp - damage)
			log.append("%s calls down starlight on %s for %d damage." % [member.name, s.combat.name, damage])
		"guard":
			s.combat.guards.append(actor)
			log.append("%s guards against the next attack." % member.name)
		"pass":
			log.append("%s passes without guarding." % member.name)
		"burst":
			var save := _spell_save(s,member,op,s.combat,rng)
			var damage := Rules.roll(rng, 3, 6)
			if save.success:
				damage = floori(damage * 0.5)
			s.combat.hp = maxi(0, s.combat.hp - damage)
			var burst_log := "%s casts Sunburst on %s for %d damage. Save %s." % [member.name, s.combat.name, damage, save.report]
			for unit in _off_focus(s):
				var gap := range_to(s.scene,member.at,unit.at)
				if gap < 1 or gap > RANGE[s.party[actor].role]:
					continue
				var save2 := _spell_save(s,member,op,unit,rng)
				var dmg2 := Rules.roll(rng, 3, 6)
				if save2.success:
					dmg2 = floori(dmg2 * 0.5)
				unit.hp = maxi(0, int(unit.hp) - dmg2)
				burst_log += " %s is caught in the glare for %d damage (%s)." % [unit.name, dmg2, save2.report]
			log.append(burst_log)
		"mend":
			var patient_id := _weakest_id(local(s))
			var patient: Dictionary = s.party[patient_id]
			var recovered := _heal(patient, Rules.roll(rng, 1, 8) + 3)
			_clear_dying(s, patient_id)
			log.append("%s restores %d HP to %s." % [member.name, recovered, patient.name])
		"rally":
			# Initiative order stays stable when loading saves with sorted keys.
			for id in s.combat.order:
				if id in s.party:
					_heal(s.party[id], Rules.roll(rng, 1, 6) + 1)
					s.party[id].conditions.erase("Frightened")
					_clear_dying(s, id)
			s.combat.guards.append(actor)
			log.append("%s rallies the party, restoring health, steeling nerves and drawing the next attack." % member.name)
	if s.combat and current(s) == actor and not _remove_defeated(s,log,before_cleanup):
		_advance(s,rng,log,before_cleanup)
	return " ".join(log)

static func _remove_defeated(s: Dictionary, log: PackedStringArray, before_cleanup := Callable()) -> bool:
	var fight: Dictionary = s.combat
	var actor := current(s)
	if fight.has("resident") and (fight.hp <= 0 or fight.get("fled",false)):
		log.append("%s yields. The confrontation ends." % fight.name)
		_end(s)
		return true
	for unit in _units(s):
		if unit.hp > 0 and not unit.get("fled",false):
			continue
		var id: String = unit.id
		if not unit.get("fled",false) and not s.get("combat_facts",[]).any(func(f): return f.get("foe") == id and f.kind in ["combat_kill","fall_death"]):
			_event(s,"combat_kill",[actor] if actor in s.party else [],unit,"was killed in combat")
		if not unit.get("fled",false):
			log.append("%s fades from sight." % unit.name)
		if fight.order.find(id) <= fight.index:
			fight.index -= 1
		fight.order.erase(id)
		fight.initiative.erase(id)
		fight.foe_effects.erase(id)
		fight.get("reactions",[]).erase(id)
		if id != focus(s):
			if fight.other == unit:
				var reserves: Array = fight.get("reserves",[])
				fight.other = {} if reserves.is_empty() else reserves.pop_front()
			else:
				fight.reserves.erase(unit)
	if fight.hp <= 0 or fight.get("fled",false):
		var survivors := _off_focus(s)
		if survivors.is_empty():
			_event(s,"victory",[actor] if actor in s.party else [],fight,"was driven off; the threat is broken" if fight.get("fled",false) else "was defeated; the threat is broken")
			if before_cleanup.is_valid():
				before_cleanup.call()
			_award(s)
			log.append("Each ally gains 300 XP, a tonic and a %s." % _charm(s).to_lower())
			return true
		fight.erase("fled")
		_focus_on(s,survivors[0],false)
	return false

static func _event(s: Dictionary, kind: String, actors: Array, subject: Dictionary, outcome: String):
	if not s.has("chronicle") or s.combat.has("resident"):
		return
	if not s.has("combat_facts"):
		s.combat_facts = []
	var witnesses := local(s).keys().filter(func(id): return s.party[id].hp > 0)
	s.combat_facts.append({"kind":kind,"actors":actors,"foe":subject.get("id",""),"witnesses":witnesses,
		"item":subject.name,"text":"%s %s at hex %d." % [subject.name,outcome,subject.at]})

static func _spell_save(s: Dictionary, caster: Dictionary, spell: String, unit: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var ability: String = Spells.SAVES[spell]
	var dc := 8 + Character.proficiency(caster.level) + Character.modifier(caster.abilities,STATS[caster.role].primary)
	var cover := maxi(0,Grid.cover(s.scene,caster.at,unit.at)) if ability == "dex" else 0
	var stats := _foe(s,unit.id)
	return Rules.check(Rules.roll(rng,1,20),int(stats.get(ability,0))+cover,dc)

static func _cast_higher(s: Dictionary, actor: String, spell: String, rng: RandomNumberGenerator, log: PackedStringArray):
	var caster: Dictionary = s.party[actor]
	var tier: int = SPELL_TIERS[spell]
	log.append("%s casts %s (level %d)." % [caster.name,spell.capitalize(),tier])
	if spell in OFFENSIVE_SPELLS:
		var targets := [s.combat] + _off_focus(s)
		var affected := 0
		for unit in targets:
			var gap := range_to(s.scene,caster.at,unit.at)
			if gap <= 0 or gap > RANGE[s.party[actor].role]:
				continue
			var save := _spell_save(s,caster,spell,unit,rng)
			var damage := Rules.roll(rng,tier+2,6)
			if save.success:
				damage /= 2
			elif spell in ["ice_lance","gravity_well"]:
				_add_foe_effect(s,unit.id,"Chilled" if spell == "ice_lance" else "Prone")
			unit.hp = maxi(0,int(unit.hp)-damage)
			log.append("%s takes %d damage (%s)." % [unit.name,damage,save.report])
			affected += 1
			if spell == "ice_lance" or (spell == "chain_lightning" and affected == 3):
				break
		return
	var ids: Array = [_weakest_id(local(s))] if spell == "restoration" else s.combat.order
	for id in ids:
		if id not in s.party or "Fallen" in s.party[id].conditions:
			continue
		var ally: Dictionary = s.party[id]
		if spell == "oathshield" and ally.hp <= 0:
			continue
		if spell != "oathshield":
			var restored := _heal(ally,Rules.roll(rng,2 if spell == "mass_mend" else 3,8)+4)
			_clear_dying(s,id)
			log.append("%s regains %d HP." % [ally.name,restored])
		if spell == "restoration":
			ally.conditions.erase("Poisoned")
			ally.conditions.erase("Frightened")
		if spell in ["oathshield","dawn_aegis"] and "Warded" not in ally.conditions:
			ally.conditions.append("Warded")
		if spell == "oathshield" and "Blessed" not in ally.conditions:
			ally.conditions.append("Blessed")

static func _push_tile(s: Dictionary, actor: String) -> int:
	var origin: int = s.party[actor].at
	var from: int = s.combat.at
	var square := Grid.point(from,s.scene)
	var dest := Grid.find(s.scene,Grid._uncube(2.0*Grid._cube(square)-Grid._cube(Grid.point(origin,s.scene))))
	if not Grid.occupiable(s.scene,dest) or dest not in Grid.neighbors(s.scene,from) or Grid.elevation(s.scene,dest) > Grid.elevation(s.scene,from):
		return -1
	if not Grid.geometry(s.scene).allows_room_edge(from,dest,s.scene.get("rooms",[])):
		return -1
	if dest in _foe_tiles(s) or local(s).values().any(func(p): return p.at == dest):
		return -1
	return dest

static func _fall(unit: Dictionary, dice: int, rng: RandomNumberGenerator, log: PackedStringArray, minimum := 0):
	var damage := Rules.roll(rng,dice,6)
	var previous: int = unit.hp
	unit.hp = maxi(minimum,int(unit.hp)-damage)
	log.append("%s falls (%dd6, %d damage)." % [unit.name,dice,previous - unit.hp])
	if loses_concentration(unit,previous - unit.hp,rng):
		log.append("%s loses concentration." % unit.name)

static func _retreat_tile(s: Dictionary, actor: String) -> int:
	var threats := threatened_by(s, int(s.party[actor].at))
	if threats.is_empty():
		return -1
	var foe_tile := int(threats[0].at)
	var foe_dists := Grid.distances(s.scene, foe_tile)
	var best := -1
	var best_gap := 1
	var blocked := _foe_tiles(s)
	var nearby := Grid.distances(s.scene, int(s.party[actor].at), blocked, mini(2, int(s.combat.remaining)))
	var tiles := nearby.keys()
	tiles.sort()
	for tile in tiles:
		if tile == int(s.party[actor].at) or local(s).values().any(func(p): return p.at == tile):
			continue
		var gap: int = foe_dists.get(tile, 0)
		if gap > best_gap:
			best_gap = gap
			best = tile
	return best

static func _clear_dying(s: Dictionary, id: String):
	if s.party[id].hp > 0:
		s.party[id].conditions.erase("Stabilized")
		if s.get("combat") is Dictionary and s.combat.has("death_saves"):
			s.combat.death_saves.erase(id)

static func _weakest_id(party: Dictionary) -> String:
	var ids := party.keys().filter(func(id): return "Fallen" not in party[id].conditions)
	ids.sort()
	var weakest_id: String = ids[0]
	var weakest: Dictionary = party[weakest_id]
	for id in ids:
		var p: Dictionary = party[id]
		if p.hp * weakest.max_hp < weakest.hp * p.max_hp:
			weakest = p
			weakest_id = id
	return weakest_id

static func _camp_banter(s: Dictionary) -> String:
	var ids: Array = local(s).keys()
	ids.sort()
	if ids.size() < 2:
		return ""
	var a: Dictionary = s.party[ids[0]]
	var b: Dictionary = s.party[ids[1]]
	var site_name: String = s.get("scene", {}).get("name", "the road")
	var beats := [
		"By the watch-fire near %s, %s whets steel while %s keeps an eye on the dark." % [site_name, a.name, b.name],
		"%s shares dried rations over the embers while %s sketches the paths ahead of %s." % [a.name, b.name, site_name],
		"Under a low moon at %s, %s takes the first watch so %s can sleep undisturbed." % [site_name, a.name, b.name]
	]
	return beats[int(s.get("turn", 0)) % beats.size()]

static func _heal(member: Dictionary, points: int) -> int:
	if "Fallen" in member.conditions:
		return 0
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

static func resident_profile(s: Dictionary, id: String, who: String) -> Dictionary:
	var body: Dictionary = s.bodies[id]
	var stats: Dictionary = STATS[body.role]
	var abilities := Character.scores(stats.array,stats.boosts)
	return {"name":who,"hp":body.max_hp,"ac":stats.ac,"die":stats.weapon,
		"dex":Character.modifier(abilities,"dex"),"str":Character.modifier(abilities,"str"),
		"con":Character.modifier(abilities,"con"),"range":RANGE[body.role],
		"speed":SPEED,"trait":body.role,"effect":""}

static func confront(s: Dictionary, npc: Dictionary, rng: RandomNumberGenerator) -> String:
	if s.combat or s.has("blocked_site") or npc.id not in s.bodies:
		return ""
	var tile: int = npc.at
	if local(s).values().any(func(pc): return pc.at == tile):
		tile = -1
		for near in Grid.neighbors(s.scene,npc.at):
			if Grid.occupiable(s.scene,near) and not local(s).values().any(func(pc): return pc.at == near):
				tile = near
				break
	if tile < 0:
		return ""
	var log := PackedStringArray(["%s confronts the company." % npc.name])
	s.combat = {"resident":npc.id,"profile":resident_profile(s,npc.id,npc.name)}
	_begin(s,rng,log,npc.id,tile)
	_advance(s,rng,log)
	return " ".join(log)

static func _begin(s: Dictionary, rng: RandomNumberGenerator, log: PackedStringArray, resident := "", tile_override := -1):
	var ids: Array = local(s).keys()
	ids.sort()
	var foe := _foe(s,FOE)
	var initiative := {FOE: Rules.roll(rng, 1, 20) + foe.dex}
	for id in ids:
		var p: Dictionary = s.party[id]
		var die := Rules.roll(rng, 1, 20)
		if "Poisoned" in p.conditions:
			die = mini(die, Rules.roll(rng, 1, 20))
		initiative[id] = die + Character.modifier(p.abilities, "dex")
	var spawn := tile_override if resident else _spawn(s)
	var roster := []
	if _multiple(s):
		roster.append(ECHO)
	var tier := _party_level(s)
	if tier >= 3 and _multiple(s):
		roster.append(HEXER)
	if tier >= 5:
		if roster.is_empty():
			roster.append_array([HEXER,BRUTE])
		else:
			roster.append(BRUTE)
	s.combat = {"id":FOE, "name": foe.name, "other":{}, "reserves":[], "tier":tier,
		"at": spawn, "round": 1, "index": -1, "guards": [], "remaining": SPEED,
		"death_saves": {}, "foe_effects": {}, "reactions":[]}
	if resident:
		roster.clear()
		s.combat.resident = resident
		s.combat.profile = foe
	s.combat.max_hp = _foe_hp(s,FOE)
	s.combat.hp = s.bodies[resident].hp if resident else s.combat.max_hp
	var used := [spawn]
	for id in roster:
		var tile := _spawn(s,used)
		if tile >= 0:
			used.append(tile)
			var health := _foe_hp(s,id)
			var stats := _foe(s,id)
			var unit := {"id":id, "name":stats.name, "hp":health, "max_hp":health, "at":tile}
			if s.combat.other:
				s.combat.reserves.append(unit)
			else:
				s.combat.other = unit
			initiative[id] = Rules.roll(rng,1,20) + stats.dex
	s.combat.order = _order(initiative)
	s.combat.initiative = initiative
	var rolls := PackedStringArray()
	for id in s.combat.order:
		var who: String = s.party[id].name if id in s.party else _foe(s,id).name
		rolls.append("%s %d" % [who, initiative[id]])
	log.append("Initiative — %s." % ", ".join(rolls))

static func _spawn(s: Dictionary, reserved: Array = []) -> int:
	var used := [s.scene.keeper, s.scene.gate, s.scene.relic] + reserved
	for p in local(s).values():
		used.append(p.at)
	if s.scene.has("shape"):
		# Start close enough to engage even when the party has explored a
		# distant branch. Reverse candidate order to spread paired encounters.
		var distances := Grid.distances(s.scene,s.get("at",56))
		var tiles := distances.keys()
		tiles.sort()
		if reserved.size() % 2:
			tiles.reverse()
		var candidate := -1
		var cost := 9999
		for tile in tiles:
			if tile in used:
				continue
			var distance_cost := absi(distances[tile]-7)
			if distance_cost < cost:
				candidate = tile
				cost = distance_cost
		if candidate != -1:
			return candidate
	for i in Grid.SIZE * Grid.SIZE:
		var tile := i if reserved.size() % 2 == 0 else i + Grid.SIZE - 1 - 2 * (i % Grid.SIZE)
		if tile not in used and not Grid.path(s.scene,56,tile).is_empty():
			return tile
	for tile in [s.scene.gate, s.scene.relic, s.scene.keeper]:
		if tile not in reserved and not local(s).values().any(func(p): return p.at == tile):
			return tile
	return -1

static func _advance(s: Dictionary, rng: RandomNumberGenerator, log: PackedStringArray, before_cleanup := Callable()):
	var fight: Dictionary = s.combat
	while true:
		fight.index += 1
		if fight.index == fight.order.size():
			fight.round += 1
			fight.index = 0
		var id := current(s)
		fight.get("reactions",[]).erase(id)
		if id not in s.party:
			_wave(s, id, rng, log)
			if _remove_defeated(s,log,before_cleanup):
				return
			if local(s).values().all(func(p): return p.hp == 0):
				_end(s)
				log.append("The party falls back to safety. Rest before trying again.")
				return
		elif s.party[id].hp <= 0:
			var downed: Dictionary = s.party[id]
			var tally: Dictionary = fight.death_saves.get(id, {"s":0, "f":0})
			if "Stabilized" not in downed.conditions and int(tally.f) < 3:
				var ds := Rules.death_save(rng)
				if ds.revive:
					downed.hp = 1
					fight.death_saves.erase(id)
					log.append("%s: %s Regains 1 HP!" % [downed.name, ds.report])
					fight.guards.erase(id)
					downed.conditions.erase("Disengaged")
					fight.remaining = SPEED
					return
				tally = {"s": mini(3, int(tally.s) + ds.success), "f": mini(3, int(tally.f) + ds.fail)}
				fight.death_saves[id] = tally
				var status_note := ""
				if tally.s >= 3:
					downed.conditions.append("Stabilized")
					status_note = " Stabilized."
				elif tally.f >= 3:
					downed.conditions.append("Fallen")
					_event(s,"combat_fallen",[],downed,"fell in combat")
					status_note = " Fallen; cannot be healed during this encounter."
				log.append("%s: %s (%d/3 ✓, %d/3 ✕)%s" % [downed.name, ds.report, tally.s, tally.f, status_note])
		else:
			var active: Dictionary = s.party[id]
			active.runup = 0
			fight.guards.erase(id)
			active.conditions.erase("Disengaged")
			fight.remaining = SPEED
			if "Prone" in active.conditions:
				active.conditions.erase("Prone")
				fight.remaining = maxi(0, SPEED - 3)
				log.append("%s rises from prone (%d movement left)." % [active.name, fight.remaining])
			if "Frightened" in active.conditions:
				var calm := Character.save(active, "wis", 11, rng)
				if calm.success:
					active.conditions.erase("Frightened")
					log.append("%s shakes off fear (%s)." % [active.name, calm.report])
			for unit in _off_focus(s):
				var gap := range_to(s.scene,active.at,unit.at)
				var primary := _attack_gap(s,id)
				if gap > 0 and (primary < 0 or gap < primary):
					target(s,id,unit.id)
			return

static func _wave(s: Dictionary, foe_id: String, rng: RandomNumberGenerator, log: PackedStringArray):
	var unit := _unit(s,foe_id)
	var foe_stats := _foe(s, foe_id)
	var foe_range: int = int(foe_stats.get("range", 1))
	var full_speed: int = int(foe_stats.get("speed", 4))
	var foe_speed := full_speed
	if "Burning" in foe_effects(s, foe_id):
		var burn := Rules.roll(rng, 1, 4)
		unit.hp = maxi(0, int(unit.hp) - burn)
		_clear_foe_effect(s, foe_id, "Burning")
		log.append("%s takes %d fire damage from burning embers." % [unit.name, burn])
		if int(unit.hp) <= 0:
			return
	if "Restrained" in foe_effects(s, foe_id):
		_clear_foe_effect(s, foe_id, "Restrained")
		foe_speed = 0
		log.append("%s struggles free of the entangling briars (cannot move this turn)." % unit.name)
	if "Prone" in foe_effects(s, foe_id):
		_clear_foe_effect(s, foe_id, "Prone")
		foe_speed = maxi(1, foe_speed - 2)
		log.append("%s scrambles back up from prone." % unit.name)
	if foe_speed > 0 and int(unit.hp) * 4 <= int(unit.max_hp) and unit.at in s.get("combat_exits",[]):
		var threatened := local(s).values().any(func(pc): return pc.hp > 0 and Grid.melee_reach(s.scene,pc.at,unit.at))
		if not threatened:
			unit.fled = true
			_event(s,"foe_fled",[],unit,"fled through an exit")
			log.append("%s flees through the exit." % unit.name)
			return
	var guards: Array = s.combat.guards
	var id := ""
	var route := []
	var best_cost := 2147483647
	var elevated: bool = s.scene.has("elevation")
	var blocked: Array = local(s).values().map(func(p): return int(p.at))
	blocked.append_array(_foe_tiles(s,foe_id))
	var previous := {}
	var distances := {}
	if elevated:
		distances = Grid.geometry(s.scene).flood(unit.at,s.scene.rocks + blocked,s.scene.get("rooms",[]),
			-1,-1,previous,func(a,b):
				var weight := Grid.step_cost(s.scene,a,b)
				return weight if weight <= full_speed else -1)
	# A reachable guard draws attention. Otherwise pursue the closest
	# conscious adventurer, breaking ties in initiative order.
	for target in guards + s.combat.order:
		if target not in s.party or s.party[target].hp <= 0:
			continue
		var tile: int = s.party[target].at
		var path := []
		var cost := 2147483647
		if elevated:
			var goal := -1
			for cell in distances:
				if distances[cell] >= cost:
					continue
				var reach := range_to(s.scene,cell,tile)
				if reach > 0 and reach <= foe_range:
					goal = cell
					cost = distances[cell]
			if goal >= 0:
				path = [goal]
				while goal != int(unit.at):
					goal = previous[goal]
					path.push_front(goal)
		else:
			path = Grid.path(s.scene,unit.at,tile,blocked.filter(func(cell): return cell != tile))
			if path:
				cost = Grid.path_cost(s.scene,path)
			if foe_range > 1:
				var shot := range_to(s.scene,unit.at,tile)
				if shot > 0 and shot <= foe_range:
					cost = 0
		if cost < best_cost:
			id = target
			route = path
			best_cost = cost
			if id in guards:
				break
	var guarded := id in guards
	guards.erase(id)
	if id.is_empty():
		return
	var dest: int = s.party[id].at
	var dist := range_to(s.scene,unit.at,dest)
	var steps := 0
	while steps < route.size()-(1 if elevated else 2) and (dist < 0 or dist > foe_range):
		var weight := Grid.step_cost(s.scene,route[steps],route[steps+1])
		if weight > foe_speed:
			break
		foe_speed -= weight
		if _ally_opportunity(s,unit,int(route[steps+1]),rng,log):
			return
		steps += 1
		unit.at = route[steps]
		dist = range_to(s.scene,route[steps],dest)
		var dice := Grid.fall_dice(s.scene,route[steps-1],route[steps])
		if dice:
			_fall(unit,dice,rng,log)
			if unit.hp == 0:
				_event(s,"fall_death",[],unit,"died from the fall")
				return
			_add_foe_effect(s,foe_id,"Prone")
			break
	if steps:
		unit.at = route[steps]
		log.append("%s closes in on %s." % [unit.name, s.party[id].name])
	if dist < 0 or dist > foe_range:
		return
	var victim: Dictionary = s.party[id]
	var chilled := "Chilled" in foe_effects(s, foe_id)
	if chilled:
		_clear_foe_effect(s, foe_id, "Chilled")
	var adv: bool = dist == 1 and "Prone" in victim.conditions
	var dis: bool = guarded or chilled
	var cover := Grid.cover(s.scene,unit.at,victim.at) if dist > 1 else 0
	var target_ac := defense(s,id) + cover
	var bonus_dmg := 2 if foe_bloodied(s, foe_id) else 1
	var high := Grid.high_ground(s.scene,unit.at,victim.at) if foe_range > 1 else 0
	var hit := Rules.strike(rng, _foe_bonus(s) + high, target_ac, foe_stats.die, bonus_dmg, dis, adv)
	if foe_bloodied(s, foe_id):
		hit.report += " · Bloodied +1 dmg"
	if cover:
		hit.report += " · Cover +%d AC" % cover
	_hit_member(s,id,unit,hit,log,rng)
	if hit.damage > 0 and victim.hp > 0:
		match foe_stats.get("effect", ""):
			"poison":
				if "Poisoned" not in victim.conditions:
					var save := Character.save(victim, "con", 12, rng)
					if not save.success:
						victim.conditions.append("Poisoned")
					log.append(save.report + (" · Resisted." if save.success else " · Poisoned until a long rest."))
			"prone":
				if "Prone" not in victim.conditions:
					var save := Character.save(victim, "str", 12, rng)
					if not save.success:
						victim.conditions.append("Prone")
					log.append(save.report + (" · Kept footing." if save.success else " · Knocked prone!"))
			"frighten":
				if "Frightened" not in victim.conditions:
					var save := Character.save(victim, "wis", 11, rng)
					if not save.success:
						victim.conditions.append("Frightened")
					log.append(save.report + (" · Stood firm." if save.success else " · Frightened!"))

static func _ally_opportunity(s: Dictionary, unit: Dictionary, tile: int, rng: RandomNumberGenerator, log: PackedStringArray) -> bool:
	for id in s.combat.order:
		if id not in s.party or s.party[id].hp <= 0 or not _can_react(s,id):
			continue
		var member: Dictionary = s.party[id]
		if not Grid.melee_reach(s.scene,member.at,unit.at) or Grid.melee_reach(s.scene,member.at,tile):
			continue
		_spend_reaction(s,id)
		var profile := weapon(s,id,true)
		var hit := _weapon_strike(member,profile,rng,_foe_ac(s,unit.id),
			"Poisoned" in member.conditions or "Frightened" in member.conditions)
		log.append("Opportunity attack!")
		_apply_hit(member,unit,hit,log)
		if unit.hp == 0:
			_event(s,"combat_kill",[id],unit,"was killed by an opportunity attack")
			return true
	return false

static func _hit_member(s: Dictionary, id: String, unit: Dictionary, hit: Dictionary, log: PackedStringArray, rng: RandomNumberGenerator):
	var victim: Dictionary = s.party[id]
	if hit.damage > 0 and victim.hp > 0:
		for ally_id in s.combat.order:
			if ally_id == id or ally_id not in s.party:
				continue
			var ally: Dictionary = s.party[ally_id]
			if ally.role != "Guardian" or ally.level < 7 or ally.hp <= 0 or not _can_react(s,ally_id) or not Grid.melee_reach(s.scene,ally.at,victim.at):
				continue
			_spend_reaction(s,ally_id)
			hit.damage = maxi(0,int(hit.damage)-Character.proficiency(ally.level))
			log.append("%s interposes!" % ally.name)
			break
	if hit.hit and "Warded" in victim.conditions:
		hit.damage = floori(hit.damage / 2.0)
		victim.conditions.erase("Warded")
	var was_up: bool = victim.hp > 0
	_apply_hit(unit,victim,hit,log)
	if loses_concentration(victim,hit.damage,rng):
		log.append("%s loses concentration." % victim.name)
	if victim.hp == 0:
		if was_up:
			_event(s,"combat_down",[],victim,"was downed by %s" % unit.name)
		s.combat.guards.erase(id)

static func _apply_hit(attacker: Dictionary, victim: Dictionary, hit: Dictionary, log: PackedStringArray):
	victim.hp = maxi(0, victim.hp - hit.damage)
	var result := "critically misses" if hit.get("fumble", false) else "misses"
	if hit.hit:
		result = "critically hits" if hit.critical else "hits"
	var damage := " for %d damage" % hit.damage if hit.hit else ""
	var tag := "Natural 20 — " if hit.critical else ("Natural 1 — " if hit.get("fumble", false) else "")
	log.append("%s %s %s%s (%s%s)." % [attacker.name, result, victim.name, damage, tag, hit.report])

static func grant_xp(p: Dictionary, amount: int) -> bool:
	if amount <= 0:
		return false
	var before := int(p.level)
	p.xp = int(p.xp) + amount
	var after := Rules.level(int(p.xp))
	if after > before:
		p.hit_dice = int(p.hit_dice) + (after - before)
		p.level = after
		p.max_slots = Character.slots(after, p.role in SPELLBOOK)
		Character.refill(p)
		p.max_hp = health(p.role, after, p.abilities, p.get("build", {}).get("gear", ""))
		p.max_focus = after + 1
		p.hp = p.max_hp
		p.focus = p.max_focus
		return true
	return false

static func followers(s: Dictionary, actor: String) -> Array:
	var present := local(s)
	var ids: Array = s.party.keys()
	ids.sort()
	var chain := [actor]
	for leader in chain:
		for id in ids:
			var pc: Dictionary = s.party[id]
			if id not in chain and pc.get("following",actor if pc.get("ai",false) else "") == leader:
				chain.append(id)
	return chain.slice(1).filter(func(id): return id in present and present[id].hp > 0)

static func march_leg(scene: Dictionary, pc: Dictionary, dest: int, rng: RandomNumberGenerator, motion: Dictionary, prefer_jump := false) -> bool:
	var source: int = pc.at
	if source == dest:
		return true
	var route := Grid.safe_path(scene,source,dest)
	if route.is_empty() or prefer_jump:
		var plan := Grid.jump_plan(scene,source,dest,pc.abilities.str,-1,[],pc.get("runup",0) >= 2)
		if plan and Grid.fall_dice(scene,source,dest,true) == 0:
			pc.runup = 0
			if not plan.dc or Character.check(pc,"athletics",plan.dc,rng).success:
				motion.jumps.append(motion.path.size()-1)
				motion.path.append(dest)
				pc.at = dest
				return true
		if route.is_empty():
			return false
	for i in range(1,route.size()):
		motion.path.append(route[i])
		pc.runup = _runup(scene,pc,route[i-1],route[i])
	pc.at = dest
	return true

static func _runup(scene: Dictionary, pc: Dictionary, source: int, dest: int) -> int:
	return mini(2,int(pc.get("runup",0))+1) if Grid.elevation(scene,source) == Grid.elevation(scene,dest) else 0

static func follow(s: Dictionary, actor: String, path: Array = [], rng: RandomNumberGenerator = null, jumped := false, only := "") -> Dictionary:
	var report := {"motions":[],"left":[]}
	if not s.get("combat", {}).is_empty() or actor not in s.party:
		return report
	if rng == null:
		rng = RandomNumberGenerator.new()
	var dest := int(s.party[actor].at)
	var taken := [dest]
	var ids := followers(s,actor)
	if only:
		ids = ids.filter(func(id): return id == only)
	for id in local(s):
		if id != actor and id not in ids:
			taken.append(s.party[id].at)
	var site: String = s.get("world",{}).get("id","")
	for rank in ids.size():
		var id: String = ids[rank]
		var pc: Dictionary = s.party[id]
		var motion := {"id":id,"site":site,"path":[int(pc.at)],"jumps":[]}
		var reached := true
		if jumped and path.size() > 1:
			reached = march_leg(s.scene,pc,path.front(),rng,motion) and march_leg(s.scene,pc,dest,rng,motion,true)
		else:
			for step in range(0,path.size()-1-rank):
				if not march_leg(s.scene,pc,path[step],rng,motion):
					reached = false
					break
		if reached:
			var options := []
			var trail := path.size()-2-rank
			if not jumped and trail >= 0:
				options.append(path[trail])
			for tile in Grid.neighbors(s.scene,dest):
				if Grid.occupiable(s.scene,tile) and tile not in options and Grid.melee_reach(s.scene,tile,dest):
					options.append(tile)
			reached = jumped and pc.at == dest
			for tile in options:
				if tile not in taken and march_leg(s.scene,pc,tile,rng,motion):
					reached = true
					break
		if not reached:
			report.left.append(pc.name)
		taken.append(pc.at)
		if motion.path.size() > 1:
			report.motions.append(motion)
	return report

static func _award(s: Dictionary):
	s.cleared = true
	for id in local(s):
		var p: Dictionary = s.party[id]
		grant_xp(p,300)
		Character.refill(p)
		p.hp = p.max_hp
		p.focus = p.max_focus
		give_supply(s,id,TONIC)
		p.inventory.append(_charm(s))
	_end(s)

static func _end(s: Dictionary):
	if s.combat.has("resident"):
		s.bodies[s.combat.resident].hp = maxi(1,s.combat.hp)
	for member in local(s).values():
		for status in COMBAT_CONDITIONS:
			member.conditions.erase(status)
		member.hp = maxi(1, member.hp)
	s.combat = {}

static func _text(value, limit: int) -> bool:
	return value is String and value.length() <= limit and not value.strip_edges().is_empty() and "\n" not in value and "\r" not in value

static func _number(value, lower: int, upper: int) -> bool:
	# Godot decodes JSON numbers as floats.
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and lower <= value and value <= upper and int(value) == value

static func _valid_member(p, fighting: bool, limit: int, charm: String) -> bool:
	if not p is Dictionary or not _text(p.get("name"), 32) or not p.get("ai") is bool:
		return false
	if p.get("role") not in ROLES or not Grid.cell(p.get("at"),limit) or not _number(p.get("runup",0),0,2):
		return false
	if not _text(p.get("voice"), 256) or not p.get("appearance") is String:
		return false
	if p.appearance.length() != 6 or not p.appearance.is_valid_html_color():
		return false
	if not _number(p.get("xp"), 0, 10000000):
		return false
	var level := Rules.level(p.xp)
	if p.get("level") != level:
		return false
	var stats: Dictionary = STATS[p.role]
	if not p.get("abilities") is Dictionary or p.abilities.size() != 6:
		return false
	var expected := build_scores(p.role,p.build) if p.has("build") else Character.scores(stats.array,stats.boosts)
	if not expected:
		return false
	for ability in expected:
		if p.abilities.get(ability) != expected[ability]:
			return false
	var background = p.get("background","")
	if background != "" and background not in BACKGROUNDS:
		return false
	if not bio_ok(p.get("bio","")) or (p.has("background") and p.voice not in VOICES):
		return false
	if p.get("skills") != _trained(p.role,background) or p.get("saves") != stats.saves:
		return false
	var slots := Character.slots(level, p.role in SPELLBOOK)
	if p.get("max_slots") != slots or not _number(p.get("slots"), 0, slots) or not _number(p.get("hit_dice"), 0, level):
		return false
	if p.has("spells"):
		var book := available_spells(p)
		if not p.spells is Array or p.spells.size() != (2 if book else 0):
			return false
		for sp in p.spells:
			if sp not in book or p.spells.count(sp) != 1:
				return false
	if p.has("build") and p.build.spells.any(func(spell): return spell in SPELL_TIERS and spell not in available_spells(p)):
		return false
	var capacity := Character.higher_capacity(level,p.role)
	var higher = p.get("higher_slots")
	if not higher is Array or higher.size() != capacity.size():
		return false
	for i in capacity.size():
		if not _number(higher[i],0,capacity[i]):
			return false
	if not p.get("conditions") is Array or p.conditions.size() > CONDITIONS.size():
		return false
	for status in p.conditions:
		if status not in CONDITIONS or p.conditions.count(status) != 1 or (status in COMBAT_CONDITIONS and not fighting):
			return false
	if p.get("hp") != 0 and ("Stabilized" in p.conditions or "Fallen" in p.conditions):
		return false
	var max_hp := health(p.role,level,p.abilities,p.get("build",{}).get("gear",""))
	if p.get("max_hp") != max_hp or p.get("max_focus") != level + 1:
		return false
	if not _number(p.get("hp"), 0 if fighting else 1, max_hp) or not _number(p.get("focus"), 0, level + 1):
		return false
	var worn := [p.build.gear] if p.has("build") else []
	if not p.get("inventory") is Array or not p.get("equipment") in [worn,worn+[charm]]:
		return false
	if not p.inventory.all(func(item): return item in [TONIC,DRAUGHT,ANTITOXIN,SMOKE,OIL,PHIAL,charm]):
		return false
	var wins := int(p.xp / 300)
	var supplies: Array = SUPPLIES[p.build.kit] if p.has("build") else [TONIC]
	return p.inventory.count(charm) + p.equipment.count(charm) <= wins \
		and p.inventory.count(TONIC) <= wins + supplies.count(TONIC) \
		and p.inventory.count(DRAUGHT) <= supplies.count(DRAUGHT) \
		and p.inventory.count(ANTITOXIN) <= 4 \
		and p.inventory.count(SMOKE) <= 4 \
		and p.inventory.count(OIL) <= 4 \
		and p.inventory.count(PHIAL) <= 4

static func _valid_foe(s: Dictionary, unit: Dictionary) -> bool:
	var id = unit.get("id")
	if id not in FOE_IDS or (id == ECHO and not _multiple(s)) or (id == HEXER and _tier(s) < (3 if _multiple(s) else 5)) or (id == BRUTE and _tier(s) < 5):
		return false
	if unit.get("name") != _foe(s,id).name or not Grid.cell(unit.get("at"),Grid.count(s.scene)):
		return false
	var health := _foe_hp(s,id)
	if unit.get("max_hp") != health or not _number(unit.get("hp"),1,health):
		return false
	for member in local(s).values():
		if member.at == unit.at or not Grid.occupiable(s.scene,unit.at):
			return false
	return true

static func valid(s: Dictionary) -> bool:
	if not s.get("party") is Dictionary or s.party.size() not in range(1, 5):
		return false
	if not s.get("combat") is Dictionary or not s.get("cleared") is bool:
		return false
	var fight: Dictionary = s.combat
	var present := local(s)
	for id in s.party:
		var pc = s.party[id]
		if not pc is Dictionary:
			return false
		var scene: Dictionary = s.get("scene",{}) if id in present else s.world.places.get(pc.get("site"),{}).get("away",{}).get("scene",{})
		if id in FOE_IDS or not _text(id, 64) or not _valid_member(pc, id in present and not fight.is_empty(),Grid.count(scene),_charm(s)):
			return false
	if fight.is_empty():
		return true
	if fight.has("resident"):
		if fight.resident not in s.get("bodies",{}) or fight.get("id") != FOE or fight.get("other") or fight.get("reserves"):
			return false
		if fight.get("profile") != resident_profile(s,fight.resident,fight.get("name","")):
			return false
	elif s.cleared:
		return false
	if not fight.get("other") is Dictionary:
		return false
	if not s.get("scene") is Dictionary or not s.scene.get("rocks") is Array:
		return false
	if not _number(fight.get("remaining"), 0, SPEED):
		return false
	if not s.scene.rocks.all(func(tile): return Grid.cell(tile,Grid.count(s.scene))):
		return false
	if not _number(fight.get("tier"),1,_party_level(s)) or not _valid_foe(s,fight):
		return false
	var ids: Array = present.keys() + [fight.id]
	var tiles: Array = [fight.at]
	var reserves = fight.get("reserves")
	if not reserves is Array or reserves.size() > 2 or (reserves and not fight.other):
		return false
	for unit in ([fight.other] if fight.other else []) + reserves:
		if not unit is Dictionary or unit.size() != 5 or not _valid_foe(s,unit):
			return false
		if unit.id in ids or unit.at in tiles:
			return false
		ids.append(unit.id)
		tiles.append(unit.at)
	if not _number(fight.get("round"), 1, 10000000) or not _number(fight.get("index"), 0, ids.size()-1):
		return false
	if not fight.get("initiative") is Dictionary or fight.initiative.size() != ids.size():
		return false
	for id in ids:
		var bonus: int = Character.modifier(s.party[id].abilities,"dex") if id in s.party else _foe(s,id).dex
		if not _number(fight.initiative.get(id), 1 + bonus, 20 + bonus):
			return false
	if fight.get("order") != _order(fight.initiative) or not fight.get("guards") is Array:
		return false
	if not fight.get("death_saves") is Dictionary or not fight.get("foe_effects") is Dictionary:
		return false
	for key in fight.death_saves:
		var tally = fight.death_saves[key]
		if key not in present or not tally is Dictionary or tally.size() != 2:
			return false
		if not _number(tally.get("s"), 0, 3) or not _number(tally.get("f"), 0, 3):
			return false
		if s.party[key].hp != 0 or (tally.f == 3) != ("Fallen" in s.party[key].conditions) or (tally.s == 3 and "Stabilized" not in s.party[key].conditions):
			return false
	for id in present:
		if "Fallen" in s.party[id].conditions and fight.death_saves.get(id,{}).get("f") != 3:
			return false
	for key in fight.foe_effects:
		var list = fight.foe_effects[key]
		if key not in ids or key not in FOE_IDS or not list is Array or list.size() > FOE_EFFECTS.size():
			return false
		for eff in list:
			if eff not in FOE_EFFECTS or list.count(eff) != 1:
				return false
	var actor := current(s)
	if actor not in present or s.party[actor].hp == 0:
		return false
	for id in fight.guards:
		if id not in present or id == actor or s.party[id].hp == 0 or fight.guards.count(id) != 1:
			return false
	var reactions = fight.get("reactions")
	if not reactions is Array:
		return false
	for id in reactions:
		if id not in ids or id == actor or reactions.count(id) != 1:
			return false
	return true

static func finish_stunt(s: Dictionary, actor: String, rng: RandomNumberGenerator) -> String:
	var log := PackedStringArray()
	if current(s) == actor and not _remove_defeated(s,log):
		_advance(s,rng,log)
	return " ".join(log)
