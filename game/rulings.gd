extends RefCounted

const Reach = preload("res://game/reach.gd")
const Party = preload("res://game/party.gd")
const Grid = preload("res://game/board.gd")

# Only the host may change these bounds. Model replies are proposals.
static func adjudicate(s, actor, action, models, adjustment: int, rng) -> Dictionary:
	var skill := "investigation"
	var dc := 12 + adjustment
	var watch: bool = "keep_watch" in s.survey.history
	if watch:
		dc -= 1
	var reason := ""
	if models:
		var proposal = await models.structured("""Choose the most applicable skill for this uncertain action. A resourceful plan that uses a specific established detail of the scene can receive one modest exception. Return {"skill":"one skill","exception":"brief justification, or empty string"}. No results.
Skills: %s
Location: %s
Recent events: %s
Player: %s""" % [Party.SKILLS.keys(),s.scene.name,s.journal.slice(-3),action])
		if proposal.get("skill") in Party.SKILLS:
			skill = proposal.skill
		if s.discretion and Reach.text_ok(proposal.get("exception"),120) and "\n" not in proposal.exception:
			reason = proposal.exception
			dc -= 2
	var roll := Party.check(s.party[actor],skill,dc,rng)
	var report := str(roll.report)
	if watch:
		report += " (Night watch, DC −1)"
	if reason:
		report += " (Rule of Cool, DC −2: " + reason + ")"
	return {"text":report + (" · Success." if roll.success else " · Failure."),"success":roll.success}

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
		var occupied = scene.rocks.duplicate()
		for mark in s.marks[site]:
			if not mark is Dictionary or not Grid.cell(mark.get("at"),Grid.count(scene)) or mark.at in occupied:
				return false
			if not Reach.text_ok(mark.get("label"),20) or not Reach.text_ok(mark.get("id"),32) or mark.get("asset") != "":
				return false
			occupied.append(mark.at)
	return true

static func apply(s, actor, op, proposal) -> String:
	if not proposal is Dictionary or proposal.size() != 1:
		return ""
	if op == "talk" and proposal.get("bond") in ["warmer","cooler"]:
		var delta := 1 if proposal.bond == "warmer" else -1
		s.bonds[actor] = clampi(s.bonds.get(actor,0) + delta,-3,3)
		return "Keeper rapport %d" % s.bonds[actor]
	if op != "attempt" or not Reach.text_ok(proposal.get("object"),20):
		return ""
	var label: String = proposal.object.strip_edges()
	if "\n" in label or ":" in label or label.to_lower() in ["none","null","pearl","gate","keeper"]:
		return ""
	var site: String = s.world.id
	if s.scene.has("shore") and s.at in [Grid.waterfront.points.find(Vector2i(-2,2)),Grid.waterfront.points.find(Vector2i(9,5))]:
		return ""
	if s.at == s.survey.props[site].at:
		return ""
	var marks: Array = s.marks.get(site,[])
	if marks.size() >= 8 or s.at in [s.scene.gate,s.scene.relic,s.scene.keeper]:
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
		question = """If the keeper's trust changed, return {"bond":"warmer"} or {"bond":"cooler"}. Otherwise return {}."""
	var effect = await models.structured(question + "\nNarration: " + prose)
	return apply(s,actor,op,effect)
