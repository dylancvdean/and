extends RefCounted

const Grid = preload("res://game/board.gd")
const World = preload("res://game/world.gd")

# A dispatch lost in the fen. Each action is a single-use transition. Pilot
# crews save time by leaving the bell behind unless the party goes back for it.
const ROUTES = {
	"signal":{"site":"court","ops":{"hear_bell":"crew"}},
	"crew":{"site":"quay","ops":{"hire_pilot":"pilot_chart","call_warden":"salvage"}},
	"pilot_chart":{"site":"archive","ops":{"copy_chart":"rescue"}},
	"salvage":{"site":"fen","ops":{"recover_bell":"warden_chart"}},
	"warden_chart":{"site":"archive","ops":{"copy_chart":"rescue"}},
	"rescue":{"site":"fen","ops":{"guide_boat":"home"}},
	"home":{"site":"court","ops":{"keep_watch":"watch","sound_bell":"bell"}}
}
const LABELS = {"court":"Signal mast", "quay":"Boat hire", "archive":"Map press", "fen":"Reed raft"}
const FINALS = {
	"bell":{"court":"Dawn bell","quay":"Mail ferry","archive":"Sailing times","fen":"Bell buoy"},
	"watch":{"court":"Night watch","quay":"Watch post","archive":"Lookout maps","fen":"Signal lantern"}
}

static func _site_scene(s: Dictionary, id: String) -> Dictionary:
	return s.scene if id == s.world.id else s.world.places[id].away.scene

static func _reserved(s: Dictionary, id: String) -> Array:
	var scene := _site_scene(s,id)
	var cells := [int(scene.keeper),int(scene.relic),int(scene.gate)]
	cells.append_array(World._exits(s.world,id).values())
	for prop in s.get("marks",{}).get(id,[]):
		cells.append(int(prop.at))
	if id == "court" and s.has("pack"):
		for entity in s.pack.entities.values():
			cells.append(int(entity.at))
		for door in s.pack.doors.values():
			cells.append(int(door.at))
	return cells

static func _place(s: Dictionary, id: String) -> Dictionary:
	var scene := _site_scene(s,id)
	var used := _reserved(s,id)
	var crew := []
	if id == s.world.id:
		for member in s.get("party",{}).values():
			crew.append(int(member.at))
		if s.get("combat",{}).has("at"):
			crew.append(int(s.combat.at))
	var fallback := -1
	# Place in the open interior where possible, then try the board edges.
	for tile in [42,20,27,29,35,44,21,34,25,37,11,51] + range(64):
		if tile == 56 or tile in used or Grid.path(scene,56,tile).is_empty():
			continue
		if tile not in crew:
			return {"at":tile}
		fallback = tile
	# Even a fully furnished XML room keeps spawn reachable. If another prop
	# already claims spawn, attach to it without drawing a second sprite.
	return {"at":fallback if fallback != -1 else 56}

static func initialize(s: Dictionary) -> void:
	if not s.get("world") is Dictionary or not s.world.get("places") is Dictionary:
		return
	if not "survey" in s:
		s.survey = {"version":1,"history":[],"props":{}}
	if not s.survey is Dictionary or not s.survey.get("props") is Dictionary:
		return
	for id in s.world.places:
		if id not in s.survey.props:
			s.survey.props[id] = {"at":-1} if s.has("story") else _place(s,id)

static func _options(stage: String, history: Array) -> Dictionary:
	if stage in FINALS:
		return {}
	var result: Dictionary = ROUTES[stage].ops.duplicate()
	if stage == "home" and "recover_bell" not in history:
		result.erase("sound_bell")
		result.recover_bell = "home"
	return result

static func _site(stage: String, op: String) -> String:
	return "fen" if op == "recover_bell" else ROUTES[stage].site

static func _stage(history: Array, places: Dictionary) -> String:
	var stage := "signal"
	for index in history.size():
		var op = history[index]
		var options := _options(stage,history.slice(0,index))
		if not op is String or op not in options or _site(stage,op) not in places:
			return ""
		stage = options[op]
	return stage

static func valid(s: Dictionary) -> bool:
	var quest = s.get("survey")
	if not quest is Dictionary or quest.size() != 3 or quest.get("version") != 1:
		return false
	if not quest.get("history") is Array or quest.history.size() > 6 or not quest.get("props") is Dictionary:
		return false
	if quest.props.size() != s.world.places.size() or _stage(quest.history,s.world.places) == "":
		return false
	for id in s.world.places:
		var prop = quest.props.get(id)
		if s.has("story"):
			if prop != {"at":-1} or quest.history:
				return false
			continue
		if not prop is Dictionary or prop.size() != 1 or not Grid.cell(prop.get("at")):
			return false
		var tile := int(prop.at)
		if tile != 56 and tile in _reserved(s,id):
			return false
		if Grid.path(_site_scene(s,id),56,tile).is_empty():
			return false
	return true

static func _label(site: String, stage: String, history: Array) -> String:
	if stage in FINALS:
		return FINALS[stage][site]
	match site:
		"court":
			if "guide_boat" in history:
				return "Neri"
		"quay":
			if "hire_pilot" in history:
				return "Pilot crew"
			if "call_warden" in history:
				return "Warden crew"
		"archive":
			if "copy_chart" in history:
				return "Ink-stained press"
		"fen":
			if "guide_boat" in history:
				return "Empty raft" if "recover_bell" in history else "Sunken bell"
			if "recover_bell" in history:
				return "Warden skiff"
	return LABELS[site]

static func _objective(s: Dictionary, stage: String, history: Array) -> String:
	var region: Dictionary = s.world.region
	match stage:
		"signal":
			return "Listen at the signal mast in %s." % s.world.court_name
		"crew":
			return "Choose a pilot or warden at Boat hire in %s." % region.quay
		"pilot_chart","warden_chart":
			return "Copy the rescue chart at the map press in %s." % region.archive
		"salvage":
			return "Recover the bell from the reed raft in %s." % region.fen
		"rescue":
			return "Guide Neri to safety from %s." % region.fen
		"home":
			if "recover_bell" in history:
				return "Meet Neri in %s. Ring the bell or keep night watch." % s.world.court_name
			return "Keep watch with Neri in %s, or retrieve the bell in %s first." % [s.world.court_name,region.fen]
		"watch":
			return "Night watch established. Uncertain checks have −1 DC."
		"bell":
			return "Mail ferry restored. Return visits restore 1 HP to wounded travelers."
	return ""

static func public_view(s: Dictionary) -> Dictionary:
	if s.has("story"):
		return {"stage":"free","ending":"","alliance":"","props":[],"objective":"Choose a path or describe what you do."}
	var history: Array = s.survey.history
	var stage := _stage(history,s.world.places)
	var site: String = s.world.id
	var at := int(s.survey.props[site].at)
	var objective := _objective(s,stage,history)
	var label := _label(site,stage,history)
	var props := []
	if at == 56 and at in _reserved(s,site):
		objective += " %s is at tile 56." % label
	else:
		props.append({"id":"courier_"+site,"at":at,"label":label,"asset":"","lit":stage in FINALS})
	return {"stage":stage,"ending":stage if stage in FINALS else "",
		"alliance":"pilot" if "hire_pilot" in history else ("warden" if "call_warden" in history else ""),
		"objective":objective,"props":props}

static func actions(s: Dictionary, at: int) -> Array:
	if s.has("story") or s.combat or s.survey.props[s.world.id].at != at:
		return []
	var history: Array = s.survey.history
	var stage := _stage(history,s.world.places)
	var ops := []
	for op in _options(stage,history):
		if _site(stage,op) == s.world.id:
			ops.append(op)
	return ops

static func resolve(s: Dictionary, at: int, op: String) -> String:
	if s.at != at or not valid(s) or op not in actions(s,at):
		return ""
	var history: Array = s.survey.history
	var region: Dictionary = s.world.region
	var text := ""
	match op:
		"hear_bell":
			text = "Three faint notes, then two. The keeper grips the signal mast. “Neri's distress call. Our courier is stranded in the fen.” At %s, the pilots know a short route. The wardens will help if you recover their bell." % region.quay
		"hire_pilot":
			text = "A pilot from %s takes a share of the mail fares and unties a shallow skiff. “We can reach Neri now. Leave the bronze bell for later.” First, find the map press in %s." % [region.guild,region.archive]
		"call_warden":
			text = "The wardens of %s offer their crew. Their oath binds them to the courier's bell. Find its tether at the reed raft in %s, then fetch the chart." % [region.rival,region.fen]
		"copy_chart":
			text = "A damp chart curls from the press. Two inked bends mark a hidden channel to Neri's raft in %s." % region.fen
		"recover_bell":
			if "hire_pilot" in history:
				text = "The pilot holds the skiff steady while you lift the bell from the reeds. Neri can ring it again at %s." % s.world.court_name
			else:
				text = "The wardens haul the bell from beneath the raft and send Neri a signal. The crew needs a channel chart from %s to bring the courier home." % region.archive
		"guide_boat":
			text = "You trace the chart's two bends and guide the skiff alongside Neri. The courier steps aboard, mailbag held high. Meet Neri at the signal mast in %s." % s.world.court_name
			if "recover_bell" not in history:
				text += " You can still retrieve the sunken bell here before you leave."
		"keep_watch":
			text = "Neri lights the first watch lantern. %s now patrol the crossings by night. Their reports reduce the DC of uncertain skill checks by 1." % ("The pilots" if "hire_pilot" in history else "The wardens")
		"sound_bell":
			text = "Neri sounds the dawn bell. %s carry supplies on the restored mail ferry. Wounded travelers recover 1 HP on each return visit." % ("The pilots" if "hire_pilot" in history else "The wardens")
	history.append(op)
	return text
