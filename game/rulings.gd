extends RefCounted

const Reach = preload("res://game/reach.gd")
const Party = preload("res://game/party.gd")
const Grid = preload("res://game/board.gd")

const Rules = preload("res://rules/fifth.gd")

static func _infer_risk(action: String) -> String:
	var low := action.to_lower()
	for word in ["jump", "leap", "dive", "climb", "drop", "fire", "lava", "chasm", "well", "cliff", "pit", "flame"]:
		if word in low:
			return "moderate"
	for word in ["force", "smash", "kick", "pry", "grab", "reach", "swing", "sprint"]:
		if word in low:
			return "minor"
	return "none"

# Only the host may change these bounds. Model replies are proposals.
static func adjudicate(s, actor, action, models, adjustment: int, rng) -> Dictionary:
	var skill := "investigation"
	var dc := 12 + adjustment
	var risk := _infer_risk(action)
	var watch: bool = "keep_watch" in s.survey.get("history",[])
	if watch:
		dc -= 1
	var reason := ""
	if models:
		var proposal = await models.structured("""Choose the most applicable skill and physical risk for this uncertain action.
risk: "none" (safe/social/observation), "minor" (bruise/slip, 1d4 on failure), or "moderate" (dangerous stunt like jumping down a well, leaping a gap, touching fire, 1d6 on failure).
A resourceful plan that uses a specific established detail of the scene can receive one modest exception.
Return {"skill":"one skill","risk":"none|minor|moderate","exception":"brief justification, or empty string"}. No results.
Skills: %s
Location: %s
Character: %s
Recent events: %s
Player: %s""" % [Party.SKILLS.keys(),s.scene.name,JSON.stringify(s.party[actor]),s.journal.slice(-3),action])
		if proposal.get("skill") in Party.SKILLS:
			skill = proposal.skill
		if proposal.get("risk") in ["none", "minor", "moderate"]:
			risk = proposal.risk
		if s.discretion and Reach.text_ok(proposal.get("exception"),120) and "\n" not in proposal.exception:
			reason = proposal.exception
			dc -= 2
	var roll := Party.check(s.party[actor],skill,dc,rng,s.get("discretion",true))
	var report := str(roll.report)
	if watch:
		report += " (Night watch, DC −1)"
	if reason:
		report += " (Rule of Cool, DC −2: " + reason + ")"
	var verdict := " · Success." if roll.success else " · Failure."
	if roll.get("critical", false) and roll.success:
		verdict = " · Critical Success! (Natural 20)"
		if "Blessed" not in s.party[actor].conditions:
			s.party[actor].conditions.append("Blessed")
			verdict += " Inspired (Blessed)."
	elif not roll.success:
		var fumble: bool = roll.get("fumble", false)
		if fumble:
			verdict = " · Critical Failure! (Natural 1)"
		if risk != "none" or fumble:
			var pc: Dictionary = s.party[actor]
			var dmg := 0
			if risk == "moderate":
				dmg = Rules.roll(rng, 2 if fumble else 1, 6)
			elif risk == "minor" or fumble:
				dmg = Rules.roll(rng, 1, 4)
			if dmg > 0 and int(pc.hp) > 1:
				var taken := mini(dmg, int(pc.hp) - 1)
				pc.hp = int(pc.hp) - taken
				verdict += " %s takes %d mishap damage (%d/%d HP)." % [pc.name, taken, pc.hp, pc.max_hp]
	return {"text":report + verdict,"success":roll.success,"critical":roll.get("critical",false),"fumble":roll.get("fumble",false)}

static func _reserved(s,site,scene) -> Array:
	var cells: Array = scene.rocks.duplicate()
	for feature in s.world.places[site].get("features",[]):
		cells.append(feature.at)
	if scene.has("shore"):
		cells.append(Grid.waterfront.points.find(Vector2i(-2,2)))
		cells.append(Grid.waterfront.points.find(Vector2i(9,5)))
	if not s.has("story"):
		cells.append_array([scene.gate,scene.relic,scene.keeper])
	var survey = s.get("survey")
	if survey is Dictionary and survey.get("props") is Dictionary:
		var prop = survey.props.get(site)
		if prop is Dictionary:
			cells.append(prop.get("at",-1))
	return cells

static func valid(s) -> bool:
	if not s.get("discretion") is bool or not s.get("marks") is Dictionary or not s.get("bonds") is Dictionary:
		return false
	for key in s.bonds:
		if key not in s.party or not s.bonds[key] is int or abs(s.bonds[key]) > 3:
			return false
	for site in s.marks:
		if site not in s.world.places or not s.marks[site] is Array or s.marks[site].size() > 8:
			return false
		var scene = s.scene if site == s.world.id else s.world.places[site].away.scene
		var occupied := _reserved(s,site,scene)
		for mark in s.marks[site]:
			if not mark is Dictionary or not Grid.cell(mark.get("at"),Grid.count(scene)) or mark.at in occupied:
				return false
			if not Grid.occupiable(scene,mark.at):
				return false
			if not Reach.text_ok(mark.get("label"),20) or not Reach.text_ok(mark.get("id"),32) or mark.get("asset") != "":
				return false
			occupied.append(mark.at)
	return true

static func apply(s, actor, op, proposal) -> String:
	if not proposal is Dictionary or proposal.size() != 1:
		return ""
	if actor not in s.party or s.party[actor].get("site",s.world.id) != s.world.id or s.party[actor].at != s.at:
		return ""
	if op == "talk" and proposal.get("bond") in ["warmer","cooler"]:
		var delta := 1 if proposal.bond == "warmer" else -1
		s.bonds[actor] = clampi(s.bonds.get(actor,0) + delta,-3,3)
		return ("Rapport %d" if s.has("story") else "Keeper rapport %d") % s.bonds[actor]
	if op != "attempt" or not Reach.text_ok(proposal.get("object"),20):
		return ""
	var label: String = proposal.object.strip_edges()
	if "\n" in label or ":" in label or label.to_lower() in ["none","null"]:
		return ""
	if not s.has("story") and label.to_lower() in ["pearl","gate","keeper"]:
		return ""
	var site: String = s.world.id
	if not Grid.occupiable(s.scene,s.at) or s.at in _reserved(s,site,s.scene):
		return ""
	var marks: Array = s.marks.get(site,[])
	if marks.size() >= 8:
		return ""
	for item in marks:
		if item.at == s.at:
			return ""
	marks.append({"id":"mark_" + str(s.turn),"at":s.at,"label":label,"asset":""})
	s.marks[site] = marks
	return "Left here: " + label

static func extract(s,actor,op,prose,models) -> String:
	if not models or not prose or op not in ["attempt","talk"]:
		return ""
	var question := """If an enduring small physical object or marking was left on the ground here, return {"object":"short label"}. Otherwise return {}. No inventory, landmarks or characters."""
	if op == "talk":
		question = """If the speaker's trust changed, return {"bond":"warmer"} or {"bond":"cooler"}. Otherwise return {}."""
	var effect = await models.structured(question + "\nNarration: " + prose)
	return apply(s,actor,op,effect)
