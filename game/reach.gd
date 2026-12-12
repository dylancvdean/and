extends RefCounted

const Grid = preload("res://engine/grid.gd")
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
	if not raw is Dictionary or raw.size() != 5 or not text_ok(raw.get("name"), 48):
		return {}
	if not raw.get("rocks") is Array or raw.rocks.size() > 12:
		return {}
	var scene := {"name":raw.name, "rocks":[]}
	var used := [56]
	for key in TARGETS:
		if not Grid.cell(raw.get(key)) or int(raw[key]) in used:
			return {}
		scene[key] = int(raw[key])
		used.append(scene[key])
	for tile in raw.rocks:
		if not Grid.cell(tile) or int(tile) in used:
			return {}
		scene.rocks.append(int(tile))
		used.append(int(tile))
	for key in TARGETS:
		if Grid.route(56, scene[key], scene.rocks).is_empty():
			return {}
	return scene

static func new_state(scene: Dictionary, intro: String) -> Dictionary:
	return {"version":1, "scene":scene, "at":56, "inventory":[], "open":false,
		"turn":0, "journal":[intro], "notes":NOTES}

static func valid(s) -> bool:
	if not s is Dictionary or (s.get("version") != 1 and s.get("version") != 2) or layout(s.get("scene")).is_empty():
		return false
	if not Grid.cell(s.get("at")) or Grid.route(56, s.at, s.scene.rocks).is_empty():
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
	if a.begins_with("dm:"):
		return "ask"
	if "gate" in a or "open" in a or target == "gate":
		return "open"
	if "take" in a or "pick" in a or target == "relic":
		return "take"
	if "talk" in a or "keeper" in a or target == "keeper":
		return "talk"
	return "ask"

func resolve(s: Dictionary, op: String, die: int, tile = null, adjustment := 0) -> Dictionary:
	var next := s.duplicate(true)
	var outcome := ""
	var path := []
	match op:
		"move":
			if not Grid.cell(tile):
				return {}
			path = Grid.route(s.at, tile, s.scene.rocks)
			if path.is_empty():
				return {}
			next.at = int(tile)
			outcome = "You cross the wet flagstones."
		"talk":
			outcome = "The keeper calls, “Set the pearl into the gate. My family is aboard that ferry.”"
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
			outcome = roll.report + (" · Success." if roll.success else " · Failure.") + " No inventory or gate change."
		_:
			return {}
	return {"state":next, "outcome":outcome, "path":path}
