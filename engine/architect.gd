extends RefCounted

const Board = preload("res://game/board.gd")
const RELIEFS = ["flat", "plateau", "cliffs"]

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
	"crypt":     ["crypt", "reliquary", "sarcophagi", "sarcophagus", "tomb", "barrow", "vault", "catacomb", "ossuary", "mausoleum", "cellar", "basement", "cave", "cavern", "chamber", "attic", "upstairs"],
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
	if not bp is Dictionary or (bp.has("relief") and bp.relief not in RELIEFS):
		return false
	var size: int = bp.size() - int(bp.has("relief"))
	if size not in [6,8]:
		return false
	var ok: bool = bp.get("archetype") in ARCHETYPES \
		and bp.get("indoors") is bool \
		and bp.get("floor") in FLOORS \
		and bp.get("lighting") in LIGHTINGS \
		and bp.get("furniture") in FURNITURES \
		and bp.get("ambient") in AMBIENTS
	if not ok:
		return false
	if size == 8:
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
	var name_tokens := _words(place_name)
	var desc_tokens := _words(description)
	var chosen := "crypt" if not name_tokens.is_empty() and name_tokens[-1] in ["cellar","basement","cave","cavern","chamber","attic","upstairs"] else ""
	var arch_order := ["tavern", "alchemist", "forge", "crypt", "temple", "prison", "sewer", "graveyard", "library", "castle", "market", "harbor", "camp"]
	for tok_set in [name_tokens, desc_tokens]:
		if chosen:
			break
		for arch in arch_order:
			for word in KEYWORDS[arch]:
				if word in tok_set:
					chosen = arch
					break
			if chosen:
				break
	var tokens := _words(place_name + " " + description)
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
	if bp.layout in ["terraces","passage"] and not bp.indoors:
		bp.relief = "cliffs"
	elif not bp.indoors:
		bp.relief = "plateau"
	return bp

static func design(place_name: String, description: String, biome: String, site_id: String, models) -> Dictionary:
	var fallback := infer(place_name, description, biome, site_id)
	if not models:
		return fallback
	var proposal = await models.structured("""Classify this RPG location into an architectural blueprint JSON with these nine keys:
archetype: one of %s
indoors: boolean (true for rooms/halls/taverns/crypts/libraries/forges, false for open outdoors)
floor: one of %s
lighting: one of %s
furniture: one of %s
ambient: one of %s
layout: one of %s (hall=compact room, chambers=multi-room dungeon/vault, courtyard=open square/plaza, passage=winding gorge/bridge/corridor, forks/terraces/isles=sprawling wilderness)
scale: one of %s (compact=cozy/tight, medium=moderate, sprawling=vast)
relief: one of %s (level ground, a low raised terrace, or a cliff with stairs and a climb)
Place: %s
Biome: %s
Description: %s""" % [ARCHETYPES, FLOORS, LIGHTINGS, FURNITURES, AMBIENTS, LAYOUTS, SCALES, RELIEFS, place_name, biome, description])
	if valid(proposal):
		return proposal
	return fallback

static func raise_terrain(scene: Dictionary, bp: Dictionary):
	var relief: String = bp.get("relief","flat")
	if relief == "flat" or not scene.has("shape") or scene.has("elevation"):
		return
	var baseline := Board.distances(scene,56)
	var reserved := Board.perimeter_tiles(scene) + [56,scene.gate,scene.keeper,scene.relic]
	for center in range(108,Board.count(scene)):
		if center not in baseline or center in reserved:
			continue
		var plateau := [center]
		for tile in Board.neighbors(scene,center):
			if tile in baseline and tile not in reserved and tile >= 108:
				plateau.append(tile)
		if plateau.size() < 3:
			continue
		var levels := []
		levels.resize(Board.count(scene))
		levels.fill(0)
		var edges := []
		for tile in plateau:
			levels[tile] = 10 if relief == "cliffs" else 5
			for neighbor in Board.neighbors(scene,tile):
				if neighbor not in plateau and neighbor in baseline:
					var feature := "stairs" if edges.is_empty() else ("climb" if edges.size() == 1 else "ledge")
					edges.append([tile,neighbor,feature])
		if edges.size() < 3:
			continue
		scene.elevation = levels
		scene.edges = edges
		if Board.distances(scene,56).size() == baseline.size() and restore_return_routes(scene):
			return
		scene.erase("elevation")
		scene.erase("edges")

static func restore_return_routes(scene: Dictionary) -> bool:
	if not scene.has("shape") or not scene.has("elevation"):
		return true
	var geo = Board.geometry(scene)
	var rooms: Array = scene.get("rooms",[])
	var outbound := Board.distances(scene,56)
	while true:
		var inbound: Dictionary = geo.flood(56,scene.rocks,rooms,-1,-1,{},
			func(a,b): return Board.step_cost(scene,b,a))
		if outbound.keys().all(func(tile): return tile in inbound):
			return true
		var opened := false
		for edge in scene.get("edges",[]):
			if edge[2] != "ledge":
				continue
			var low: int = edge[0] if Board.elevation(scene,edge[0]) < Board.elevation(scene,edge[1]) else edge[1]
			var high: int = edge[1] if low == edge[0] else edge[0]
			if low in outbound and low not in inbound and high in inbound and geo.allows_room_edge(low,high,rooms):
				edge[2] = "climb"
				opened = true
				break
		if not opened:
			return false
	return false

static func feature_kinds(bp: Dictionary) -> Array:
	var arch: String = bp.get("archetype", "wilds")
	match arch:
		"tavern":
			return ["notice_board","fallen","cellar_door","bar_counter","hearth","keg_rack"]
		"crypt":
			return ["sarcophagus","bone_pile","lever","portcullis","trap","locked","secret"]
		"library":
			return ["bookshelf","lectern","scroll_rack","orrery","mirror","locked","secret"]
		"forge":
			return ["anvil_block","furnace","quench_trough","weapon_rack","ore_cart","locked","lever"]
		"castle":
			return ["armor_stand","weapon_rack","hearth","lectern","portcullis","locked","secret"]
		"market":
			return ["merchant_cart","notice_board","lantern_post","fountain","keg_rack","locked","fallen"]
		"harbor":
			return ["mooring_post","rowboat","lantern_post","bell_frame","merchant_cart","locked","secret"]
		"temple":
			return ["fountain","statue","lectern","brazier_urn","bell_frame","sarcophagus","secret"]
		"alchemist":
			return ["alchemy_table","orrery","bookshelf","runic_circle","mirror","locked","cellar_door"]
		"sewer":
			return ["portcullis","lever","spring","bone_pile","mushroom_ring","locked","secret"]
		"prison":
			return ["iron_maiden","gibbet","portcullis","lever","bone_pile","locked","cellar_door"]
		"graveyard":
			return ["grave_marker","sarcophagus","statue","gibbet","fountain","fallen","secret"]
		"camp":
			return ["tent","camp_cauldron","weapon_rack","keg_rack","gallows","locked","fallen"]
		_:
			return ["standing_stone","mushroom_ring","hollow_stump","camp_cauldron","grave_marker","spring","fallen"]

static func prop_name(bp: Dictionary, kind: String) -> String:
	var pack: Dictionary = PROP_PACKS.get(bp.get("archetype", ""), {})
	return pack.get(kind, "")
