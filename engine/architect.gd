extends RefCounted

# Procedural Area Blueprint & Archetype Engine.
# Converts Base-Model prose (via Instruct model or deterministic fallback) into
# a validated, persistent architectural blueprint that drives floor materials,
# perimeter walls, doorways, furniture kits, lighting, ambience, and prop sets.

const ARCHETYPES = ["tavern", "crypt", "library", "forge", "castle", "market", "harbor", "wilds", "temple", "alchemist", "sewer", "prison", "graveyard", "camp"]
const FLOORS = ["oak", "flagstone", "cobble", "basalt", "moss", "snow", "timber", "marble", "slate", "brick", "dirt", "sand"]
const LIGHTINGS = ["hearth", "torch", "moonlit", "ember", "daylight", "arcane"]
const FURNITURES = ["tavern_tables", "sarcophagi", "bookshelves", "anvils", "columns", "stalls", "crates", "boulders", "pews", "alchemy_benches", "sewer_grates", "cages", "headstones", "palisades"]
const AMBIENTS = ["sparks", "dust", "mist", "embers", "snow", "fireflies"]
const LAYOUTS = ["hall", "chambers", "courtyard", "passage", "forks", "terraces", "isles"]
const SCALES = ["compact", "medium", "sprawling"]
const LAYOUT_SHAPES = {"forks":1, "terraces":2, "isles":3, "hall":4, "chambers":5, "courtyard":6, "passage":7}
const SCALE_OBSTACLES = {"compact":13, "medium":19, "sprawling":26}

const DEFAULTS = {
	"tavern":    {"archetype":"tavern",    "indoors":true,  "floor":"oak",       "lighting":"hearth",  "furniture":"tavern_tables",   "ambient":"sparks",    "layout":"hall",      "scale":"compact"},
	"crypt":     {"archetype":"crypt",     "indoors":true,  "floor":"flagstone", "lighting":"torch",   "furniture":"sarcophagi",      "ambient":"dust",      "layout":"chambers",  "scale":"medium"},
	"library":   {"archetype":"library",   "indoors":true,  "floor":"oak",       "lighting":"torch",   "furniture":"bookshelves",     "ambient":"dust",      "layout":"hall",      "scale":"compact"},
	"forge":     {"archetype":"forge",     "indoors":true,  "floor":"basalt",    "lighting":"ember",   "furniture":"anvils",          "ambient":"embers",    "layout":"chambers",  "scale":"medium"},
	"castle":    {"archetype":"castle",    "indoors":true,  "floor":"flagstone", "lighting":"moonlit", "furniture":"columns",         "ambient":"dust",      "layout":"chambers",  "scale":"medium"},
	"market":    {"archetype":"market",    "indoors":false, "floor":"cobble",    "lighting":"torch",   "furniture":"stalls",          "ambient":"sparks",    "layout":"courtyard", "scale":"medium"},
	"harbor":    {"archetype":"harbor",    "indoors":false, "floor":"timber",    "lighting":"torch",   "furniture":"crates",          "ambient":"mist",      "layout":"courtyard", "scale":"medium"},
	"wilds":     {"archetype":"wilds",     "indoors":false, "floor":"moss",      "lighting":"moonlit", "furniture":"boulders",        "ambient":"fireflies", "layout":"forks",     "scale":"sprawling"},
	"temple":    {"archetype":"temple",    "indoors":true,  "floor":"marble",    "lighting":"hearth",  "furniture":"pews",            "ambient":"dust",      "layout":"hall",      "scale":"medium"},
	"alchemist": {"archetype":"alchemist", "indoors":true,  "floor":"slate",     "lighting":"arcane",  "furniture":"alchemy_benches", "ambient":"sparks",    "layout":"hall",      "scale":"compact"},
	"sewer":     {"archetype":"sewer",     "indoors":true,  "floor":"brick",     "lighting":"torch",   "furniture":"sewer_grates",    "ambient":"mist",      "layout":"passage",   "scale":"medium"},
	"prison":    {"archetype":"prison",    "indoors":true,  "floor":"flagstone", "lighting":"torch",   "furniture":"cages",           "ambient":"dust",      "layout":"chambers",  "scale":"medium"},
	"graveyard": {"archetype":"graveyard", "indoors":false, "floor":"dirt",      "lighting":"moonlit", "furniture":"headstones",      "ambient":"mist",      "layout":"courtyard", "scale":"sprawling"},
	"camp":      {"archetype":"camp",      "indoors":false, "floor":"dirt",      "lighting":"hearth",  "furniture":"palisades",       "ambient":"embers",    "layout":"courtyard", "scale":"medium"}
}

const KEYWORDS = {
	"tavern":    ["tavern", "inn", "taproom", "tankard", "tankards", "alehouse", "pub", "saloon", "tavernkeep"],
	"crypt":     ["crypt", "reliquary", "sarcophagi", "sarcophagus", "tomb", "barrow", "vault", "catacomb", "ossuary", "mausoleum"],
	"library":   ["archive", "library", "shelves", "ledger", "chronicle", "lectern", "tome", "scriptorium", "observatory", "bookshelves"],
	"forge":     ["forge", "foundry", "bellows", "anvil", "furnace", "slag", "smith", "smelter", "khaz"],
	"castle":    ["castle", "keep", "hall", "watchtower", "citadel", "fortress", "battlement", "throne", "hoarfrost"],
	"market":    ["market", "bazaar", "square", "stalls", "caravan", "merchant", "plaza"],
	"harbor":    ["quay", "harbor", "dock", "pier", "ferry", "landing", "wharf", "port", "mooring"],
	"temple":    ["temple", "abbey", "chapel", "cathedral", "sanctuary", "monastery", "cloister", "altar", "shrine"],
	"alchemist": ["alchemist", "apothecary", "laboratory", "lab", "workshop", "sanctum", "tower", "wizard", "mage"],
	"sewer":     ["sewer", "cistern", "canal", "drain", "sluice", "aqueduct", "underdrain", "culvert"],
	"prison":    ["prison", "gaol", "jail", "dungeon", "cell", "cells", "stockade", "oubliette"],
	"graveyard": ["graveyard", "cemetery", "churchyard", "burial", "graves", "headstone", "barrowfield"],
	"camp":      ["camp", "encampment", "outpost", "bivouac", "bandit", "palisade", "raider"]
}

const PROP_PACKS = {
	"tavern": {
		"cache":"Quartermaster's crate", "shrine":"Hearth-shrine", "fire":"Roaring hearth",
		"ruin":"Notice board", "tree":"Hanging herb rack", "crystal":"Curio shelf",
		"tent":"Hearthside alcove", "trap":"Loose floorboard", "locked":"Cellar strongbox",
		"fallen":"Wounded road-scout", "spring":"Taproom bar", "secret":"Corner booth whispers",
		"banner":"War-map table"
	},
	"crypt": {
		"cache":"Offering coffer", "shrine":"Funerary altar", "fire":"Sooty brazier",
		"ruin":"Epitaph arch", "tree":"Pale cave-root", "crystal":"Soul-quartz vein",
		"tent":"Dry alcove", "trap":"Pressure plate", "locked":"Sealed reliquary",
		"fallen":"Fallen tomb-raider", "spring":"Whispering font", "secret":"Hollow wall-niche",
		"banner":"Tattered burial-shroud"
	},
	"library": {
		"cache":"Scroll chest", "shrine":"Ink-stained lectern", "fire":"Brass lamp-stand",
		"ruin":"Cataloged mural", "tree":"Pressed herbarium", "crystal":"Prism lens",
		"tent":"Reading nook", "trap":"Warded drawer", "locked":"Chained grimoire case",
		"fallen":"Collapsed scholar", "spring":"Wash-basin", "secret":"False bookcase",
		"banner":"Guild tapestry"
	},
	"forge": {
		"cache":"Dwarven lockbox", "shrine":"Forge altar", "fire":"Slag brazier",
		"ruin":"Khaz-Vorn relief", "tree":"Ash-root bundle", "crystal":"Ember vein",
		"tent":"Smith's shelter", "trap":"Steam-vent trap", "locked":"Rune-sealed vault",
		"fallen":"Fallen delver", "spring":"Cooling trough", "secret":"False basalt slab",
		"banner":"Broken rune-anvil"
	},
	"castle": {
		"cache":"Armory chest", "shrine":"Chapel niche", "fire":"Wall brazier",
		"ruin":"Heraldic lintel", "tree":"Potted winter-herb", "crystal":"Rime-lit sconce",
		"tent":"Guard's pallet", "trap":"Portcullis tripwire", "locked":"Iron-bound treasury",
		"fallen":"Frozen watchman", "spring":"Cistern well", "secret":"Behind the tapestry",
		"banner":"Lord's war-standard"
	},
	"market": {
		"cache":"Merchant's trunk", "shrine":"Roadside shrine", "fire":"Camp brazier",
		"ruin":"Chalked guild-board", "tree":"Spice cart", "crystal":"Assayer's tray",
		"tent":"Sellsword's pavilion", "trap":"Cutpurse snare", "locked":"Factor's strongbox",
		"fallen":"Beaten courier", "spring":"Water-barrel", "secret":"Smuggler's drop",
		"banner":"Mercenary standard"
	}
}

static func valid(bp) -> bool:
	if not bp is Dictionary or bp.size() not in [6, 8]:
		return false
	var ok: bool = bp.get("archetype") in ARCHETYPES \
		and bp.get("indoors") is bool \
		and bp.get("floor") in FLOORS \
		and bp.get("lighting") in LIGHTINGS \
		and bp.get("furniture") in FURNITURES \
		and bp.get("ambient") in AMBIENTS
	if not ok:
		return false
	if bp.size() == 8:
		return bp.get("layout") in LAYOUTS and bp.get("scale") in SCALES
	return true

static func shape_id(bp: Dictionary) -> int:
	return LAYOUT_SHAPES.get(bp.get("layout", "forks"), 1)

static func obstacle_count(bp: Dictionary) -> int:
	return SCALE_OBSTACLES.get(bp.get("scale", "sprawling"), 26)

static func _words(text: String) -> PackedStringArray:
	var out := PackedStringArray()
	var current := ""
	for ch in text.to_lower():
		var code := ch.unicode_at(0)
		if (code >= 97 and code <= 122) or (code >= 48 and code <= 57):
			current += ch
		elif not current.is_empty():
			out.append(current)
			current = ""
	if not current.is_empty():
		out.append(current)
	return out

static func infer(place_name: String, description: String, biome := "", site_id := "") -> Dictionary:
	var tokens := _words(place_name + " " + description)
	var chosen := ""
	for arch in ["tavern", "crypt", "library", "forge", "castle", "temple", "alchemist", "sewer", "prison", "graveyard", "market", "harbor", "camp"]:
		for word in KEYWORDS[arch]:
			if word in tokens:
				chosen = arch
				break
		if chosen:
			break
	if not chosen:
		if site_id == "archive":
			chosen = "library"
		elif site_id == "quay":
			chosen = "harbor"
		else:
			chosen = "wilds"
	var bp: Dictionary = DEFAULTS[chosen].duplicate()
	if chosen == "wilds":
		match biome:
			"frost":
				bp.floor = "snow"
				bp.ambient = "snow"
			"ember":
				bp.floor = "basalt"
				bp.lighting = "ember"
				bp.ambient = "embers"
			_:
				bp.floor = "moss"
				bp.ambient = "fireflies"
		for word in ["chasm", "pass", "gorge", "bridge", "ridge", "causeway", "crag", "road", "tunnel"]:
			if word in tokens:
				bp.layout = "passage"
				bp.scale = "medium"
				break
		if bp.layout == "forks":
			for word in ["mire", "marsh", "fen", "swamp", "bog", "isle", "island", "pool", "gallowmire"]:
				if word in tokens:
					bp.layout = "isles"
					break
		if bp.layout == "forks":
			for word in ["cliff", "terrace", "step", "menhir", "menhirs"]:
				if word in tokens:
					bp.layout = "terraces"
					break
	elif biome == "frost" and not bp.indoors:
		bp.ambient = "snow"
	elif biome == "ember" and not bp.indoors:
		bp.ambient = "embers"
	return bp

static func design(place_name: String, description: String, biome: String, site_id: String, models) -> Dictionary:
	var fallback := infer(place_name, description, biome, site_id)
	if not models:
		return fallback
	var proposal = await models.structured("""Classify this RPG location into an architectural blueprint JSON with exactly eight keys:
archetype: one of %s
indoors: boolean (true for rooms/halls/taverns/crypts/libraries/forges, false for open outdoors)
floor: one of %s
lighting: one of %s
furniture: one of %s
ambient: one of %s
layout: one of %s (hall=compact room, chambers=multi-room dungeon/vault, courtyard=open square/plaza, passage=winding gorge/bridge/corridor, forks/terraces/isles=sprawling wilderness)
scale: one of %s (compact=cozy/tight, medium=moderate, sprawling=vast)
Place: %s
Biome: %s
Description: %s""" % [ARCHETYPES, FLOORS, LIGHTINGS, FURNITURES, AMBIENTS, LAYOUTS, SCALES, place_name, biome, description])
	if valid(proposal):
		return proposal
	return fallback

static func feature_kinds(bp: Dictionary) -> Array:
	var arch: String = bp.get("archetype", "wilds")
	match arch:
		"tavern":
			return ["hearth","bar_counter","keg_rack","notice_board","cellar_door","chandelier","bedroll","hanging_sign","locked","secret","fallen","cache","weapon_rack","banner","alchemy_table","mirror"]
		"crypt":
			return ["sarcophagus","bone_pile","blood_altar","brazier_urn","gibbet","lever","portcullis","statue","trap","locked","secret","fallen","shrine","ruin","crystal","cache"]
		"library":
			return ["bookshelf","lectern","scroll_rack","orrery","alchemy_table","mirror","runic_circle","chandelier","locked","secret","fallen","cache","ruin","banner","shrine","crystal"]
		"forge":
			return ["anvil_block","furnace","quench_trough","weapon_rack","armor_stand","ore_cart","brazier_urn","lever","trap","locked","secret","fallen","cache","crystal","banner","ruin"]
		"castle":
			return ["armor_stand","weapon_rack","chandelier","statue","portcullis","banner","hearth","lectern","lever","locked","secret","fallen","cache","fountain","mirror","bell_frame"]
		"market":
			return ["merchant_cart","lantern_post","notice_board","keg_rack","fountain","bell_frame","hanging_sign","camp_cauldron","locked","secret","fallen","cache","tent","shrine","banner","sundial"]
		"harbor":
			return ["mooring_post","rowboat","lantern_post","bell_frame","keg_rack","merchant_cart","cellar_door","camp_cauldron","trap","locked","secret","fallen","cache","spring","banner","ruin"]
		"temple":
			return ["shrine","fountain","statue","lectern","brazier_urn","chandelier","bell_frame","runic_circle","sarcophagus","scroll_rack","locked","secret","fallen","cache","banner","mirror"]
		"alchemist":
			return ["alchemy_table","orrery","bookshelf","runic_circle","mirror","crystal","scroll_rack","brazier_urn","trap","locked","secret","fallen","cache","lectern","hearth","cellar_door"]
		"sewer":
			return ["portcullis","lever","spring","bone_pile","mushroom_ring","spider_nest","cellar_door","brazier_urn","trap","locked","secret","fallen","cache","ruin","crystal","mooring_post"]
		"prison":
			return ["iron_maiden","gibbet","portcullis","lever","bone_pile","bedroll","weapon_rack","brazier_urn","trap","locked","secret","fallen","cache","notice_board","cellar_door","blood_altar"]
		"graveyard":
			return ["grave_marker","sarcophagus","statue","gibbet","fountain","hollow_stump","standing_stone","lantern_post","trap","locked","secret","fallen","bone_pile","shrine","ruin","mushroom_ring"]
		"camp":
			return ["tent","camp_cauldron","weapon_rack","keg_rack","bedroll","gallows","merchant_cart","banner","trap","locked","secret","fallen","cache","fire","totem","hollow_stump"]
		_:
			return ["standing_stone","mushroom_ring","hollow_stump","spider_nest","totem","camp_cauldron","grave_marker","sundial","cache","shrine","fire","ruin","tree","crystal","trap","spring"]

static func prop_name(bp: Dictionary, kind: String) -> String:
	var pack: Dictionary = PROP_PACKS.get(bp.get("archetype", ""), {})
	return pack.get(kind, "")
