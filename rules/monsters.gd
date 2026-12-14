extends RefCounted

# CR-Tiered SRD 5.1/5.2 (CC-BY-4.0) Monster Catalog.
# Instantiates creatures directly as full v5 `Actor` records with real gear & loot.

const Entities = preload("res://engine/entities.gd")

const BESTIARY = {
	"bandit": {
		"name": "Bandit", "cr": 0.125, "species": "human", "class_id": "rogue", "level": 1,
		"abilities": {"str": 11, "dex": 12, "con": 12, "int": 10, "wis": 10, "cha": 10},
		"hp": 11, "speed": 30, "gear": {"main_hand": "scimitar", "ranged": "light_crossbow", "armor": "leather_armor"},
		"gold_gp": 8, "ai_profile": "skirmisher"
	},
	"guard": {
		"name": "Watch Guard", "cr": 0.125, "species": "human", "class_id": "fighter", "level": 1,
		"abilities": {"str": 13, "dex": 12, "con": 12, "int": 10, "wis": 11, "cha": 10},
		"hp": 11, "speed": 30, "gear": {"main_hand": "spear", "off_hand": "shield", "armor": "chain_shirt"},
		"gold_gp": 10, "ai_profile": "defender"
	},
	"goblin": {
		"name": "Goblin", "cr": 0.25, "species": "halfling", "class_id": "rogue", "level": 1,
		"abilities": {"str": 8, "dex": 14, "con": 10, "int": 10, "wis": 8, "cha": 8},
		"hp": 7, "speed": 30, "gear": {"main_hand": "scimitar", "ranged": "shortbow", "armor": "leather_armor"},
		"gold_gp": 4, "ai_profile": "ambusher"
	},
	"skeleton": {
		"name": "Skeleton", "cr": 0.25, "species": "human", "class_id": "fighter", "level": 1,
		"abilities": {"str": 10, "dex": 14, "con": 15, "int": 6, "wis": 8, "cha": 5},
		"hp": 13, "speed": 30, "gear": {"main_hand": "shortsword", "ranged": "shortbow", "armor": "leather_armor"},
		"gold_gp": 0, "ai_profile": "aggressive"
	},
	"orc": {
		"name": "Orc Raider", "cr": 0.5, "species": "half_orc", "class_id": "barbarian", "level": 2,
		"abilities": {"str": 16, "dex": 12, "con": 16, "int": 7, "wis": 11, "cha": 10},
		"hp": 15, "speed": 30, "gear": {"main_hand": "greataxe", "armor": "hide_armor"},
		"gold_gp": 12, "ai_profile": "aggressive"
	},
	"cult_fanatic": {
		"name": "Cult Fanatic", "cr": 2.0, "species": "human", "class_id": "cleric", "level": 4,
		"abilities": {"str": 11, "dex": 14, "con": 12, "int": 10, "wis": 14, "cha": 14},
		"hp": 33, "speed": 30, "gear": {"main_hand": "dagger", "armor": "leather_armor"},
		"gold_gp": 25, "ai_profile": "caster"
	},
	"knight": {
		"name": "Oathbound Knight", "cr": 3.0, "species": "human", "class_id": "fighter", "level": 6,
		"abilities": {"str": 16, "dex": 11, "con": 14, "int": 11, "wis": 11, "cha": 15},
		"hp": 52, "speed": 30, "gear": {"main_hand": "greatsword", "armor": "plate_armor"},
		"gold_gp": 60, "ai_profile": "defender"
	},
	"mage": {
		"name": "Arcane Mage", "cr": 6.0, "species": "elf", "class_id": "wizard", "level": 9,
		"abilities": {"str": 9, "dex": 14, "con": 11, "int": 17, "wis": 12, "cha": 11},
		"hp": 40, "speed": 30, "gear": {"main_hand": "quarterstaff"},
		"gold_gp": 90, "ai_profile": "caster"
	}
}

static func spawn_monster(s: Dictionary, template_id: String, site_id: String, at: int, faction_id := "hostile", custom_name := "") -> String:
	if template_id not in BESTIARY or site_id not in s.sites:
		return ""
	var m: Dictionary = BESTIARY[template_id]
	var aid := Entities.create_actor(s, {
		"name": custom_name if not custom_name.is_empty() else str(m.name),
		"class_id": str(m.class_id),
		"species_id": str(m.species),
		"background_id": "soldier",
		"level": int(m.level),
		"abilities": m.abilities.duplicate(),
		"control": "npc",
		"faction_id": faction_id,
		"disposition": "hostile",
		"site_id": site_id,
		"at": at,
		"gold_gp": int(m.gold_gp),
		"equip_starting": false,
		"ai_profile": str(m.ai_profile)
	})
	if aid.is_empty():
		return ""
	var actor: Dictionary = s.actors[aid]
	actor.sheet.hp = int(m.hp)
	actor.sheet.max_hp = int(m.hp)
	actor.sheet.speed = int(m.speed)
	for slot in m.gear:
		var iid := Entities.spawn_item(s, str(m.gear[slot]))
		if iid:
			Entities.give_item(s, aid, iid)
			Entities.equip_item(s, aid, iid, slot)
	return aid
