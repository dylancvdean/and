extends RefCounted

# Data-driven SRD 5.1/5.2 (CC-BY-4.0) Classes, Species & Backgrounds.
# All 12 core classes, 9 core species, and 8 core backgrounds declared as data.

const Character = preload("res://rules/fifth_character.gd")

const CLASSES = {
	"barbarian": {
		"name": "Barbarian", "hit_die": 12, "primary": ["str", "con"],
		"saves": ["str", "con"], "armor": ["light", "medium", "shield"], "weapons": ["simple", "martial"],
		"skill_count": 2, "skill_pool": ["animal handling", "athletics", "intimidation", "nature", "perception", "survival"],
		"caster": "none", "spell_ability": "",
		"subclasses": ["berserker", "totem_warrior"],
		"starting_gear": {"main_hand": "greataxe", "inventory": ["handaxe", "camp_supplies"]}
	},
	"bard": {
		"name": "Bard", "hit_die": 8, "primary": ["cha", "dex"],
		"saves": ["dex", "cha"], "armor": ["light"], "weapons": ["simple", "rapier", "longsword", "shortsword"],
		"skill_count": 3, "skill_pool": ["acrobatics", "deception", "insight", "perception", "performance", "persuasion", "stealth"],
		"caster": "full", "spell_ability": "cha",
		"subclasses": ["lore", "valor"],
		"starting_gear": {"main_hand": "rapier", "armor": "leather_armor", "inventory": ["dagger", "camp_supplies"]}
	},
	"cleric": {
		"name": "Cleric", "hit_die": 8, "primary": ["wis", "con"],
		"saves": ["wis", "cha"], "armor": ["light", "medium", "shield"], "weapons": ["simple"],
		"skill_count": 2, "skill_pool": ["history", "insight", "medicine", "persuasion", "religion"],
		"caster": "full", "spell_ability": "wis",
		"subclasses": ["life", "light"],
		"starting_gear": {"main_hand": "mace", "off_hand": "shield", "armor": "scale_mail", "inventory": ["healers_kit", "camp_supplies"]}
	},
	"druid": {
		"name": "Druid", "hit_die": 8, "primary": ["wis", "con"],
		"saves": ["int", "wis"], "armor": ["light", "medium", "shield"], "weapons": ["club", "dagger", "javelin", "mace", "quarterstaff", "scimitar", "sling", "spear"],
		"skill_count": 2, "skill_pool": ["arcana", "animal handling", "insight", "medicine", "nature", "perception", "religion", "survival"],
		"caster": "full", "spell_ability": "wis",
		"subclasses": ["land", "moon"],
		"starting_gear": {"main_hand": "quarterstaff", "off_hand": "shield", "armor": "leather_armor", "inventory": ["camp_supplies"]}
	},
	"fighter": {
		"name": "Fighter", "hit_die": 10, "primary": ["str", "con"],
		"saves": ["str", "con"], "armor": ["light", "medium", "heavy", "shield"], "weapons": ["simple", "martial"],
		"skill_count": 2, "skill_pool": ["acrobatics", "animal handling", "athletics", "history", "insight", "intimidation", "perception", "survival"],
		"caster": "none", "spell_ability": "",
		"subclasses": ["champion", "battle_master"],
		"starting_gear": {"main_hand": "longsword", "off_hand": "shield", "ranged": "light_crossbow", "armor": "chain_mail", "inventory": ["camp_supplies"]}
	},
	"monk": {
		"name": "Monk", "hit_die": 8, "primary": ["dex", "wis"],
		"saves": ["str", "dex"], "armor": [], "weapons": ["simple", "shortsword"],
		"skill_count": 2, "skill_pool": ["acrobatics", "athletics", "history", "insight", "religion", "stealth"],
		"caster": "none", "spell_ability": "",
		"subclasses": ["open_hand", "shadow"],
		"starting_gear": {"main_hand": "shortsword", "inventory": ["camp_supplies"]}
	},
	"paladin": {
		"name": "Paladin", "hit_die": 10, "primary": ["str", "cha"],
		"saves": ["wis", "cha"], "armor": ["light", "medium", "heavy", "shield"], "weapons": ["simple", "martial"],
		"skill_count": 2, "skill_pool": ["athletics", "insight", "intimidation", "medicine", "persuasion", "religion"],
		"caster": "half", "spell_ability": "cha",
		"subclasses": ["devotion", "vengeance"],
		"starting_gear": {"main_hand": "warhammer", "off_hand": "shield", "armor": "chain_mail", "inventory": ["javelin", "camp_supplies"]}
	},
	"ranger": {
		"name": "Ranger", "hit_die": 10, "primary": ["dex", "wis"],
		"saves": ["str", "dex"], "armor": ["light", "medium", "shield"], "weapons": ["simple", "martial"],
		"skill_count": 3, "skill_pool": ["animal handling", "athletics", "insight", "investigation", "nature", "perception", "stealth", "survival"],
		"caster": "half", "spell_ability": "wis",
		"subclasses": ["hunter", "gloom_stalker"],
		"starting_gear": {"main_hand": "shortsword", "ranged": "longbow", "armor": "scale_mail", "inventory": ["camp_supplies"]}
	},
	"rogue": {
		"name": "Rogue", "hit_die": 8, "primary": ["dex", "int"],
		"saves": ["dex", "int"], "armor": ["light"], "weapons": ["simple", "longsword", "rapier", "shortsword"],
		"skill_count": 4, "skill_pool": ["acrobatics", "athletics", "deception", "insight", "intimidation", "investigation", "perception", "performance", "persuasion", "sleight of hand", "stealth"],
		"caster": "none", "spell_ability": "",
		"subclasses": ["thief", "assassin"],
		"starting_gear": {"main_hand": "rapier", "ranged": "shortbow", "armor": "leather_armor", "inventory": ["dagger", "thieves_tools", "camp_supplies"]}
	},
	"sorcerer": {
		"name": "Sorcerer", "hit_die": 6, "primary": ["cha", "con"],
		"saves": ["con", "cha"], "armor": [], "weapons": ["dagger", "sling", "quarterstaff", "light_crossbow"],
		"skill_count": 2, "skill_pool": ["arcana", "deception", "insight", "intimidation", "persuasion", "religion"],
		"caster": "full", "spell_ability": "cha",
		"subclasses": ["draconic", "wild_magic"],
		"starting_gear": {"main_hand": "quarterstaff", "ranged": "light_crossbow", "inventory": ["dagger", "camp_supplies"]}
	},
	"warlock": {
		"name": "Warlock", "hit_die": 8, "primary": ["cha", "con"],
		"saves": ["wis", "cha"], "armor": ["light"], "weapons": ["simple"],
		"skill_count": 2, "skill_pool": ["arcana", "deception", "history", "intimidation", "investigation", "nature", "religion"],
		"caster": "pact", "spell_ability": "cha",
		"subclasses": ["fiend", "great_old_one"],
		"starting_gear": {"main_hand": "dagger", "ranged": "light_crossbow", "armor": "leather_armor", "inventory": ["camp_supplies"]}
	},
	"wizard": {
		"name": "Wizard", "hit_die": 6, "primary": ["int", "con"],
		"saves": ["int", "wis"], "armor": [], "weapons": ["dagger", "sling", "quarterstaff", "light_crossbow"],
		"skill_count": 2, "skill_pool": ["arcana", "history", "insight", "investigation", "medicine", "religion"],
		"caster": "full", "spell_ability": "int",
		"subclasses": ["evocation", "abjuration"],
		"starting_gear": {"main_hand": "quarterstaff", "inventory": ["dagger", "camp_supplies"]}
	}
}

const SPECIES = {
	"human":      {"name": "Human",      "speed": 30, "darkvision": 0,  "bonuses": {"str": 1, "dex": 1, "con": 1, "int": 1, "wis": 1, "cha": 1}, "traits": ["versatile"]},
	"elf":        {"name": "Elf",        "speed": 30, "darkvision": 60, "bonuses": {"dex": 2, "int": 1}, "traits": ["fey_ancestry", "keen_senses"]},
	"dwarf":      {"name": "Dwarf",      "speed": 25, "darkvision": 60, "bonuses": {"con": 2, "str": 1}, "traits": ["dwarven_resilience"]},
	"halfling":   {"name": "Halfling",   "speed": 25, "darkvision": 0,  "bonuses": {"dex": 2, "cha": 1}, "traits": ["lucky", "brave"]},
	"dragonborn": {"name": "Dragonborn", "speed": 30, "darkvision": 0,  "bonuses": {"str": 2, "cha": 1}, "traits": ["breath_weapon"]},
	"gnome":      {"name": "Gnome",      "speed": 25, "darkvision": 60, "bonuses": {"int": 2, "con": 1}, "traits": ["gnome_cunning"]},
	"half_elf":   {"name": "Half-Elf",   "speed": 30, "darkvision": 60, "bonuses": {"cha": 2, "dex": 1, "con": 1}, "traits": ["fey_ancestry"]},
	"half_orc":   {"name": "Half-Orc",   "speed": 30, "darkvision": 60, "bonuses": {"str": 2, "con": 1}, "traits": ["relentless_endurance", "savage_attacks"]},
	"tiefling":   {"name": "Tiefling",   "speed": 30, "darkvision": 60, "bonuses": {"cha": 2, "int": 1}, "traits": ["hellish_resistance"]}
}

const BACKGROUNDS = {
	"soldier":       {"name": "Soldier",       "skills": ["athletics", "intimidation"],   "gold_gp": 10},
	"acolyte":       {"name": "Acolyte",       "skills": ["insight", "religion"],         "gold_gp": 15},
	"criminal":      {"name": "Criminal",      "skills": ["deception", "stealth"],        "gold_gp": 15},
	"folk_hero":     {"name": "Folk Hero",     "skills": ["animal handling", "survival"], "gold_gp": 10},
	"noble":         {"name": "Noble",         "skills": ["history", "persuasion"],       "gold_gp": 25},
	"sage":          {"name": "Sage",          "skills": ["arcana", "history"],           "gold_gp": 10},
	"outlander":     {"name": "Outlander",     "skills": ["athletics", "survival"],       "gold_gp": 10},
	"guild_artisan": {"name": "Guild Artisan", "skills": ["insight", "persuasion"],       "gold_gp": 15}
}

# Full-caster spell slots by level 1..12: {tier: max_slots}
const FULL_SLOTS = [
	{1: 2},
	{1: 3},
	{1: 4, 2: 2},
	{1: 4, 2: 3},
	{1: 4, 2: 3, 3: 2},
	{1: 4, 2: 3, 3: 3},
	{1: 4, 2: 3, 3: 3, 4: 1},
	{1: 4, 2: 3, 3: 3, 4: 2},
	{1: 4, 2: 3, 3: 3, 4: 3, 5: 1},
	{1: 4, 2: 3, 3: 3, 4: 3, 5: 2},
	{1: 4, 2: 3, 3: 3, 4: 3, 5: 2, 6: 1},
	{1: 4, 2: 3, 3: 3, 4: 3, 5: 2, 6: 1}
]

const PACT_SLOTS = [
	{1: 1}, {1: 2}, {2: 2}, {2: 2}, {3: 2}, {3: 2},
	{4: 2}, {4: 2}, {5: 2}, {5: 2}, {5: 3}, {5: 3}
]

const MAX_LEVEL = 12
const LEVEL_XP = [0, 300, 900, 2700, 6500, 14000, 23000, 34000, 48000, 64000, 85000, 100000]

static func spell_slots_for(caster_type: String, level: int) -> Dictionary:
	var lv := clampi(level, 1, MAX_LEVEL)
	var table := {}
	match caster_type:
		"full":
			table = FULL_SLOTS[lv - 1]
		"half":
			if lv >= 2:
				table = FULL_SLOTS[maxi(0, floori(lv / 2.0) - 1)]
		"pact":
			table = PACT_SLOTS[lv - 1]
		_:
			return {}
	var out := {}
	for tier in table:
		out[str(tier)] = {"cur": int(table[tier]), "max": int(table[tier])}
	return out

static func create_sheet(class_id: String, species_id: String, background_id: String, base_abilities := {}, level := 1) -> Dictionary:
	if class_id not in CLASSES or species_id not in SPECIES or background_id not in BACKGROUNDS:
		return {}
	var cls: Dictionary = CLASSES[class_id]
	var sp: Dictionary = SPECIES[species_id]
	var bg: Dictionary = BACKGROUNDS[background_id]
	var lv := clampi(level, 1, MAX_LEVEL)
	var abilities := {}
	for ab in Character.ABILITIES:
		var raw := int(base_abilities.get(ab, 10))
		abilities[ab] = clampi(raw + int(sp.bonuses.get(ab, 0)), 1, 20)
	var con_mod := Character.modifier(abilities, "con")
	var hd := int(cls.hit_die)
	var avg_gain := floori(hd / 2.0) + 1
	var max_hp := maxi(1, hd + con_mod) + (lv - 1) * maxi(1, avg_gain + con_mod)
	var skills := []
	for sk in bg.skills:
		if sk not in skills:
			skills.append(sk)
	var picked := 0
	for sk in cls.skill_pool:
		if picked >= int(cls.skill_count):
			break
		if sk not in skills:
			skills.append(sk)
			picked += 1
	var hd_key := "d%d" % hd
	return {
		"classes": [{"id": class_id, "subclass": "", "level": lv}],
		"level": lv,
		"xp": LEVEL_XP[lv - 1],
		"background": background_id,
		"abilities": abilities,
		"hp": max_hp,
		"max_hp": max_hp,
		"temp_hp": 0,
		"hit_dice": {hd_key: lv},
		"speed": int(sp.speed),
		"senses": {"darkvision": int(sp.darkvision)},
		"proficiencies": {
			"skills": skills,
			"expertise": [],
			"saves": cls.saves.duplicate(),
			"armor": cls.armor.duplicate(),
			"weapons": cls.weapons.duplicate()
		},
		"spellcasting": {
			"ability": str(cls.spell_ability),
			"slots": spell_slots_for(str(cls.caster), lv),
			"cantrips": [],
			"known": [],
			"prepared": [],
			"concentration": ""
		},
		"resources": {},
		"conditions": [],
		"death_saves": {"success": 0, "fail": 0}
	}
