extends RefCounted

# Data-driven SRD 5.1/5.2 (CC-BY-4.0) Item Catalog & Combat Math Derivation.
# Zero hardcoded class AC/damage tables: all armor class, weapon attack/damage,
# and carry-weight calculations derive directly from equipped item instances.

const Character = preload("res://rules/fifth_character.gd")

const SLOTS = [
	"main_hand", "off_hand", "ranged", "armor",
	"head", "cloak", "gloves", "boots", "amulet", "ring_1", "ring_2"
]

const CATEGORIES = [
	"weapon", "armor", "shield", "accessory", "consumable",
	"scroll", "key", "quest", "supply", "tool", "junk"
]

const DAMAGE_TYPES = [
	"slashing", "piercing", "bludgeoning",
	"fire", "cold", "lightning", "thunder", "acid", "poison",
	"radiant", "necrotic", "force", "psychic"
]

const CATALOG = {
	# --- Simple Melee Weapons ---
	"club": {
		"name": "Club", "category": "weapon", "slot": "main_hand",
		"group": "simple", "kind": "melee", "dice": [1, 4], "damage_type": "bludgeoning",
		"properties": ["light"], "range": [1, 1], "weight": 2.0, "value_gp": 1
	},
	"dagger": {
		"name": "Dagger", "category": "weapon", "slot": "main_hand",
		"group": "simple", "kind": "melee", "dice": [1, 4], "damage_type": "piercing",
		"properties": ["finesse", "light", "thrown"], "range": [4, 12], "weight": 1.0, "value_gp": 2
	},
	"handaxe": {
		"name": "Handaxe", "category": "weapon", "slot": "main_hand",
		"group": "simple", "kind": "melee", "dice": [1, 6], "damage_type": "slashing",
		"properties": ["light", "thrown"], "range": [4, 12], "weight": 2.0, "value_gp": 5
	},
	"javelin": {
		"name": "Javelin", "category": "weapon", "slot": "main_hand",
		"group": "simple", "kind": "melee", "dice": [1, 6], "damage_type": "piercing",
		"properties": ["thrown"], "range": [6, 24], "weight": 2.0, "value_gp": 1
	},
	"mace": {
		"name": "Mace", "category": "weapon", "slot": "main_hand",
		"group": "simple", "kind": "melee", "dice": [1, 6], "damage_type": "bludgeoning",
		"properties": [], "range": [1, 1], "weight": 4.0, "value_gp": 5
	},
	"quarterstaff": {
		"name": "Quarterstaff", "category": "weapon", "slot": "main_hand",
		"group": "simple", "kind": "melee", "dice": [1, 6], "versatile_dice": [1, 8], "damage_type": "bludgeoning",
		"properties": ["versatile"], "range": [1, 1], "weight": 4.0, "value_gp": 1
	},
	"spear": {
		"name": "Spear", "category": "weapon", "slot": "main_hand",
		"group": "simple", "kind": "melee", "dice": [1, 6], "versatile_dice": [1, 8], "damage_type": "piercing",
		"properties": ["thrown", "versatile"], "range": [4, 12], "weight": 3.0, "value_gp": 1
	},
	# --- Simple Ranged Weapons ---
	"light_crossbow": {
		"name": "Light Crossbow", "category": "weapon", "slot": "ranged",
		"group": "simple", "kind": "ranged", "dice": [1, 8], "damage_type": "piercing",
		"properties": ["ammunition", "loading", "two_handed"], "range": [16, 64], "weight": 5.0, "value_gp": 25
	},
	"shortbow": {
		"name": "Shortbow", "category": "weapon", "slot": "ranged",
		"group": "simple", "kind": "ranged", "dice": [1, 6], "damage_type": "piercing",
		"properties": ["ammunition", "two_handed"], "range": [16, 64], "weight": 2.0, "value_gp": 25
	},
	"sling": {
		"name": "Sling", "category": "weapon", "slot": "ranged",
		"group": "simple", "kind": "ranged", "dice": [1, 4], "damage_type": "bludgeoning",
		"properties": ["ammunition"], "range": [6, 24], "weight": 0.5, "value_gp": 1
	},
	# --- Martial Melee Weapons ---
	"battleaxe": {
		"name": "Battleaxe", "category": "weapon", "slot": "main_hand",
		"group": "martial", "kind": "melee", "dice": [1, 8], "versatile_dice": [1, 10], "damage_type": "slashing",
		"properties": ["versatile"], "range": [1, 1], "weight": 4.0, "value_gp": 10
	},
	"greataxe": {
		"name": "Greataxe", "category": "weapon", "slot": "main_hand",
		"group": "martial", "kind": "melee", "dice": [1, 12], "damage_type": "slashing",
		"properties": ["heavy", "two_handed"], "range": [1, 1], "weight": 7.0, "value_gp": 30
	},
	"greatsword": {
		"name": "Greatsword", "category": "weapon", "slot": "main_hand",
		"group": "martial", "kind": "melee", "dice": [2, 6], "damage_type": "slashing",
		"properties": ["heavy", "two_handed"], "range": [1, 1], "weight": 6.0, "value_gp": 50
	},
	"halberd": {
		"name": "Halberd", "category": "weapon", "slot": "main_hand",
		"group": "martial", "kind": "melee", "dice": [1, 10], "damage_type": "slashing",
		"properties": ["heavy", "reach", "two_handed"], "range": [2, 2], "weight": 6.0, "value_gp": 20
	},
	"longsword": {
		"name": "Longsword", "category": "weapon", "slot": "main_hand",
		"group": "martial", "kind": "melee", "dice": [1, 8], "versatile_dice": [1, 10], "damage_type": "slashing",
		"properties": ["versatile"], "range": [1, 1], "weight": 3.0, "value_gp": 15
	},
	"rapier": {
		"name": "Rapier", "category": "weapon", "slot": "main_hand",
		"group": "martial", "kind": "melee", "dice": [1, 8], "damage_type": "piercing",
		"properties": ["finesse"], "range": [1, 1], "weight": 2.0, "value_gp": 25
	},
	"scimitar": {
		"name": "Scimitar", "category": "weapon", "slot": "main_hand",
		"group": "martial", "kind": "melee", "dice": [1, 6], "damage_type": "slashing",
		"properties": ["finesse", "light"], "range": [1, 1], "weight": 3.0, "value_gp": 25
	},
	"shortsword": {
		"name": "Shortsword", "category": "weapon", "slot": "main_hand",
		"group": "martial", "kind": "melee", "dice": [1, 6], "damage_type": "piercing",
		"properties": ["finesse", "light"], "range": [1, 1], "weight": 2.0, "value_gp": 10
	},
	"warhammer": {
		"name": "Warhammer", "category": "weapon", "slot": "main_hand",
		"group": "martial", "kind": "melee", "dice": [1, 8], "versatile_dice": [1, 10], "damage_type": "bludgeoning",
		"properties": ["versatile"], "range": [1, 1], "weight": 2.0, "value_gp": 15
	},
	# --- Martial Ranged Weapons ---
	"heavy_crossbow": {
		"name": "Heavy Crossbow", "category": "weapon", "slot": "ranged",
		"group": "martial", "kind": "ranged", "dice": [1, 10], "damage_type": "piercing",
		"properties": ["ammunition", "heavy", "loading", "two_handed"], "range": [20, 80], "weight": 18.0, "value_gp": 50
	},
	"longbow": {
		"name": "Longbow", "category": "weapon", "slot": "ranged",
		"group": "martial", "kind": "ranged", "dice": [1, 8], "damage_type": "piercing",
		"properties": ["ammunition", "heavy", "two_handed"], "range": [30, 120], "weight": 2.0, "value_gp": 50
	},
	# --- Armor & Shields ---
	"leather_armor": {
		"name": "Leather Armor", "category": "armor", "slot": "armor",
		"armor_type": "light", "base_ac": 11, "dex_cap": 99, "str_req": 0, "stealth_disadv": false,
		"weight": 10.0, "value_gp": 10
	},
	"studded_leather": {
		"name": "Studded Leather", "category": "armor", "slot": "armor",
		"armor_type": "light", "base_ac": 12, "dex_cap": 99, "str_req": 0, "stealth_disadv": false,
		"weight": 13.0, "value_gp": 45
	},
	"hide_armor": {
		"name": "Hide Armor", "category": "armor", "slot": "armor",
		"armor_type": "medium", "base_ac": 12, "dex_cap": 2, "str_req": 0, "stealth_disadv": false,
		"weight": 12.0, "value_gp": 10
	},
	"chain_shirt": {
		"name": "Chain Shirt", "category": "armor", "slot": "armor",
		"armor_type": "medium", "base_ac": 13, "dex_cap": 2, "str_req": 0, "stealth_disadv": false,
		"weight": 20.0, "value_gp": 50
	},
	"scale_mail": {
		"name": "Scale Mail", "category": "armor", "slot": "armor",
		"armor_type": "medium", "base_ac": 14, "dex_cap": 2, "str_req": 0, "stealth_disadv": true,
		"weight": 45.0, "value_gp": 50
	},
	"breastplate": {
		"name": "Breastplate", "category": "armor", "slot": "armor",
		"armor_type": "medium", "base_ac": 14, "dex_cap": 2, "str_req": 0, "stealth_disadv": false,
		"weight": 20.0, "value_gp": 400
	},
	"half_plate": {
		"name": "Half Plate", "category": "armor", "slot": "armor",
		"armor_type": "medium", "base_ac": 15, "dex_cap": 2, "str_req": 0, "stealth_disadv": true,
		"weight": 40.0, "value_gp": 750
	},
	"ring_mail": {
		"name": "Ring Mail", "category": "armor", "slot": "armor",
		"armor_type": "heavy", "base_ac": 14, "dex_cap": 0, "str_req": 0, "stealth_disadv": true,
		"weight": 40.0, "value_gp": 30
	},
	"chain_mail": {
		"name": "Chain Mail", "category": "armor", "slot": "armor",
		"armor_type": "heavy", "base_ac": 16, "dex_cap": 0, "str_req": 13, "stealth_disadv": true,
		"weight": 55.0, "value_gp": 75
	},
	"splint_armor": {
		"name": "Splint Armor", "category": "armor", "slot": "armor",
		"armor_type": "heavy", "base_ac": 17, "dex_cap": 0, "str_req": 15, "stealth_disadv": true,
		"weight": 60.0, "value_gp": 200
	},
	"plate_armor": {
		"name": "Plate Armor", "category": "armor", "slot": "armor",
		"armor_type": "heavy", "base_ac": 18, "dex_cap": 0, "str_req": 15, "stealth_disadv": true,
		"weight": 65.0, "value_gp": 1500
	},
	"shield": {
		"name": "Shield", "category": "shield", "slot": "off_hand",
		"armor_type": "shield", "ac_bonus": 2,
		"weight": 6.0, "value_gp": 10
	},
	# --- Accessories ---
	"iron_helm": {
		"name": "Iron Helm", "category": "accessory", "slot": "head",
		"bonuses": {}, "weight": 2.0, "value_gp": 12
	},
	"travelers_cloak": {
		"name": "Traveler's Cloak", "category": "accessory", "slot": "cloak",
		"bonuses": {}, "weight": 2.0, "value_gp": 5
	},
	"cloak_of_protection": {
		"name": "Cloak of Protection", "category": "accessory", "slot": "cloak",
		"bonuses": {"ac": 1, "saves": 1}, "weight": 1.0, "value_gp": 500
	},
	"leather_gloves": {
		"name": "Leather Gloves", "category": "accessory", "slot": "gloves",
		"bonuses": {}, "weight": 0.5, "value_gp": 3
	},
	"travelers_boots": {
		"name": "Traveler's Boots", "category": "accessory", "slot": "boots",
		"bonuses": {}, "weight": 2.0, "value_gp": 4
	},
	"amulet_of_health": {
		"name": "Amulet of Vitality", "category": "accessory", "slot": "amulet",
		"bonuses": {"max_hp": 4}, "weight": 0.5, "value_gp": 250
	},
	"ring_of_protection": {
		"name": "Ring of Protection", "category": "accessory", "slot": "ring_1",
		"bonuses": {"ac": 1, "saves": 1}, "weight": 0.1, "value_gp": 500
	},
	# --- Consumables, Tools, Supplies & Keys ---
	"tonic": {
		"name":"Tonic", "category":"consumable", "slot":"", "use":"potion",
		"effect":{"heal_dice":[2,4],"heal_flat":2}, "weight":0.5, "value_gp":8
	},
	"healing_draught": {
		"name":"Healing draught", "category":"consumable", "slot":"", "use":"potion",
		"effect":{"heal_dice":[2,4],"heal_flat":2}, "weight":0.5, "value_gp":8
	},
	"focus_draught": {
		"name":"Focus draught", "category":"consumable", "slot":"", "use":"draught",
		"effect":{"focus":1}, "weight":0.5, "value_gp":8
	},
	"smoke_vial": {
		"name":"Smoke vial", "category":"consumable", "slot":"", "use":"smoke",
		"effect":{"conditions":["Warded","Disengaged"]}, "weight":0.5, "value_gp":5
	},
	"whetstone_oil": {
		"name":"Whetstone oil", "category":"consumable", "slot":"", "use":"oil",
		"effect":{"conditions":["Sharpened"]}, "weight":0.5, "value_gp":6
	},
	"starlight_phial": {
		"name":"Starlight phial", "category":"consumable", "slot":"", "use":"phial",
		"effect":{"damage_dice":[2,4],"damage_flat":2}, "weight":0.5, "value_gp":12
	},
	"potion_of_healing": {
		"use":"potion",
		"name": "Potion of Healing", "category": "consumable", "slot": "",
		"effect": {"heal_dice": [2, 4], "heal_flat": 2}, "stackable": true, "weight": 0.5, "value_gp": 50
	},
	"antitoxin": {
		"use":"antitoxin",
		"name": "Antitoxin", "category": "consumable", "slot": "",
		"effect": {"clear_conditions":["Poisoned","Frightened"],"heal_dice":[1,4]}, "stackable": true, "weight": 0.5, "value_gp": 5
	},
	"oil_flask": {
		"name": "Flask of Oil", "category": "consumable", "slot": "",
		"effect": {"surface": "oil", "radius": 1}, "stackable": true, "weight": 1.0, "value_gp": 1
	},
	"alchemists_fire": {
		"name": "Alchemist's Fire", "category": "consumable", "slot": "",
		"effect": {"surface": "fire", "damage_dice": [1, 4], "damage_type": "fire"}, "stackable": true, "weight": 1.0, "value_gp": 50
	},
	"torch": {
		"name": "Torch", "category": "tool", "slot": "off_hand",
		"light_radius": 4, "stackable": true, "weight": 1.0, "value_gp": 1
	},
	"thieves_tools": {
		"name": "Thieves' Tools", "category": "tool", "slot": "",
		"weight": 1.0, "value_gp": 25
	},
	"healers_kit": {
		"name": "Healer's Kit", "category": "tool", "slot": "",
		"charges": 10, "weight": 3.0, "value_gp": 5
	},
	"crowbar": {
		"name": "Crowbar", "category": "tool", "slot": "",
		"weight": 5.0, "value_gp": 2
	},
	"hempen_rope": {
		"name": "Hempen Rope (50 ft)", "category": "tool", "slot": "",
		"weight": 10.0, "value_gp": 1
	},
	"camp_supplies": {
		"name": "Camp Supplies", "category": "supply", "slot": "",
		"supply_value": 10, "stackable": true, "weight": 2.0, "value_gp": 5
	},
	"iron_key": {
		"name": "Iron Key", "category": "key", "slot": "",
		"weight": 0.1, "value_gp": 0
	},
	"sealed_letter": {
		"name": "Sealed Letter", "category": "quest", "slot": "",
		"weight": 0.1, "value_gp": 0
	},
	"silver_goblet": {
		"name": "Silver Goblet", "category": "junk", "slot": "",
		"weight": 1.0, "value_gp": 15
	}
}

static func create_instance(inst_id: String, catalog_id: String, overrides := {}) -> Dictionary:
	if catalog_id not in CATALOG or inst_id.is_empty():
		return {}
	var base: Dictionary = CATALOG[catalog_id].duplicate(true)
	var item := {
		"id": inst_id,
		"catalog_id": catalog_id,
		"name": str(overrides.get("name", base.name)),
		"category": str(base.category),
		"qty": maxi(1, int(overrides.get("qty", 1))),
		"weight": float(overrides.get("weight", base.weight)),
		"value_gp": maxi(0, int(overrides.get("value_gp", base.value_gp)))
	}
	# Match Store.normalized so a saved Loom branch compares equal after reload.
	if item.weight == int(item.weight):
		item.weight = int(item.weight)
	if overrides.has("description"):
		item.description = str(overrides.description)
	if overrides.has("bonuses") and overrides.bonuses is Dictionary:
		item.bonuses = overrides.bonuses.duplicate(true)
	if overrides.has("charges"):
		item.charges = maxi(0, int(overrides.charges))
	elif base.has("charges"):
		item.charges = int(base.charges)
	if overrides.has("key_code"):
		item.key_code = str(overrides.key_code)
	return item

static func template(item: Dictionary) -> Dictionary:
	return CATALOG.get(str(item.get("catalog_id", "")), {})

static func valid_slot_for(item: Dictionary, slot: String) -> bool:
	if slot not in SLOTS:
		return false
	var tmpl := template(item)
	if tmpl.is_empty():
		return false
	var cat: String = str(tmpl.category)
	var default_slot: String = str(tmpl.get("slot", ""))
	if slot in ["ring_1", "ring_2"]:
		return default_slot in ["ring_1", "ring_2"]
	if slot == "off_hand":
		if cat == "shield" or default_slot == "off_hand":
			return true
		if cat == "weapon" and tmpl.get("kind") == "melee" and "light" in tmpl.get("properties", []):
			return true
		return false
	return default_slot == slot

static func is_two_handed(item: Dictionary) -> bool:
	var tmpl := template(item)
	return "two_handed" in tmpl.get("properties", [])

static func armor_class(actor: Dictionary, items: Dictionary) -> int:
	var sheet: Dictionary = actor.get("sheet", {})
	var abilities: Dictionary = sheet.get("abilities", {"dex": 10})
	var dex_mod := Character.modifier(abilities, "dex")
	var equip: Dictionary = actor.get("equipment", {})
	var ac := 10 + dex_mod
	# Unarmored Defense for Barbarian (CON) / Monk (WIS) when no armor worn
	var armor_id: String = str(equip.get("armor", ""))
	if armor_id.is_empty() or armor_id not in items:
		var classes: Array = sheet.get("classes", [])
		for cls in classes:
			var cid := str(cls.get("id", ""))
			if cid == "barbarian":
				ac = maxi(ac, 10 + dex_mod + Character.modifier(abilities, "con"))
			elif cid == "monk" and str(equip.get("off_hand", "")).is_empty():
				ac = maxi(ac, 10 + dex_mod + Character.modifier(abilities, "wis"))
	else:
		var armor_tmpl := template(items[armor_id])
		var base_ac := int(armor_tmpl.get("base_ac", 10))
		var dex_cap := int(armor_tmpl.get("dex_cap", 99))
		ac = base_ac + mini(dex_mod, dex_cap)
	var off_id: String = str(equip.get("off_hand", ""))
	if not off_id.is_empty() and off_id in items:
		var off_tmpl := template(items[off_id])
		if off_tmpl.get("category") == "shield":
			ac += int(off_tmpl.get("ac_bonus", 2))
	for slot in SLOTS:
		var iid: String = str(equip.get(slot, ""))
		if iid.is_empty() or iid not in items:
			continue
		var inst: Dictionary = items[iid]
		var tmpl := template(inst)
		ac += int(tmpl.get("bonuses", {}).get("ac", 0))
		ac += int(inst.get("bonuses", {}).get("ac", 0))
	return ac

static func attack_profile(actor: Dictionary, items: Dictionary, slot := "main_hand") -> Dictionary:
	var sheet: Dictionary = actor.get("sheet", {})
	var abilities: Dictionary = sheet.get("abilities", {"str": 10, "dex": 10})
	var level := maxi(1, int(sheet.get("level", 1)))
	var prof := Character.proficiency(level)
	var prof_weapons: Array = sheet.get("proficiencies", {}).get("weapons", [])
	var equip: Dictionary = actor.get("equipment", {})
	var iid: String = str(equip.get(slot, ""))
	if iid.is_empty() or iid not in items:
		# Unarmed strike
		var str_mod := Character.modifier(abilities, "str")
		return {
			"name": "Unarmed Strike", "ability": "str", "proficient": true,
			"attack_bonus": str_mod + prof, "dice": [1, 1], "damage_bonus": str_mod,
			"damage_type": "bludgeoning", "range": [1, 1], "properties": []
		}
	var inst: Dictionary = items[iid]
	var tmpl := template(inst)
	var props: Array = tmpl.get("properties", [])
	var kind: String = str(tmpl.get("kind", "melee"))
	var ability := "dex" if kind == "ranged" else "str"
	if "finesse" in props:
		var sm := Character.modifier(abilities, "str")
		var dm := Character.modifier(abilities, "dex")
		ability = "dex" if dm >= sm else "str"
	var mod := Character.modifier(abilities, ability)
	var group: String = str(tmpl.get("group", "simple"))
	var proficient: bool = group in prof_weapons or str(inst.catalog_id) in prof_weapons
	var magic_atk := int(inst.get("bonuses", {}).get("attack", 0)) + int(tmpl.get("bonuses", {}).get("attack", 0))
	var magic_dmg := int(inst.get("bonuses", {}).get("damage", 0)) + int(tmpl.get("bonuses", {}).get("damage", 0))
	var dice: Array = tmpl.get("dice", [1, 4]).duplicate()
	if "versatile" in props and slot == "main_hand" and str(equip.get("off_hand", "")).is_empty() and tmpl.has("versatile_dice"):
		dice = tmpl.versatile_dice.duplicate()
	return {
		"name": str(inst.name),
		"ability": ability,
		"proficient": proficient,
		"attack_bonus": mod + (prof if proficient else 0) + magic_atk,
		"dice": dice,
		"damage_bonus": mod + magic_dmg,
		"damage_type": str(tmpl.get("damage_type", "bludgeoning")),
		"range": tmpl.get("range", [1, 1]).duplicate(),
		"properties": props.duplicate()
	}

static func carry_weight(actor: Dictionary, items: Dictionary) -> float:
	var total := 0.0
	var seen := {}
	for slot in SLOTS:
		var iid: String = str(actor.get("equipment", {}).get(slot, ""))
		if not iid.is_empty() and iid in items and iid not in seen:
			seen[iid] = true
			var inst: Dictionary = items[iid]
			total += float(inst.get("weight", 0.0)) * int(inst.get("qty", 1))
	for iid in actor.get("inventory", []):
		if iid is String and iid in items and iid not in seen:
			seen[iid] = true
			var inst: Dictionary = items[iid]
			total += float(inst.get("weight", 0.0)) * int(inst.get("qty", 1))
	return snappedf(total, 0.01)

static func carry_capacity(actor: Dictionary) -> float:
	var str_score := int(actor.get("sheet", {}).get("abilities", {}).get("str", 10))
	return float(maxi(1, str_score) * 15)

static func is_encumbered(actor: Dictionary, items: Dictionary) -> bool:
	return carry_weight(actor, items) > carry_capacity(actor)
