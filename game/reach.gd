extends RefCounted

const Grid = preload("res://game/board.gd")
const Store = preload("res://engine/store.gd")
const TARGETS = ["keeper", "relic", "gate"]
const NOTES = "Lantern Reach, a drowned valley at dusk. Quiet folklore, fair danger. The keeper wants the ferry home. The pearl opens the tide gate. Reward inventive solutions. Never dictate player choices."
const SAMPLE = {"name":"The Salt Steps", "keeper":18, "relic":37, "gate":6, "rocks":[3, 12, 28, 41, 50, 54]}
const OPENING = "The last ferry is caught behind the tide gate. A keeper in saffron waits among the flooded stones. Across the courtyard a pearl glows, keeping time with the waves."

var rules

func _init(module):
	rules = module

static func text_ok(s, limit: int) -> bool:
	return s is String and not s.strip_edges().is_empty() and s.length() <= limit

static func layout(raw) -> Dictionary:
	if not raw is Dictionary or not text_ok(raw.get("name"), 48):
		return {}
	var shaped: bool = raw.has("shape")
	if raw.has("rooms") and (raw.has("shore") or shaped):
		return {}
	if raw.size() != 5 + int(raw.has("shore") or raw.has("rooms")) + int(shaped) + int(raw.has("elevation")) + int(raw.has("edges")):
		return {}
	if not raw.get("rocks") is Array or raw.rocks.size() > (48 if shaped else 12):
		return {}
	var scene := {"name":raw.name, "rocks":[]}
	if shaped:
		if not Grid.cell(raw.shape,Grid.SHAPE_COUNT + 1) or raw.shape < 1:
			return {}
		scene.shape = int(raw.shape)
	if raw.has("shore"):
		if raw.shore not in ["wreck","carried","rigged"]:
			return {}
		scene.shore = raw.shore
	if raw.has("rooms"):
		if not raw.rooms is Array or raw.rooms.size() != Grid.CORE or not raw.rooms.all(func(id): return Grid.cell(id)):
			return {}
		scene.rooms = raw.rooms
	var used := [56]
	var limit := Grid.count(scene) if shaped else Grid.CORE
	for key in TARGETS:
		if not Grid.cell(raw.get(key),limit) or int(raw[key]) in used:
			return {}
		scene[key] = int(raw[key])
		used.append(scene[key])
	for tile in raw.rocks:
		if not Grid.cell(tile,limit) or int(tile) in used:
			return {}
		scene.rocks.append(int(tile))
		used.append(int(tile))
	for key in ["elevation","edges"]:
		if raw.has(key):
			scene[key] = raw[key]
	if not Grid.terrain_valid(scene):
		return {}
	var reachable := Grid.distances(scene,56)
	for key in TARGETS:
		if scene[key] not in reachable:
			return {}
	if shaped and scene.has("shore"):
		for pos in [Vector2i(-2,2),Vector2i(9,5)]:
			if Grid.waterfront.points.find(pos) not in reachable:
				return {}
	return scene

static func new_state(scene: Dictionary, intro: String) -> Dictionary:
	return {"version":1, "scene":scene, "at":56, "inventory":[], "open":false,
		"turn":0, "journal":[intro], "notes":NOTES}

static func valid(s) -> bool:
	if not s is Dictionary or s.get("version") not in [1,2,3,4,5] or layout(s.get("scene")).is_empty():
		return false
	if not Grid.occupiable(s.scene,s.get("at")):
		return false
	if s.scene.get("shore") == "rigged" and s.get("open") != true:
		return false
	if not s.get("open") is bool or not s.get("inventory") in [[], ["pearl"]]:
		return false
	var pages = s.get("pages",[])
	if not pages is Array or not s.get("journal") is Array or s.journal.is_empty() or s.get("turn") != pages.size() * Store.PAGE_SIZE + s.journal.size()-1:
		return false
	return text_ok(s.get("notes"), 2000) and s.journal.all(func(line): return text_ok(line, 3000))

static func public_view(s) -> Dictionary:
	return {"scene":s.scene, "at":s.at, "inventory":s.inventory, "open":s.open,
		"turn":s.turn, "journal":s.journal.slice(-12)}

static func scripted(action: String, target: String) -> String:
	var a := action.to_lower()
	if a.begins_with("dm:") or a.ends_with("?") or "don't " in a or "do not " in a:
		return "ask"
	if a.begins_with("open ") or a.begins_with("force ") or ("pearl" in a and "gate" in a and "fit" in a):
		return "open"
	if ("pearl" in a or target == "relic") and ("take" in a or "pick" in a or "scoop" in a or "pocket" in a):
		return "take"
	if "talk" in a or "keeper" in a or target == "keeper":
		return "talk"
	return "ask"

func resolve(s: Dictionary, op: String, die: int, tile = null, adjustment := 0) -> Dictionary:
	if s.has("story") and op in ["take","open"]:
		return {}
	var next := s.duplicate(true)
	var outcome := ""
	var path := []
	match op:
		"move":
			if not Grid.cell(tile,Grid.count(s.scene)):
				return {}
			path = Grid.path(s.scene,s.at,tile)
			if path.is_empty():
				return {}
			next.at = int(tile)
			outcome = "You move to hex %d." % tile if s.has("story") else "You cross the wet flagstones."
		"talk":
			outcome = "You start a conversation." if s.has("story") else "The keeper calls, “Set the pearl into the gate. My family is aboard that ferry.”"
		"take":
			if s.open and s.inventory.is_empty():
				outcome = "The crossing is complete."
				return {"state":next, "outcome":outcome, "path":path}
			if "pearl" in s.inventory:
				outcome = "You already carry the pearl."
			elif s.at != s.scene.relic:
				outcome = "Walk to the pearl first."
			else:
				next.inventory.append("pearl")
				outcome = "You lift the pearl. It hums in your palm."
		"open":
			if s.open:
				outcome = "The tide gate stands open."
			elif s.at != s.scene.gate:
				outcome = "Walk to the tide gate first."
			elif "pearl" in s.inventory:
				next.inventory.clear()
				next.open = true
				outcome = "The gate accepts the pearl and opens. The ferry is free."
			else:
				var roll = rules.check(die, 3, 15 + adjustment)
				next.open = roll.success
				outcome = roll.report + (" · The gate opens. The ferry is free." if next.open else " · The gate holds.")
		"ask":
			outcome = "No mechanical change."
		"attempt":
			var roll = rules.check(die, 3, 12 + adjustment)
			outcome = roll.report + (" · Success." if roll.success else " · Failure.")
			if not s.has("story"):
				outcome += " No inventory or gate change."
		_:
			return {}
	return {"state":next, "outcome":outcome, "path":path}
