extends RefCounted

const Reach = preload("res://game/reach.gd")
const Grid = preload("res://game/board.gd")
const Stories = preload("res://game/stories.gd")
const Sites = preload("res://game/sites.gd")
const Architect = preload("res://engine/architect.gd")
const OPEN_SIGNS = {"shelter":"A traveler has left fresh supplies under a shelter.","lanterns":"Lights mark a newly cleared trail.","silence":"The air is still. The usual sounds have fallen silent."}
const REGION = {
	"premise":"Two guilds dispute the last safe channel through Lantern Reach. Find four scraps of a survey to chart it before the tide turns.",
	"quay":"Rushlight Quay", "archive":"The Bell Archive", "fen":"The Glass Fen",
	"guild":"Reed Pilots", "rival":"Bell Wardens"
}
const SITES = {
	"court":"A landing where ferries wait for the tide gate.",
	"quay":"A fishing settlement on stilts. Two paths leave the dock, one for the archive and one for the fen.",
	"archive":"Inside the stone archive, tide marks climb a spiral of shelves.",
	"fen":"Reeds brush against a silver causeway. Eels trace black threads through the pools."
}
const CLUES = {
	"court":"A passenger's sketch marks the old mooring beneath the steps.",
	"quay":"A pilot offers a sounding chart in exchange for a copy of the completed survey.",
	"archive":"The surveyor hid a bell schedule inside the ledger's spine.",
	"fen":"Through the reeds you find the surveyor's final bearing carved into a post."
}
const SIGNS = {
	"shelter":"Someone has left a dry lean-to and a pot of warm broth.",
	"lanterns":"Fresh lanterns line the path toward the landing.",
	"silence":"The bell ropes hang slack. Nobody answers your call."
}

# Each crossing reserves both endpoint tiles before the far map exists.
static func _exits(world: Dictionary, id: String, scene := {}) -> Dictionary:
	# Story/sandbox campaigns use true outer-perimeter exits: the starting tavern
	# opens through one front door onto the nearby road/crossroads (quay), which
	# branches out to the other locations.
	if world.get("sandbox",false):
		var s_ref: Dictionary = scene
		if s_ref.is_empty() and id in world.get("places",{}) and world.places[id].has("away"):
			s_ref = world.places[id].away.scene
		if s_ref.has("shape"):
			match id:
				"court":
					return {"quay": Grid.perimeter_tile(s_ref, "north")}
				"quay":
					return {
						"court": Grid.perimeter_tile(s_ref, "south"),
						"archive": Grid.perimeter_tile(s_ref, "east"),
						"fen": Grid.perimeter_tile(s_ref, "west")
					}
				"archive":
					return {"quay": Grid.perimeter_tile(s_ref, "west")}
				"fen":
					return {"quay": Grid.perimeter_tile(s_ref, "east")}
		return {"court":{"quay":68},"quay":{"court":95,"archive":80,"fen":68},
			"archive":{"quay":68},"fen":{"quay":95}}[id]
	var east := 8 * (2 + int(world.gate) % 3)
	var west := 8 * (4 + int(world.gate) % 3)
	match id:
		"court":
			return {"quay":int(world.gate)}
		"quay":
			return {"court":56 + int(world.gate) % 8, "archive":east+7, "fen":west}
		"archive":
			return {"quay":east}
		"fen":
			return {"quay":west+7}
	return {}

static func _region_valid(value) -> bool:
	if not value is Dictionary or value.size() != REGION.size():
		return false
	for key in REGION:
		if not Reach.text_ok(value.get(key), 1200 if key == "premise" else 48):
			return false
	if value.guild == value.rival:
		return false
	return value.quay != value.archive and value.quay != value.fen and value.archive != value.fen

static func _place() -> Dictionary:
	return {"visits":1, "explored":false, "sign":"", "private_event":""}

const VISION = 5

static func _lit_tiles(s: Dictionary, radius := VISION) -> Array:
	var lit := {}
	var bp := _place_blueprint(s, s.world.id)
	if bp.get("archetype", "") == "tavern":
		return range(Grid.count(s.scene))
	var origins := []
	if s.get("party") is Dictionary and not s.party.is_empty():
		for m in s.party.values():
			if m.get("hp", 1) > 0:
				origins.append(int(m.at))
	else:
		origins.append(int(s.get("at", 56)))
	for origin in origins:
		for tile in Grid.distances(s.scene, origin, [], radius).keys():
			lit[int(tile)] = true
			for nb in Grid.neighbors(s.scene, int(tile)):
				lit[int(nb)] = true
	var out := lit.keys()
	out.sort()
	return out

static func reveal(s: Dictionary, radius := VISION):
	if not s.get("world") is Dictionary or not s.world.get("places") is Dictionary or s.world.id not in s.world.places:
		return
	var place: Dictionary = s.world.places[s.world.id]
	var known := {}
	for t in place.get("seen", []):
		known[int(t)] = true
	for t in _lit_tiles(s, radius):
		known[int(t)] = true
	var merged := known.keys()
	merged.sort()
	place.seen = merged

static func initialize(s: Dictionary, models) -> void:
	if s.has("world"):
		return
	var region = REGION.duplicate()
	if s.has("story"):
		var sites: Dictionary = s.story.sites
		region = {"premise":s.story.premise,"quay":sites.quay.name,"archive":sites.archive.name,
			"fen":sites.fen.name,"guild":sites.quay.npc,"rival":sites.archive.npc}
	elif models:
		var draft = await models.generate(false, """DM notes: A flooded valley. Two guilds compete to chart the safe ferry channel. There is a port, its indoor archive and a nearby marsh. Four pieces of a lost survey hold the answer.
Player: What trouble lies beyond the tide gate at %s?
DM:""" % s.scene.name)
		if Reach.text_ok(draft,1200):
			var proposal = await models.structured("""Write six JSON string fields for this valley. 'premise' is the public conflict over the four survey scraps in one sentence. 'quay' is a port name, 'archive' an archive name, 'fen' a marsh name, 'guild' and 'rival' two competing guild names. Keep names under 48 characters.
""" + draft)
			if _region_valid(proposal):
				region = proposal
	s.world = {"version":1, "id":"court", "arrival":56, "gate":int(s.scene.gate),
		"region":region, "places":{"court":_place()}, "court_name":s.scene.name}
	if s.has("story"):
		s.world.sandbox = true
	var biome: String = s.story.get("biome","") if s.has("story") else ""
	var desc: String = s.story.sites.court.description if s.has("story") else SITES.court
	var bp: Dictionary
	if s.has("story_blueprint") and Architect.valid(s.story_blueprint):
		bp = s.story_blueprint
		s.erase("story_blueprint")
	else:
		bp = await Architect.design(s.scene.name, desc, biome, "court", models if s.has("story") else null)
	s.world.places.court.blueprint = bp
	Sites.populate(s.scene,s.world.places.court,bp)
	if s.scene.has("shape"):
		reveal(s)

static func _name(world: Dictionary, id: String) -> String:
	return world.court_name if id == "court" else world.region[id]

static func _layout_ok(world: Dictionary, id: String, raw) -> bool:
	var scene := Reach.layout(raw)
	if scene.is_empty() or scene.name != _name(world,id):
		return false
	if world.get("sandbox",false):
		if not scene.has("shape") or scene.has("shore") or scene.has("rooms"):
			return false
	elif id == "court":
		return scene.gate == world.gate
	if scene.has("shore") or scene.has("rooms"):
		return false
	for cell in _exits(world,id,scene).values():
		if cell in [scene.keeper,scene.relic,scene.gate] or Grid.path(scene,56,cell).is_empty():
			return false
	return true

static func _generate(s: Dictionary, id: String, models) -> Dictionary:
	var world: Dictionary = s.world
	var title := _name(world,id)
	var desc: String = SITES[id]
	var layouts := {
		"quay":[9,12,18,30,45,51], "archive":[10,13,26,29,42,45], "fen":[11,16,21,30,41,44]
	}
	var scene := {"name":title, "keeper":19, "relic":37, "gate":5, "rocks":layouts[id]}
	if s.has("story"):
		desc = s.story.sites[id].description
	elif models:
		var prose = await models.generate(false, """DM notes: %s
%s. %s
Player: What do we see when we step into %s?
DM:""" % [world.region.premise,title,desc,title])
		if Reach.text_ok(prose,1200):
			var data = await models.structured("""Convert this description into an 8x8 room of staggered hexes in row-major tile order. Return integer keeper from [17,18,19], integer relic from [36,37,38], integer gate from [3,4,5], and rocks, an array of 4 to 7 obstacle IDs chosen from [9,11,13,20,22,26,28,30,34,41,43,45,51]. No other keys.
""" + prose)
			if data is Dictionary:
				data.name = title
				if _layout_ok(world,id,data):
					scene = Reach.layout(data)
					desc = prose.left(600)
	var biome: String = s.story.get("biome","") if s.has("story") else ""
	var bp := await Architect.design(title, desc, biome, id, models if s.has("story") else null)
	if s.scene.has("shape"):
		var shape: int = Architect.shape_id(bp) if s.has("story") else 1+(int(s.scene.shape)+world.places.size()-1)%3
		var limit: int = Architect.obstacle_count(bp) if s.has("story") else 26
		Sites.expand(scene, shape, limit)
	return {"scene":scene, "description":desc, "blueprint":bp}

static func _absence(s: Dictionary, id: String, models) -> String:
	var w: Dictionary = s.world
	var place: Dictionary = w.places[id]
	var elapsed := maxi(1,int(s.turn) - int(place.away.turn))
	var sign: String = ["shelter","lanterns","silence"][(elapsed + int(place.visits) + 1) % 3]
	var event := "After %d turns, the locals leave a sign of %s." % [elapsed,sign]
	if models:
		var motives := "The pilots of %s want to keep the ferry running. %s wants exclusive access." % [w.region.guild,w.region.rival]
		if s.has("story"):
			motives = s.story.sites[id].npc + " says: " + s.story.sites[id].goal
		var recent_text := "\n".join(s.journal.slice(-3)).right(900)
		var draft = await models.generate(false, """Private DM notes (gritty classic fantasy — concrete physical changes, weather, tracks, faction moves; 2-3 sentences):
%s
Region: %s
Local motives: %s
Previous offscreen event: %s
Recent public events:
%s
Location: %s. Gate open: %s. Threat cleared: %s. Explored: %s.
Table: The company has been away for %d turns. What happened here out of sight?
DM: """ % [s.notes,w.region.premise,motives,place.private_event,
			recent_text,_name(w,id),place.away.open,
			place.away.cleared,place.explored,elapsed])
		if Reach.text_ok(draft,1200):
			var data = await models.structured("""Select one outward effect that fits the private event. Return {"sign":"shelter"} for aid, {"sign":"lanterns"} for navigation or {"sign":"silence"} for danger. Do not include any prose.
""" + draft)
			if data is Dictionary and data.size() == 1 and data.get("sign") in SIGNS:
				event = draft
				sign = data.sign
	place.private_event = event
	place.sign = sign
	place.visits += 1
	var healed := false
	if sign == "shelter":
		for member in s.party.values():
			if member.get("hp",0) > 0 and member.hp < member.max_hp:
				member.hp += 1
				healed = true
	return "After %d turns away, you return to %s. %s%s" % [
		elapsed,_name(w,id),(OPEN_SIGNS if s.has("story") else SIGNS)[sign]," Each wounded, conscious traveler regains 1 HP." if healed else ""]

static func travel(s: Dictionary, destination: String, models) -> String:
	var w: Dictionary = s.world
	var origin: String = w.id
	var departures := _exits(w,origin,s.scene)
	if destination not in departures or s.at != departures[destination] or not s.open or not s.combat.is_empty():
		return ""
	var text: String
	var next: Dictionary
	if destination in w.places:
		text = await _absence(s,destination,models)
		next = w.places[destination].away
		w.places[destination].erase("away")
	else:
		var generated := await _generate(s,destination,models)
		next = {"scene":generated.scene, "open":true, "inventory":[], "cleared":false}
		text = "%s. %s" % [next.scene.name,generated.description]
		w.places[destination] = _place()
		var bp: Dictionary = generated.get("blueprint", Architect.infer(next.scene.name, generated.description, s.story.get("biome","") if s.has("story") else "", destination))
		w.places[destination].blueprint = bp
		Sites.populate(next.scene,w.places[destination],bp)
	w.places[origin].away = {"scene":s.scene, "open":s.open, "inventory":s.inventory,
		"cleared":s.cleared, "turn":s.turn}
	w.id = destination
	w.arrival = _exits(w,destination,next.scene)[origin]
	s.scene = Reach.layout(next.scene)
	s.open = next.open
	s.inventory = next.inventory
	s.cleared = next.cleared
	s.at = w.arrival
	for member in s.party.values():
		member.at = w.arrival
	if s.scene.has("shape"):
		reveal(s)
	return text

static func _found(w: Dictionary) -> int:
	return w.places.values().filter(func(p): return p.explored).size()

static func explore(s: Dictionary) -> String:
	var w: Dictionary = s.world
	if not s.combat.is_empty() or w.places[w.id].explored:
		return ""
	w.places[w.id].explored = true
	if s.scene.has("shape"):
		reveal(s, 9)
	if s.has("story"):
		var local: Dictionary = s.story.sites[w.id]
		return "%s You hear someone calling out. It is %s, the %s. “%s”" % [local.description,local.npc,local.role,local.goal]
	var count := _found(w)
	var text := "%s Survey scraps recovered %d/%d." % [CLUES[w.id],count,SITES.size()]
	if count == SITES.size():
		text += " You chart a safe passage. %s and %s agree to share the ferry route." % [w.region.guild,w.region.rival]
	return text

const PHASES = [
	{"id":"dawn", "label":"First Light", "tint":"f7d59c"},
	{"id":"day", "label":"High Tide", "tint":"9ae2d2"},
	{"id":"dusk", "label":"Amber Dusk", "tint":"f0a372"},
	{"id":"night", "label":"Lantern Watch", "tint":"8fa9e8"}
]

static func atmosphere(turn: int) -> Dictionary:
	return PHASES[(int(turn / 8) % PHASES.size() + PHASES.size()) % PHASES.size()]

static func _place_blueprint(s: Dictionary, id: String) -> Dictionary:
	var place: Dictionary = s.world.places[id]
	if place.has("blueprint") and Architect.valid(place.blueprint):
		return place.blueprint
	var biome: String = s.story.get("biome","") if s.has("story") else ""
	var desc: String = s.story.sites[id].description if s.has("story") and id in s.story.sites else SITES.get(id, "")
	var place_name: String = s.scene.name if id == s.world.id else _name(s.world, id)
	return Architect.infer(place_name, desc, biome, id)

static func public_view(s: Dictionary) -> Dictionary:
	var w: Dictionary = s.world
	var place: Dictionary = w.places[w.id]
	var exits := _exits(w,w.id,s.scene)
	var destinations := {}
	for id in exits:
		destinations[id] = _name(w,id)
	var bp := _place_blueprint(s, w.id)
	var seen: Array = place.get("seen", []) if s.scene.has("shape") else []
	var lit: Array = _lit_tiles(s) if not seen.is_empty() else []
	return {"id":w.id, "arrival":int(w.arrival), "name":s.scene.name, "interior":bp.indoors,
		"tavern":bp.archetype == "tavern", "blueprint":bp, "seen":seen, "lit":lit,
		"exits":exits, "destinations":destinations, "premise":w.region.premise,
		"factions":[] if s.has("story") else [w.region.guild,w.region.rival], "event":(OPEN_SIGNS if s.has("story") else SIGNS).get(place.sign,""),
		"visits":int(place.visits), "explored":place.explored, "scraps":_found(w),
		"phase":atmosphere(int(s.get("turn",0)))}

static func _count(n) -> bool:
	return typeof(n) in [TYPE_INT,TYPE_FLOAT] and n >= 0 and n <= 2147483647 and n == int(n)

static func valid(s: Dictionary) -> bool:
	var w = s.get("world")
	if not w is Dictionary or w.get("version") != 1 or not _region_valid(w.get("region")):
		return false
	if not Grid.cell(w.get("gate")) or not Grid.cell(w.get("arrival"),Grid.count(s.scene)) or not Reach.text_ok(w.get("court_name"),48):
		return false
	if not w.get("places") is Dictionary or not w.get("id") in SITES or not w.places.has_all(["court",w.id]):
		return false
	if w.get("sandbox",false) != s.has("story"):
		return false
	if s.has("story"):
		if not Stories.valid(s.story) or s.has("pack") or not s.open or s.inventory or w.region.premise != s.story.premise:
			return false
		for id in SITES:
			if s.story.sites[id].name != _name(w,id):
				return false
	elif w.places.size() > 1 and not "quay" in w.places:
		return false
	var arrivals := _exits(w,w.id,s.scene).values()
	if w.id == "court":
		arrivals.append(56)
	if int(w.arrival) not in arrivals:
		return false
	for id in w.places:
		var place = w.places[id]
		if id not in SITES or not place is Dictionary or not _count(place.get("visits")) or place.visits == 0:
			return false
		if not place.get("explored") is bool or not place.get("private_event") is String or place.private_event.length() > 1200:
			return false
		if place.has("blueprint") and not Architect.valid(place.blueprint):
			return false
		if place.has("seen"):
			var scene_ref: Dictionary = s.scene if id == w.id else place.away.scene
			if not place.seen is Array:
				return false
			var lim := Grid.count(scene_ref)
			for cell in place.seen:
				if not Grid.cell(cell, lim):
					return false
		if place.visits == 1:
			if place.get("sign") != "" or not place.private_event.is_empty():
				return false
		elif place.get("sign") not in SIGNS or place.private_event.is_empty():
			return false
		if id == w.id:
			if "away" in place or not _layout_ok(w,id,s.get("scene")):
				return false
			if id != "court" and (s.get("open") != true or s.get("inventory") != []):
				return false
		else:
			var away = place.get("away")
			if not away is Dictionary or not _layout_ok(w,id,away.get("scene")):
				return false
			if not _count(away.get("turn")) or away.turn > s.turn or not away.get("cleared") is bool:
				return false
			var retained: bool = id == "court" and away.scene.get("shore") == "rigged" and away.get("inventory") == ["pearl"]
			if away.get("open") != true or (away.get("inventory") != [] and not retained):
				return false
		var scene: Dictionary = s.scene if id == w.id else place.away.scene
		if not Sites.valid(scene,place):
			return false
	return Sites.balance(s) >= 0
