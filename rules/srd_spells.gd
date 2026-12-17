extends RefCounted

# Data-driven SRD 5.1/5.2 (CC-BY-4.0) Spell Catalog (Cantrips + Tiers 1-6).
# Covers tactical combat spells, AoE templates, Concentration, Reactions,
# surfaces, and out-of-combat utility/social spells.

# Prepared tactical techniques retain their save IDs and distinct combat effects.
# Exploration uses the SRD spell records below. Both charge the same character slots.
const COMBAT_DESCRIPTIONS = {
	"shimmer":"3d4 + 3 guaranteed magic damage in range",
	"ward":"Halve each ally’s next hit",
	"renew":"Heal weakest ally 2d8 + 2",
	"bless":"Grant allies +1d4 to attacks and saves",
	"frostbite":"CON save: 2d6 cold damage and chill foe",
	"firebolt":"2d10 fire damage and ignite foe (1d4/turn)",
	"entangle":"STR save: restrain foe (speed 0, advantage to hit)",
	"radiance":"2d6 radiant damage and heal weakest ally 1d6",
	"ice_lance":"Level 2 · 4d6 cold damage and Chill; CON save halves the damage and prevents Chill.",
	"restoration":"Level 2 · Heal the weakest ally 3d8 + 4 and clear poison and fear.",
	"oathshield":"Level 2 · Ward and Bless every conscious ally.",
	"chain_lightning":"Level 3 · 5d6 lightning damage to up to three visible foes; DEX save halves.",
	"mass_mend":"Level 3 · Restore 2d8 + 4 HP to each ally who has not fallen.",
	"gravity_well":"Level 4 · 6d6 damage and knock visible foes prone; STR save halves and prevents Prone.",
	"dawn_aegis":"Level 4 · Heal each ally who has not fallen for 3d8 + 4 and Ward them."
}
const SPELL_TIERS = {"ice_lance":2,"restoration":2,"oathshield":2,"chain_lightning":3,"mass_mend":3,"gravity_well":4,"dawn_aegis":4}
const OFFENSIVE_SPELLS = ["shimmer","frostbite","firebolt","entangle","radiance","ice_lance","chain_lightning","gravity_well"]
const SPELLBOOK = {
	"Mage":["shimmer","ward","frostbite","firebolt","ice_lance","chain_lightning","gravity_well"],
	"Healer":["ward","renew","bless","entangle","radiance","restoration","mass_mend","dawn_aegis"],
	"Paladin":["ward","bless","radiance","oathshield"]
}

const SAVES = {"frostbite":"con","entangle":"str","ice_lance":"con","gravity_well":"str","chain_lightning":"dex","burst":"dex"}
const COMBAT_ALIASES = {"fire_bolt":"firebolt"}

const SPELLS = {
	# --- Cantrips (Tier 0) ---
	"fire_bolt": {
		"name": "Fire Bolt", "tier": 0, "casting_time": "action", "range_hex": 24,
		"aoe": "none", "aoe_radius": 0, "concentration": false,
		"mode": "attack", "damage_dice": [1, 10], "damage_type": "fire", "element": "fire",
		"classes": ["sorcerer", "wizard"]
	},
	"ray_of_frost": {
		"name": "Ray of Frost", "tier": 0, "casting_time": "action", "range_hex": 12,
		"aoe": "none", "aoe_radius": 0, "concentration": false,
		"mode": "attack", "damage_dice": [1, 8], "damage_type": "cold", "element": "cold", "condition": "Chilled",
		"classes": ["sorcerer", "wizard"]
	},
	"sacred_flame": {
		"name": "Sacred Flame", "tier": 0, "casting_time": "action", "range_hex": 12,
		"aoe": "none", "aoe_radius": 0, "concentration": false,
		"mode": "save", "save": "dex", "damage_dice": [1, 8], "damage_type": "radiant",
		"classes": ["cleric"]
	},
	"eldritch_blast": {
		"name": "Eldritch Blast", "tier": 0, "casting_time": "action", "range_hex": 24,
		"aoe": "none", "aoe_radius": 0, "concentration": false,
		"mode": "attack", "damage_dice": [1, 10], "damage_type": "force",
		"classes": ["warlock"]
	},
	"guidance": {
		"name": "Guidance", "tier": 0, "casting_time": "action", "range_hex": 1,
		"aoe": "none", "aoe_radius": 0, "concentration": true,
		"mode": "utility", "utility": "guidance", "condition": "Guided",
		"classes": ["cleric", "druid"]
	},
	"light": {
		"name": "Light", "tier": 0, "casting_time": "action", "range_hex": 1,
		"aoe": "none", "aoe_radius": 0, "concentration": false,
		"mode": "utility", "utility": "light",
		"classes": ["bard", "cleric", "sorcerer", "wizard"]
	},
	"mage_hand": {
		"name": "Mage Hand", "tier": 0, "casting_time": "action", "range_hex": 6,
		"aoe": "none", "aoe_radius": 0, "concentration": false,
		"mode": "utility", "utility": "mage_hand",
		"classes": ["bard", "sorcerer", "warlock", "wizard"]
	},
	"minor_illusion": {
		"name": "Minor Illusion", "tier": 0, "casting_time": "action", "range_hex": 6,
		"aoe": "none", "aoe_radius": 0, "concentration": false,
		"mode": "utility", "utility": "distract",
		"classes": ["bard", "sorcerer", "warlock", "wizard"]
	},
	# --- Tier 1 ---
	"magic_missile": {
		"name": "Magic Missile", "tier": 1, "casting_time": "action", "range_hex": 24,
		"aoe": "none", "aoe_radius": 0, "concentration": false,
		"mode": "auto", "damage_dice": [3, 4], "damage_flat": 3, "damage_type": "force",
		"classes": ["sorcerer", "wizard"]
	},
	"shield": {
		"name": "Shield", "tier": 1, "casting_time": "reaction", "range_hex": 0,
		"aoe": "none", "aoe_radius": 0, "concentration": false,
		"mode": "reaction_ac", "ac_bonus": 5,
		"classes": ["sorcerer", "wizard"]
	},
	"healing_word": {
		"name": "Healing Word", "tier": 1, "casting_time": "bonus_action", "range_hex": 12,
		"aoe": "none", "aoe_radius": 0, "concentration": false,
		"mode": "heal", "heal_dice": [1, 4], "add_spell_mod": true,
		"classes": ["bard", "cleric", "druid"]
	},
	"cure_wounds": {
		"name": "Cure Wounds", "tier": 1, "casting_time": "action", "range_hex": 1,
		"aoe": "none", "aoe_radius": 0, "concentration": false,
		"mode": "heal", "heal_dice": [1, 8], "add_spell_mod": true,
		"classes": ["bard", "cleric", "druid", "paladin", "ranger"]
	},
	"bless": {
		"name": "Bless", "tier": 1, "casting_time": "action", "range_hex": 6,
		"aoe": "sphere", "aoe_radius": 2, "concentration": true,
		"mode": "buff", "condition": "Blessed",
		"classes": ["cleric", "paladin"]
	},
	"grease": {
		"name": "Grease", "tier": 1, "casting_time": "action", "range_hex": 12,
		"aoe": "sphere", "aoe_radius": 1, "concentration": false,
		"mode": "surface", "surface": "oil", "save": "dex", "condition": "Prone",
		"classes": ["wizard"]
	},
	"fog_cloud": {
		"name": "Fog Cloud", "tier": 1, "casting_time": "action", "range_hex": 24,
		"aoe": "sphere", "aoe_radius": 2, "concentration": true,
		"mode": "surface", "surface": "fog",
		"classes": ["druid", "ranger", "sorcerer", "wizard"]
	},
	"burning_hands": {
		"name": "Burning Hands", "tier": 1, "casting_time": "action", "range_hex": 3,
		"aoe": "cone", "aoe_radius": 2, "concentration": false,
		"mode": "save", "save": "dex", "half_on_save": true, "damage_dice": [3, 6], "damage_type": "fire", "element": "fire",
		"classes": ["sorcerer", "wizard"]
	},
	"thunderwave": {
		"name": "Thunderwave", "tier": 1, "casting_time": "action", "range_hex": 1,
		"aoe": "sphere", "aoe_radius": 1, "concentration": false,
		"mode": "save", "save": "con", "half_on_save": true, "damage_dice": [2, 8], "damage_type": "thunder", "push": 2,
		"classes": ["bard", "druid", "sorcerer", "wizard"]
	},
	"charm_person": {
		"name": "Charm Person", "tier": 1, "casting_time": "action", "range_hex": 6,
		"aoe": "none", "aoe_radius": 0, "concentration": false,
		"mode": "save", "save": "wis", "condition": "Charmed",
		"classes": ["bard", "druid", "sorcerer", "warlock", "wizard"]
	},
	# --- Tier 2 ---
	"misty_step": {
		"name": "Misty Step", "tier": 2, "casting_time": "bonus_action", "range_hex": 6,
		"aoe": "none", "aoe_radius": 0, "concentration": false,
		"mode": "teleport",
		"classes": ["sorcerer", "warlock", "wizard"]
	},
	"hold_person": {
		"name": "Hold Person", "tier": 2, "casting_time": "action", "range_hex": 12,
		"aoe": "none", "aoe_radius": 0, "concentration": true,
		"mode": "save", "save": "wis", "condition": "Paralyzed",
		"classes": ["bard", "cleric", "druid", "sorcerer", "warlock", "wizard"]
	},
	"invisibility": {
		"name": "Invisibility", "tier": 2, "casting_time": "action", "range_hex": 1,
		"aoe": "none", "aoe_radius": 0, "concentration": true,
		"mode": "utility", "utility": "invisibility", "condition": "Invisible",
		"classes": ["bard", "sorcerer", "warlock", "wizard"]
	},
	"knock": {
		"name": "Knock", "tier": 2, "casting_time": "action", "range_hex": 12,
		"aoe": "none", "aoe_radius": 0, "concentration": false,
		"mode": "utility", "utility": "unlock",
		"classes": ["bard", "sorcerer", "wizard"]
	},
	"darkness": {
		"name": "Darkness", "tier": 2, "casting_time": "action", "range_hex": 12,
		"aoe": "sphere", "aoe_radius": 2, "concentration": true,
		"mode": "surface", "surface": "darkness",
		"classes": ["sorcerer", "warlock", "wizard"]
	},
	"web": {
		"name": "Web", "tier": 2, "casting_time": "action", "range_hex": 12,
		"aoe": "sphere", "aoe_radius": 2, "concentration": true,
		"mode": "surface", "surface": "web", "save": "dex", "condition": "Restrained",
		"classes": ["sorcerer", "wizard"]
	},
	# --- Tier 3 ---
	"fireball": {
		"name": "Fireball", "tier": 3, "casting_time": "action", "range_hex": 30,
		"aoe": "sphere", "aoe_radius": 2, "concentration": false,
		"mode": "save", "save": "dex", "half_on_save": true, "damage_dice": [8, 6], "damage_type": "fire", "element": "fire",
		"classes": ["sorcerer", "wizard"]
	},
	"lightning_bolt": {
		"name": "Lightning Bolt", "tier": 3, "casting_time": "action", "range_hex": 20,
		"aoe": "line", "aoe_radius": 4, "concentration": false,
		"mode": "save", "save": "dex", "half_on_save": true, "damage_dice": [8, 6], "damage_type": "lightning", "element": "lightning",
		"classes": ["sorcerer", "wizard"]
	},
	"counterspell": {
		"name": "Counterspell", "tier": 3, "casting_time": "reaction", "range_hex": 12,
		"aoe": "none", "aoe_radius": 0, "concentration": false,
		"mode": "reaction_counter",
		"classes": ["sorcerer", "warlock", "wizard"]
	},
	"revivify": {
		"name": "Revivify", "tier": 3, "casting_time": "action", "range_hex": 1,
		"aoe": "none", "aoe_radius": 0, "concentration": false,
		"mode": "revive",
		"classes": ["cleric", "paladin"]
	},
	# --- Tiers 4-6 ---
	"cone_of_cold": {
		"name": "Cone of Cold", "tier": 5, "casting_time": "action", "range_hex": 12,
		"aoe": "cone", "aoe_radius": 3, "concentration": false,
		"mode": "save", "save": "con", "half_on_save": true, "damage_dice": [8, 8], "damage_type": "cold", "element": "cold",
		"classes": ["sorcerer", "wizard"]
	},
	"chain_lightning": {
		"name": "Chain Lightning", "tier": 6, "casting_time": "action", "range_hex": 30,
		"aoe": "sphere", "aoe_radius": 3, "concentration": false,
		"mode": "save", "save": "dex", "half_on_save": true, "damage_dice": [10, 8], "damage_type": "lightning", "element": "lightning",
		"classes": ["sorcerer", "wizard"]
	}
}

static func get_spell(spell_id: String) -> Dictionary:
	return SPELLS.get(spell_id, {})

static func combat_action(id: String) -> String:
	return COMBAT_ALIASES.get(id,id)

static func combat_tier(id: String) -> int:
	var op := combat_action(id)
	if op not in COMBAT_DESCRIPTIONS:
		return 0
	return SPELL_TIERS.get(op,SPELLS.get(op,{}).get("tier",1))
