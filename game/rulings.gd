extends RefCounted

const Reach = preload("res://game/reach.gd")
const Party = preload("res://game/party.gd")
const Grid = preload("res://game/board.gd")
const Chronicle = preload("res://game/chronicle.gd")

const Rules = preload("res://rules/fifth.gd")
const RESIDENT_ACTIONS = {"kill":["Kill","killed"],"harm":["Attack","harmed"],"knock_out":["Knock out","harmed"],"aid":["Aid","aided"]}

static func clarification_actions(s: Dictionary, actor: String) -> Array:
	var actions := []
	if s.party[actor].hp <= 0 or (s.combat and Party.current(s) != actor):
		return actions
	if not s.combat:
		actions.append({"op":"wait","target":"","label":"Wait — do not act now"})
		for id in Chronicle.present(s):
			for op in RESIDENT_ACTIONS:
				actions.append({"op":op,"target":id,"label":"%s %s" % [RESIDENT_ACTIONS[op][0],s.residents[id].name]})
	for op in Party.actions(s,actor):
		if op == "challenge" and s.has("blocked_site"):
			continue
		var focus := Party.focus(s) if s.combat else ""
		var label: String = op.replace("_"," ").capitalize()
		if focus and op in ["attack","advance","push","shove","mark"] + Party.OFFENSIVE_SPELLS:
			label += " · " + str(s.combat.name)
		actions.append({"op":op,"target":focus,"label":label})
	for op in ["jump","climb"]:
		var destinations := Party.jump_options(s,actor).keys() if op == "jump" else Party.climb_options(s,actor)
		for tile in destinations:
			actions.append({"op":op,"target":str(tile),"label":"%s to hex %d" % [op.capitalize(),tile]})
	return actions

static func clarification_option(proposal, legal: Array) -> Dictionary:
	if not proposal is Dictionary or not proposal.get("op") is String or not proposal.get("target") is String:
		return {}
	for option in legal:
		if option.op == proposal.op and option.target == proposal.target:
			return option
	return {}

static func clarification(proposal, legal: Array) -> Dictionary:
	if not proposal is Dictionary or not Reach.text_ok(proposal.get("question"),240) or not proposal.get("options") is Array:
		return {}
	var options := []
	for proposed in proposal.options:
		var option := clarification_option(proposed,legal)
		if option and option not in options:
			options.append(option)
		if options.size() == 4:
			break
	return {"question":proposal.question,"options":options} if options.size() >= 2 else {}

static func clarification_reply(s: Dictionary, text: String, options: Array) -> Dictionary:
	var reply := text.to_lower().strip_edges().rstrip(".!?").strip_edges()
	for prefix in ["can i go with ","can we go with ","i'll go with ","i choose "]:
		if reply.begins_with(prefix):
			reply = reply.trim_prefix(prefix)
			break
	var rejected := Chronicle.rejected_reference(reply)
	var matches := matching_options(s,rejected if rejected else reply,options)
	if rejected:
		return {"remaining":options.filter(func(option): return option not in matches)}
	return {"chosen":matches[0]} if matches.size() == 1 else {}

static func matching_options(s: Dictionary, reply: String, options: Array) -> Array:
	var ordinal := reply.trim_prefix("option ").trim_prefix("the ").trim_suffix(" one")
	var index := ["first","second","third","fourth"].find(ordinal)
	if ordinal.is_valid_int():
		index = int(ordinal) - 1
	if index in range(options.size()):
		return [options[index]]
	for option in options:
		if reply == option.label.to_lower() or (option.op == "wait" and reply in ["wait","do nothing"]):
			return [option]
	var target := Chronicle.clarification_reference(s,reply)
	return options.filter(func(option): return option.op in RESIDENT_ACTIONS and option.target == target) if target else []

static func clarified_resident(s: Dictionary, actor: String, option: Dictionary, adjustment: int, rng) -> String:
	var action := str(option.label)
	var kind: String = RESIDENT_ACTIONS[option.op][1]
	var intent: String = ("kill" if kind == "killed" else "stab" if kind == "harmed" else "aid") + " " + s.residents[option.target].name
	var verdict := Chronicle.check(s,actor,intent,{"kind":kind,"target":option.target})
	if verdict.has("error"):
		return ""
	var decision := await adjudicate(s,actor,action,null,adjustment,rng)
	if not decision.success:
		return decision.text
	var fact := Chronicle.commit(s,actor,verdict,"engine")
	return decision.text + (" " + fact if fact else "")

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
	if not s.get("discretion") is bool or not s.get("marks") is Dictionary:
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
		var present := Chronicle.present(s)
		if present.is_empty():
			return ""
		var delta := 1 if proposal.bond == "warmer" else -1
		var bonds: Dictionary = s.residents[present[0]].bonds
		bonds[actor] = clampi(bonds.get(actor,0) + delta,-3,3)
		return ("Rapport %d" if s.has("story") else "Keeper rapport %d") % bonds[actor]
	if op != "attempt":
		return ""
	# Bounded composable world effects on freeform attempts:
	if proposal.has("supply") and proposal.supply in [Party.TONIC, Party.ANTITOXIN, Party.SMOKE, Party.OIL]:
		var pc: Dictionary = s.party[actor]
		if Party.supply_count(s,actor,proposal.supply) < 4:
			Party.give_supply(s,actor,proposal.supply)
			return "%s recovers %s." % [pc.name, proposal.supply]
		return ""
	if proposal.has("condition") and proposal.condition in ["Blessed", "Poisoned", "Frightened", "Prone"]:
		var pc: Dictionary = s.party[actor]
		if proposal.condition not in pc.conditions:
			pc.conditions.append(proposal.condition)
			return "%s becomes %s." % [pc.name, proposal.condition]
		return ""
	if proposal.has("gold") and s.has("quests") and typeof(proposal.gold) in [TYPE_INT, TYPE_FLOAT]:
		var delta := clampi(int(proposal.gold), -25, 15)
		if delta < 0 and int(s.quests.get("gold", 0)) < absi(delta):
			return ""
		if delta != 0:
			s.quests.gold = maxi(0, int(s.quests.get("gold", 0)) + delta)
			return "Gold %+d crowns (%d held)." % [delta, int(s.quests.gold)]
		return ""
	if not Reach.text_ok(proposal.get("object"),20):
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
	var question := """Extract ONE bounded mechanical consequence from this narration, or return {}. Allowed single-key JSON forms:
- {"object":"short label"} if an enduring physical mark/object was left on the ground
- {"supply":"Tonic"|"Antitoxin"|"Smoke vial"|"Whetstone oil"} if the character salvaged/improvised a common supply
- {"condition":"Blessed"|"Poisoned"|"Frightened"|"Prone"} if a condition was clearly inflicted or granted
- {"gold":-25..15} if gold crowns were spent (negative, e.g. bribe/tip) or recovered (positive, small find)"""
	if op == "talk":
		question = """If the speaker's trust changed, return {"bond":"warmer"} or {"bond":"cooler"}. Otherwise return {}."""
	var effect = await models.structured(question + "\nNarration: " + prose)
	return apply(s,actor,op,effect)
