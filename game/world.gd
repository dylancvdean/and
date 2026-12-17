extends RefCounted

const Schedules = preload("res://game/schedules.gd")
const Reach = preload("res://game/reach.gd")
const Grid = preload("res://game/board.gd")
const Party = preload("res://game/party.gd")
const Stories = preload("res://game/stories.gd")
const Sites = preload("res://game/sites.gd")
const Architect = preload("res://engine/architect.gd")
const Chronicle = preload("res://game/chronicle.gd")
const MAX_DYNAMIC = 64
const SIDES = 4
const FIXED_SIDES = {"court":1,"quay":3,"archive":1,"fen":1}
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
const PLACE_TRIGGERS = [
	"shop","store","apothecary","smithy","forge","chandler","market","chapel","temple",
	"shrine","cellar","crypt","tower","inn","tavern","bakery","healer","herbalist",
	"armorer","trader","merchant","watchhouse","gaol","alley","guildhall","workshop"
]
const INTERIORS = ["cellar","basement","cave","cavern","building","upstairs","attic","room","house","crypt","tower","tunnel","shop","inn","temple","forge","warehouse","barn","hut","library","shrine","chamber"]

static func _dynamic_links(world: Dictionary, id: String) -> Array:
	var links: Dictionary = world.get("dynamic_links", {})
	var arr = links.get(id, [])
	return arr if arr is Array else []

static func _exits(world: Dictionary, id: String, scene := {}) -> Dictionary:
	# Story/sandbox campaigns use true outer-perimeter exits: the starting tavern
	# opens through one front door onto the nearby road/crossroads (quay), which
	# branches out to the other locations — plus any dynamically materialized places.
	if world.get("sandbox",false):
		var s_ref: Dictionary = scene
		if s_ref.is_empty() and id in world.get("places",{}) and world.places[id].has("away"):
			s_ref = world.places[id].away.scene
		var out := {}
		var used_sides := []
		if s_ref.has("shape"):
			match id:
				"court":
					out["quay"] = Grid.perimeter_tile(s_ref, "north")
					used_sides = ["north"]
				"quay":
					out["court"] = Grid.perimeter_tile(s_ref, "south")
					out["archive"] = Grid.perimeter_tile(s_ref, "east")
					out["fen"] = Grid.perimeter_tile(s_ref, "west")
					used_sides = ["south", "east", "west"]
				"archive":
					out["quay"] = Grid.perimeter_tile(s_ref, "west")
					used_sides = ["west"]
				"fen":
					out["quay"] = Grid.perimeter_tile(s_ref, "east")
					used_sides = ["east"]
			var spare_sides := ["east", "west", "south", "north"]
			var entry: Dictionary = world.get("entrance_tiles",{}).get(id,{})
			for target_id in _dynamic_links(world, id):
				if target_id in out:
					continue
				if target_id in entry:
					out[target_id] = entry[target_id]
					continue
				for side in spare_sides:
					if side not in used_sides and Grid.perimeter_tile(s_ref,side) not in entry.values():
						out[target_id] = Grid.perimeter_tile(s_ref, side)
						used_sides.append(side)
						break
			return out
		var legacy := {"court":{"quay":68},"quay":{"court":95,"archive":80,"fen":68},
			"archive":{"quay":68},"fen":{"quay":95}}
		out = legacy.get(id, {}).duplicate()
		var fallback_tiles := [80, 68, 95, 72]
		var fi := 0
		for target_id in _dynamic_links(world, id):
			if target_id not in out and fi < fallback_tiles.size():
				out[target_id] = fallback_tiles[fi]
				fi += 1
		return out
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
			if m.get("hp", 1) > 0 and m.get("site",s.world.id) == s.world.id:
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
	if s.has("story"):
		Architect.raise_terrain(s.scene,bp)
	Sites.populate(s.scene,s.world.places.court,bp)
	if s.scene.has("shape"):
		reveal(s)

static func _name(world: Dictionary, id: String) -> String:
	if id == "court":
		return world.court_name
	if id in world.region:
		return world.region[id]
	var dyn_names: Dictionary = world.get("dynamic_names", {})
	return str(dyn_names.get(id, id))

static func _valid_site_id(s: Dictionary, id: String) -> bool:
	if id in SITES:
		return true
	return s.has("story") and id.begins_with("dyn_") and id in s.story.get("sites", {})

static func _slug(text: String) -> String:
	var out := ""
	for ch in text.to_lower():
		var code := ch.unicode_at(0)
		if (code >= 97 and code <= 122) or (code >= 48 and code <= 57):
			out += ch
		elif not out.is_empty() and not out.ends_with("_"):
			out += "_"
	return out.trim_suffix("_").left(18)

static func register_site(s: Dictionary, from_id: String, spec: Dictionary, entrance := -1, adjacent := false) -> String:
	if not s.has("story") or not s.has("world"):
		return ""
	var sites_map: Dictionary = s.story.sites
	if sites_map.keys().filter(func(k): return str(k).begins_with("dyn_")).size() >= MAX_DYNAMIC:
		return ""
	from_id = (from_id if _spare(s,from_id) > 0 else "") if adjacent else _attach_point(s, from_id)
	if from_id.is_empty():
		return ""
	var place_name := _clean(spec.get("name", ""), 48)
	var desc := _clean(spec.get("description", ""), 240)
	var npc := _clean(spec.get("npc", ""), 28).replace(":", "")
	var role := _clean(spec.get("role", "merchant"), 36)
	var goal := _clean(spec.get("goal", "Keep trade moving and watch the road."), Stories.GOAL_LIMIT)
	if place_name.is_empty() or desc.is_empty() or npc.is_empty() or role.is_empty() or goal.is_empty():
		return ""
	for text in [place_name, desc, npc, role, goal]:
		if not Reach.text_ok(text, 240) or "<|" in text:
			return ""
	# Ledger check: a proposal may not resurrect the fallen under their name.
	for fallen in Chronicle.dead_names(s):
		if str(fallen).to_lower() == npc.to_lower():
			return ""
	var taken := ["dm","table","player","keeper"]
	for pc in s.party.values():
		taken.append(str(pc.name).to_lower())
	for existing in sites_map.values():
		if str(existing.get("name", "")).to_lower() == place_name.to_lower():
			return ""
		taken.append(str(existing.get("npc", "")).to_lower())
	for person in s.get("residents", {}).values():
		taken.append(str(person.name).to_lower())
	var base_npc := npc
	var n := 2
	while npc.to_lower() in taken:
		npc = "%s %d" % [base_npc.left(24), n]
		n += 1
	var base_slug := _slug(place_name)
	if base_slug.is_empty():
		base_slug = "place"
	var new_id := "dyn_" + base_slug
	var suffix := 2
	while new_id in sites_map:
		new_id = "dyn_" + base_slug.left(14) + "_" + str(suffix)
		suffix += 1
	sites_map[new_id] = {
		"name": place_name,
		"description": desc,
		"npc": npc,
		"role": role,
		"goal": goal
	}
	if not s.world.has("dynamic_links"):
		s.world["dynamic_links"] = {}
	if not s.world.has("dynamic_names"):
		s.world["dynamic_names"] = {}
	s.world.dynamic_names[new_id] = place_name
	var fl: Array = s.world.dynamic_links.get(from_id, [])
	fl.append(new_id)
	s.world.dynamic_links[from_id] = fl
	s.world.dynamic_links[new_id] = [from_id]
	if entrance >= 0:
		if not s.world.has("entrance_tiles"):
			s.world.entrance_tiles = {}
		if not s.world.entrance_tiles.has(from_id):
			s.world.entrance_tiles[from_id] = {}
		s.world.entrance_tiles[from_id][new_id] = entrance
	var host_scene: Dictionary = s.scene if from_id == s.world.id else s.world.places.get(from_id, {}).get("away", {}).get("scene", {})
	if host_scene.has("rocks"):
		var new_exits := _exits(s.world, from_id, host_scene)
		if new_id in new_exits:
			host_scene.rocks.erase(int(new_exits[new_id]))
	return new_id

static func _cellar_name(s: Dictionary) -> String:
	return s.scene.name.left(41).strip_edges() + " Cellar"

static func _cellar_reference(s: Dictionary, query: String) -> bool:
	var local_name := " ".join(Architect._words(_cellar_name(s)))
	var full_name := " ".join(Architect._words(s.scene.name)) + " cellar"
	return query in ["cellar","cellar door","cellar trapdoor","basement",local_name,local_name.trim_prefix("the "),
		full_name,full_name.trim_prefix("the ")]

static func _cellar_entrances(s: Dictionary) -> Array:
	var options := []
	if not s.has("story"):
		return options
	var anchors: Dictionary = s.world.get("entrance_tiles",{}).get(s.world.id,{})
	for feature in s.world.places[s.world.id].get("features",[]):
		if feature.kind != "cellar_door":
			continue
		var linked = anchors.find_key(feature.at)
		if linked != null:
			options.append({"op":"enter","target":linked,"label":"Enter " + _name(s.world,linked)})
		else:
			options.append({"op":"enter","target":"hatch_" + str(feature.at),"label":"Enter the cellar through the trapdoor"})
	return options

static func _hatch_returns(s: Dictionary) -> Array:
	var options := []
	var here: String = s.world.id
	var anchors: Dictionary = s.world.get("entrance_tiles",{})
	for site in _dynamic_links(s.world,here):
		var at: int = anchors.get(site,{}).get(here,-1)
		if at < 0:
			continue
		for feature in s.world.places.get(site,{}).get("features",[]):
			if feature.kind == "cellar_door" and feature.at == at:
				options.append({"op":"enter","target":site,"label":"Enter " + _name(s.world,site)})
				break
	return options

static func entry_options(s: Dictionary, query: String) -> Array:
	if query in ["trapdoor","hatch","door","doorway"]:
		return _cellar_entrances(s) + _hatch_returns(s)
	if query in ["upstairs","stairs up"]:
		var returns := _hatch_returns(s)
		if returns or query == "stairs up":
			return returns
	var hatch_options := _cellar_entrances(s)
	if _cellar_reference(s,query) and hatch_options:
		return hatch_options
	if query in ["cellar door","cellar trapdoor","basement"]:
		query = "cellar"
	var options := []
	var exits := _exits(s.world,s.world.id,s.scene)
	var any_entrance := query == "entrance"
	for id in exits:
		var name := _name(s.world,id)
		var words := Architect._words(name)
		if query == str(id) or (query and (" " + query + " ") in (" " + " ".join(words) + " ")) or any_entrance:
			options.append({"op":"enter","target":id,"label":"Enter " + name})
	if any_entrance:
		for hatch in hatch_options:
			if hatch not in options:
				options.append(hatch)
	if not s.has("story"):
		return options
	if options or any_entrance or query.is_empty() or _spare(s,s.world.id) <= 0:
		return options
	for id in s.story.sites:
		if id == query or (" " + query + " ") in (" " + " ".join(Architect._words(_name(s.world,id))) + " "):
			return options
	for word in query.split(" ",false):
		if word in INTERIORS:
			return [{"op":"enter","target":"new:" + query,"label":"Enter " + query.capitalize()}]
	return options

static func entrance_feature(s: Dictionary, at: int) -> Dictionary:
	for feature in s.world.places[s.world.id].get("features",[]):
		if feature.kind == "cellar_door" and int(feature.at) == at:
			return feature
	return {}

static func entry_tile(s: Dictionary, target: String) -> int:
	var exits := _exits(s.world,s.world.id,s.scene)
	if target in exits:
		return int(exits[target])
	if target.begins_with("hatch_"):
		return int(target.trim_prefix("hatch_"))
	if target.begins_with("new:"):
		var used := exits.values() + [s.scene.gate,s.scene.keeper,s.scene.relic]
		for side in ["east","west","south","north"]:
			var at := Grid.perimeter_tile(s.scene,side)
			if at not in used and Grid.path(s.scene,s.at,at):
				return at
	return -1

static func can_enter(s: Dictionary, actor: String, target: String) -> bool:
	if s.combat or not s.open or target == s.get("blocked_site","") or s.party[actor].hp <= 0:
		return false
	var exits := _exits(s.world,s.world.id,s.scene)
	if target not in exits:
		if not s.has("story") or _spare(s,s.world.id) <= 0:
			return false
		var query := target.trim_prefix("new:") if target.begins_with("new:") else "cellar"
		if not entry_options(s,query).any(func(option): return option.target == target):
			return false
	var at := entry_tile(s,target)
	return at >= 0 and not Grid.path(s.scene,s.party[actor].at,at).is_empty()

static func create_entrance(s: Dictionary, target: String, at: int) -> Dictionary:
	var hatch := target.begins_with("hatch_")
	if hatch and not entrance_feature(s,at).get("used",false):
		return {}
	var name := _cellar_name(s) if hatch else target.trim_prefix("new:").capitalize()
	var spec := {"name":name,"description":"Cool air drifts through the stone passage beyond the entrance.",
		"npc":"The caretaker","role":"Caretaker","goal":"Keep this place safe for those who shelter here."}
	var id := register_site(s,s.world.id,spec,at,true)
	return {"id":id,"spec":s.story.sites[id]} if id else {}

static func _clean(value, limit: int) -> String:
	return str(value).replace("\n", " ").replace("\r", " ").strip_edges().left(limit).strip_edges()

static func _spare(s: Dictionary, id: String) -> int:
	return SIDES - int(FIXED_SIDES.get(id, 0)) - _dynamic_links(s.world, id).size()

# The site graph grows without a global cap: a full hub hands new places to
# the nearest site with a free edge, so every room keeps four usable exits.
static func _attach_point(s: Dictionary, from_id: String) -> String:
	var seen := {from_id:true}
	var queue := [from_id]
	while queue:
		var here: String = queue.pop_front()
		if _spare(s, here) > 0:
			return here
		for next in Chronicle.neighbors(s, here):
			if next not in seen:
				seen[next] = true
				queue.append(next)
	return ""

static func _mentions_place(text: String) -> bool:
	var low := text.to_lower()
	for word in PLACE_TRIGGERS:
		if word in low:
			return true
	return false

static func _affirmed_places(response: String) -> Array[String]:
	var supported: Array[String] = []
	var sentences := response.replace("?","?\n").replace(".","\n").replace("!","\n").replace(";","\n").split("\n",false)
	for sentence in sentences:
		if sentence.strip_edges().ends_with("?"):
			continue
		var words := Chronicle._words(sentence.replace("’","'"))
		if Array(words).any(func(word): return word in ["no","not","never","without","neither","nor","maybe","perhaps","might","could","would","imagine"] or word.ends_with("n't")):
			continue
		var hypothetical := false
		for i in words.size():
			if Chronicle.is_subordinator(words,i):
				hypothetical = true
				break
		if not hypothetical:
			supported.append(" " + " ".join(words) + " ")
	return supported

static func discover_mentioned_place(s: Dictionary, spoken: String, player_text: String, models) -> Dictionary:
	if not s.has("story") or not s.has("world"):
		return {}
	var affirmed := _affirmed_places(spoken)
	if affirmed.is_empty():
		return {}
	var existing := PackedStringArray()
	for entry in s.story.sites.values():
		existing.append(str(entry.name))
	var spec := {}
	if models:
		var proposal = await models.structured("""Did the Response affirm that a specific nearby shop, building, or visitable place NOT already in [%s] exists? Questions, negations, hypotheticals, and a mention by the player alone do not count.
If NO specific new place was mentioned, return {"found":false}.
If YES, return {"found":true,"name":"the exact place name present in the Response (max 40 chars)","description":"1 sensory sentence","npc":"short proprietor name (max 24 chars)","role":"apothecary/blacksmith/chandler/merchant/priest/etc","goal":"1 sentence motive","foe":"local threat"}.
Player: %s
Response: %s""" % [", ".join(existing), player_text, spoken])
		if proposal is Dictionary and proposal.get("found") == true and proposal.get("name") is String:
			var name := " ".join(Chronicle._words(proposal.name.replace("’","'")))
			if name and affirmed.any(func(sentence): return (" " + name + " ") in sentence):
				spec = proposal
	else:
		var low := " ".join(affirmed.filter(_mentions_place))
		if "apothecary" in low or "herbalist" in low:
			spec = {"name":"Old Apothecary","description":"Shelves of stoppered glass phials and dried bitterthorn line the slate-floored shop.","npc":"Ysolde","role":"apothecary","goal":"Trade rare tonics for swamp roots.","foe":"Thief"}
		elif "smith" in low or "forge" in low or "armorer" in low:
			spec = {"name":"Harbor Smithy","description":"Coal smoke and hammer sparks rise from a soot-blackened anvil beside the lane.","npc":"Torin","role":"blacksmith","goal":"Keep blades sharp against the mire.","foe":"Iron mongrel"}
		elif "shop" in low or "store" in low or "chandler" in low or "market" in low:
			spec = {"name":"Lantern Chandler","description":"Coiled rope, tallow candles, oilcloth packs, and iron lanterns crowd the narrow timber shop.","npc":"Garrick","role":"chandler","goal":"Sell dry gear before the storm hits.","foe":"Cutpurse"}
	if spec.is_empty():
		return {}
	var new_id := register_site(s, s.world.id, spec)
	if new_id.is_empty():
		return {}
	return {"id": new_id, "spec": s.story.sites[new_id], "via": _name(s.world, str(s.world.dynamic_links[new_id][0]))}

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

static func _generate(s: Dictionary, id: String, models, rng: RandomNumberGenerator) -> Dictionary:
	var world: Dictionary = s.world
	var title := _name(world,id)
	var desc: String = SITES.get(id, "A newly discovered place.")
	var layouts := {
		"quay":[9,12,18,30,45,51], "archive":[10,13,26,29,42,45], "fen":[11,16,21,30,41,44]
	}
	var scene := {"name":title, "keeper":19, "relic":37, "gate":5, "rocks":layouts.get(id, [10,13,26,29,42,45]).duplicate()}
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
	var biome: String = s.story.get("biome","") if s.has("story") else ""
	var bp := await Architect.design(title, desc, biome, id, models if s.has("story") else null)
	if not bp.indoors and world.get("entrance_tiles",{}).values().any(func(links): return links.has(id)):
		bp = Architect.infer("Cellar",desc,biome,id)
	if s.scene.has("shape"):
		var shape: int = Architect.shape_id(bp) if s.has("story") else 1+(int(s.scene.shape)+world.places.size()-1)%3
		var limit: int = Architect.obstacle_count(bp) if s.has("story") else 26
		Sites.expand(scene,shape,limit,rng)
		if s.has("story"):
			Architect.raise_terrain(scene,bp)
	return {"scene":scene, "description":desc, "blueprint":bp}

static func _absence(s: Dictionary, id: String, models, travelers := []) -> String:
	var w: Dictionary = s.world
	var place: Dictionary = w.places[id]
	var elapsed := maxi(1,int(s.turn) - int(place.away.turn))
	var sign: String = ["shelter","lanterns","silence"][(elapsed + int(place.visits) + 1) % 3]
	var forced := Chronicle.sign_for(s, id)
	if forced:
		sign = forced
	elif models:
		var motives := "The pilots of %s want to keep the ferry running. %s wants exclusive access." % [w.region.guild,w.region.rival]
		if s.has("story"):
			var present := Chronicle.present(s,id)
			motives = "Nobody tends this place."
			if present:
				var person: Dictionary = s.residents[present[0]]
				motives = person.name + " says: " + person.goal
		var recent_text := "\n".join(s.journal.slice(-3)).right(900)
		for line in Chronicle.heard(s, id, 3) + Chronicle.private_notes(s, id, 2):
			recent_text += "\n" + str(line)
		var data = await models.structured("""Choose one permitted outward effect for the returning party. Return exactly {"sign":"shelter"} for aid, {"sign":"lanterns"} for navigation or {"sign":"silence"} for danger. Do not propose other world changes.
Private DM notes:
%s
Region: %s
Local motives: %s
Previous offscreen event: %s
Recent public events:
%s
Location: %s. Gate open: %s. Threat cleared: %s. Explored: %s.
Table: The company has been away for %d turns.
""" % [s.notes,w.region.premise,motives,place.private_event,
			recent_text,_name(w,id),place.away.open,
			place.away.cleared,place.explored,elapsed])
		if data is Dictionary and data.size() == 1 and data.get("sign") in SIGNS:
			sign = data.sign
	place.sign = sign
	place.visits += 1
	var healed := false
	if sign == "shelter":
		for key in travelers:
			var member: Dictionary = s.party[key]
			if member.get("hp",0) > 0 and member.hp < member.max_hp:
				member.hp += 1
				healed = true
	place.private_event = "After %d turns, the locals leave a sign of %s.%s" % [
		elapsed,sign," Each wounded, conscious traveler regains 1 HP." if healed else ""]
	return "After %d turns away, you return to %s. %s%s" % [
		elapsed,_name(w,id),(OPEN_SIGNS if s.has("story") else SIGNS)[sign]," Each wounded, conscious traveler regains 1 HP." if healed else ""]

static func scene_at(s: Dictionary, site: String) -> Dictionary:
	if site == s.world.id:
		return s.scene
	return s.world.places.get(site,{}).get("away",{}).get("scene",{})

static func _store_site(s: Dictionary):
	s.world.places[s.world.id].away = {"scene":s.scene,"open":s.open,"inventory":s.inventory,
		"cleared":s.cleared,"turn":s.turn,"arrival":s.world.arrival}

static func activate(s: Dictionary, site: String) -> bool:
	if site == s.world.id:
		return true
	if not s.world.places.has(site):
		return false
	var next: Dictionary = s.world.places[site].get("away",{})
	if next.is_empty():
		return false
	_store_site(s)
	s.world.places[site].erase("away")
	s.world.id = site
	var exits := _exits(s.world,site,next.scene).values()
	s.world.arrival = next.get("arrival",56 if site == "court" else exits.front())
	s.scene = next.scene
	s.open = next.open
	s.inventory = next.inventory
	s.cleared = next.cleared
	s.at = s.world.arrival
	return true

static func known_route(s: Dictionary, start: String, destination: String) -> Array:
	var queue := [start]
	var paths := {start:[]}
	for site in queue:
		if site == destination:
			return paths[site]
		var opened: bool = s.open if site == s.world.id else s.world.places[site].away.open
		if not opened:
			continue
		for next in _exits(s.world,site,scene_at(s,site)):
			if next not in paths and next != s.get("blocked_site","") and next in s.world.places:
				paths[next] = paths[site] + [next]
				queue.append(next)
	return []

static func travel(s: Dictionary, destination: String, models, travelers := [], leader := "host", rng: RandomNumberGenerator = null) -> String:
	var w: Dictionary = s.world
	var origin: String = w.id
	var departures := _exits(w,origin,s.scene)
	if destination == s.get("blocked_site","") or destination not in departures or s.at != departures[destination] or not s.open or not s.combat.is_empty():
		return ""
	var ids: Array = travelers
	if ids.is_empty():
		ids = s.party.keys()
	var linked := Party.followers(s,leader)
	ids = ids.filter(func(id):
		if id not in s.party:
			return false
		var pc: Dictionary = s.party[id]
		return not pc.has("site") or (pc.site == origin and (id == leader or id in linked)))
	var text: String
	var next: Dictionary
	if destination in w.places:
		var occupied: bool = s.party.values().any(func(m): return m.get("site",origin) == destination)
		text = "You arrive at %s." % _name(w,destination) if occupied else await _absence(s,destination,models,ids)
		next = w.places[destination].away
		w.places[destination].erase("away")
	else:
		var generated := await _generate(s,destination,models,rng)
		next = {"scene":generated.scene, "open":true, "inventory":[], "cleared":false}
		text = "%s. %s" % [next.scene.name,generated.description]
		w.places[destination] = _place()
		var bp: Dictionary = generated.get("blueprint", Architect.infer(next.scene.name, generated.description, s.story.get("biome","") if s.has("story") else "", destination))
		w.places[destination].blueprint = bp
		Sites.populate(next.scene,w.places[destination],bp,rng)
	_store_site(s)
	w.id = destination
	w.arrival = _exits(w,destination,next.scene)[origin]
	s.scene = Reach.layout(next.scene)
	s.open = next.open
	s.inventory = next.inventory
	s.cleared = next.cleared
	s.at = w.arrival
	for id in ids:
		var member: Dictionary = s.party[id]
		if member.has("site"):
			member.site = destination
		member.at = w.arrival
		member.runup = 0
	if s.scene.has("shape"):
		reveal(s)
	var word := Chronicle.news(s, destination)
	return text + (" " + word if word else "")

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
		var present := Chronicle.present(s)
		if present.is_empty():
			return local.description
		var person: Dictionary = s.residents[present[0]]
		return "%s You hear someone calling out. It is %s, the %s. “%s”" % [local.description,person.name,person.role,person.goal]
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

static func elapsed_minutes(s: Dictionary) -> int:
	var turn := int(s.get("turn", 0))
	if not s.has("clock_turn"):
		return 480 + turn * 10
	return int(s.clock_minutes) + maxi(0, turn - int(s.clock_turn)) * 10

static func phase(s: Dictionary) -> Dictionary:
	var hour := (elapsed_minutes(s) / 60) % 24
	var phase_id := Schedules.phase_for_hour(hour)
	return PHASES[Schedules.PHASES.find(phase_id)]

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
		"phase":phase(s)}

static func _count(n) -> bool:
	return typeof(n) in [TYPE_INT,TYPE_FLOAT] and n >= 0 and n <= 2147483647 and n == int(n)

static func valid(s: Dictionary) -> bool:
	var w = s.get("world")
	if not w is Dictionary or w.get("version") != 1 or not _region_valid(w.get("region")):
		return false
	if not Grid.cell(w.get("gate")) or not Grid.cell(w.get("arrival"),Grid.count(s.scene)) or not Reach.text_ok(w.get("court_name"),48):
		return false
	if not w.get("places") is Dictionary or not _valid_site_id(s, str(w.get("id", ""))) or not w.places.has_all(["court",w.id]):
		return false
	if w.get("sandbox",false) != s.has("story"):
		return false
	var anchors = w.get("entrance_tiles",{})
	if not anchors is Dictionary or anchors.values().any(func(entry): return not entry is Dictionary):
		return false
	for entry in anchors.values():
		for at in entry.values():
			if not at is int and not at is float:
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
		if not _valid_site_id(s, str(id)) or not place is Dictionary or not _count(place.get("visits")) or place.visits == 0:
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
	for from_id in anchors:
		if not w.get("sandbox",false) or from_id not in w.places:
			return false
		var site: Dictionary = w.places[from_id]
		var scene: Dictionary = s.scene if from_id == w.id else site.away.scene
		var used := []
		for to_id in anchors[from_id]:
			var at = anchors[from_id][to_id]
			if to_id not in _dynamic_links(w,from_id) or not Grid.cell(at,Grid.count(scene)) or at in used:
				return false
			if at not in Grid.perimeter_tiles(scene) and not site.features.any(func(f): return f.kind == "cellar_door" and f.at == at and f.used):
				return false
			used.append(at)
	return Sites.balance(s) >= 0
