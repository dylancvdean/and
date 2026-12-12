extends RefCounted

const Sites = preload("res://game/sites.gd")
const Content = preload("res://engine/content.gd")
const Grid = preload("res://game/board.gd")
const Survey = preload("res://game/survey.gd")

static func shoreline(scene: Dictionary) -> Array:
	if not scene.has("shore"):
		return []
	return [
		{"id":"wreck","label":"Fishing wreck","asset":"","at":Grid.waterfront.points.find(Vector2i(-2,2))},
		{"id":"winch","label":"Tide winch","asset":"","at":Grid.waterfront.points.find(Vector2i(9,5))}
	]

# Project only legal verbs. Recompute on the host when executing an interaction.
static func available(s: Dictionary) -> Array:
	var items := []
	if s.combat:
		return items
	items.append_array(Sites.actions(s))
	if s.world.id == "court" and not s.has("story"):
		if not s.open and not s.inventory:
			items.append({"id":"pearl","label":"Pearl","at":s.scene.relic,"ops":["take","inspect"]})
		var gate := ["inspect"] if s.open else ["open","inspect"]
		items.append({"id":"gate","label":"Tide gate","at":s.scene.gate,"ops":gate})
		for item in shoreline(s.scene):
			item.ops = ["inspect"]
			if not s.open:
				if item.id == "wreck" and s.scene.shore == "wreck":
					item.ops.push_front("salvage")
				if item.id == "winch" and s.scene.shore == "carried":
					item.ops.push_front("rig")
			items.append(item)
		if s.has("pack"):
			for id in s.pack.entities:
				var entity = s.pack.entities[id]
				var ops := Content.actions(s.pack,entity.at)
				if ops:
					items.append({"id":"pack_"+id,"label":id.capitalize(),"at":entity.at,"ops":ops})
	for prop in Survey.public_view(s).props:
		var ops := Survey.actions(s,prop.at)
		ops.append("inspect")
		items.append({"id":prop.id,"label":prop.label,"at":prop.at,"ops":ops})
	for prop in s.marks.get(s.world.id,[]):
		items.append({"id":prop.id,"label":prop.label,"at":prop.at,"ops":["inspect"]})
	return items

static func resolve(s: Dictionary, item: Dictionary, op: String, actor := "", rng: RandomNumberGenerator = null) -> String:
	if item.id.begins_with("site_"):
		return Sites.resolve(s,item,op,actor,rng)
	if item.id.begins_with("pack_"):
		return Content.interact(s.pack,s.at,op)
	if item.id.begins_with("courier_"):
		return Survey.public_view(s).objective if op == "inspect" else Survey.resolve(s,s.at,op)
	match op:
		"salvage":
			s.scene.shore = "carried"
			return "You free a coil of tarred rope from the wreck. It will fit the empty drum on the eastern tide winch."
		"rig":
			s.scene.shore = "rigged"
			s.open = true
			return "You lash the rope to the winch and turn the crank. The gate rises and the ferry slides into the channel."
		"inspect":
			match item.id:
				"pearl": return "A crescent groove runs around the pearl. It matches the socket on the tide gate."
				"gate": return "The ferry channel is clear." if s.open else "The lock has a round socket. You could fit a pearl here or try to force the gate."
				"wreck": return "A coil of tarred rope hangs from a broken spar." if s.scene.shore == "wreck" else "Only splintered boards remain where the rope hung."
				"winch":
					if s.scene.shore == "rigged":
						return "The tarred rope holds the gate above the water."
					return "The winch needs a rope. Try the wreck on the western shore." if s.scene.shore == "wreck" else "The rope in your pack fits this drum."
			return "You recognize the %s left here earlier." % item.label
	return ""

# Only match direct requests. Longer plans and questions stay with the director.
static func intent(s: Dictionary, text: String) -> String:
	var phrase := text.strip_edges().to_lower().trim_suffix(".").trim_prefix("i ").replace(" the "," ")
	if phrase.begins_with("dm:") or phrase.ends_with("?"):
		return ""
	phrase = phrase.replace("look at ","inspect ").replace("examine ","inspect ").replace("pick up ","take ")
	if phrase == "inspect it":
		phrase = "inspect"
	if phrase in ["use pearl","use pearl on gate","use pearl on tide gate","put pearl in gate"]:
		if not s.inventory:
			return ""
		phrase = "open gate"
	if phrase in ["take rope","salvage rope"]:
		phrase = "salvage wreck"
	if phrase in ["use rope","use rope on winch","repair winch"]:
		phrase = "rig winch"
	for item in available(s):
		var names := [item.label.to_lower(),item.id]
		if item.has("kind"):
			names.append(item.kind)
		if item.id == "pack_beacon":
			names.append("lamp")
		for op in item.ops:
			var verb: String = op.replace("_"," ")
			if phrase == verb and item.at == s.at:
				return "/use %s %s" % [item.id,op]
			for noun in names:
				if phrase == verb + " " + noun:
					return "/use %s %s" % [item.id,op]
	return ""
