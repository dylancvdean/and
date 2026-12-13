extends RefCounted

const Memory = preload("res://engine/memory.gd")
const Sites = preload("res://game/sites.gd")
const Reach = preload("res://game/reach.gd")
const Survey = preload("res://game/survey.gd")
const Residents = preload("res://game/residents.gd")
const World = preload("res://game/world.gd")
const Party = preload("res://game/party.gd")
var models

func _init(provider):
	models = provider

func begin(guide := Reach.NOTES) -> Dictionary:
	if not models:
		var sample := Reach.layout(Reach.SAMPLE)
		Sites.expand(sample,1)
		return Reach.new_state(sample, Reach.OPENING)
	var intro = await models.generate(false, "DM notes: " + guide + """
The keeper stands on the stones. The loose pearl rests far from the locked gate. A wreck lies west of the court and an old winch sits on the eastern pier. The tide is rising.

Player: What does the flooded ferry court look like?
DM: """)
	if intro.is_empty():
		return {}
	intro += "\nThe ferry is trapped. Try the pearl, the eastern winch or a check at the gate."
	for attempt in 3:
		var obj = await models.structured("""Map the center of this waterfront to an 8x8 court of staggered hexes. Choose from the given tile IDs (row-major, 0-63). Use exactly five JSON keys.
name: short original location name
keeper: one integer from %s
gate: one integer from %s
relic: one integer from %s
rocks: array of four distinct integers from %s
Opening: %s""" % [options([17,18,19,25,26,33]), options([1,2,3,4,5,6]),
			options([29,30,37,38,44,45]), options([9,11,13,16,21,23,27,32,35,39,42,46,50,52,54],8), intro])
		var scene := Reach.layout(obj)
		if not scene.is_empty() and obj.size() == 5:
			Sites.expand(scene,randi_range(1,3))
			return Reach.new_state(scene, intro)
	return {}

func options(tiles: Array, count := 3) -> Array:
	tiles.shuffle()
	return tiles.slice(0,count)

func interpret(s, action, target, choices := []) -> String:
	if action.to_lower().begins_with("dm:"):
		return "ask"
	var speaking: bool = not s.get("combat") and s.at == s.scene.keeper and s.has("residents")
	if speaking and action.strip_edges().ends_with("?"):
		return "talk"
	if not models:
		if action.to_lower() in choices:
			return action.to_lower()
		if speaking:
			return "talk"
		if s.has("story"):
			return "ask" if action.ends_with("?") else "attempt"
		return Reach.scripted(action, target)
	var context := Reach.public_view(s)
	context.combat = s.get("combat",{})
	if s.has("story"):
		context.setting = s.story.premise
		context.place = s.story.sites[s.world.id].description
	elif s.has("survey"):
		context.courier = Survey.public_view(s)
	if speaking:
		context.speaker = s.residents[Residents.LOCAL[s.world.id]].name
	context.erase("journal")
	var special := "" if s.has("story") else "take (obtain pearl), open (any attempt to release the gate), "
	var proposal = await Memory.request(s,models,true,"""Classify the final player's intention. Allowed op values are talk (conversation with the local resident), """ + special + """ask (DM questions, observation), attempt (other uncertain action). Prefer specific object operations for direct requests. Inspection never takes an item or opens a gate. Never grant outcomes. Return exactly {"op":"one value"}.
Other legal operations if explicitly requested: """ + str(choices) + "\nContext: " + JSON.stringify(context), "\nSelection: " + target + "\nPlayer: " + action)
	if proposal.get("op") in ["talk","take","open","ask","attempt"] + choices:
		return proposal.op
	return ""

static func is_narration(s: Dictionary, prose: String) -> bool:
	if prose.is_empty() or prose.begins_with("Walk to tile ") or prose.begins_with("DM notes:"):
		return false
	for sentence in s.get("guide",Reach.NOTES).split("."):
		var part: String = sentence.strip_edges()
		if part.length() >= 20 and prose.findn(part) >= 0:
			return false
	var speaker := prose.get_slice(":",0).strip_edges().to_lower()
	if ":" in prose:
		if speaker in ["table","player","dm","gm"]:
			return false
		for pc in s.get("party",{}).values():
			if speaker == pc.name.to_lower():
				return false
	# Break base-model induction-head copy loops by rejecting verbatim repeats of recent DM lines.
	var norm := prose.strip_edges().to_lower()
	var recent: Array = s.get("journal", []).slice(-8)
	for entry in recent:
		for line in str(entry).split("\n"):
			if line.begins_with("DM: "):
				if line.substr(4).strip_edges().to_lower() == norm:
					return false
	return true

const STORY_EXAMPLES = """
Example exchanges (match this grounded, earthy, 2-3 sentence tabletop DM voice):
Player: I pry up the loose floorboard beside the hearth.
Table: Investigation · d20 (15) + 2 vs DC 12 · Success.
DM: The warped oak plank gives with a dry crack, kicking up a puff of peat-dust and ash. Tucked between the joists lies a wax-wrapped bundle smelling faintly of tar and bitter herbs.

Player: I swing my halberd at the warg's flank.
Table: Rowan hits Barrow warg for 9 damage (d20 (16) + 5 vs AC 12 · Flanking).
DM: Your blade bites deep behind the beast's shoulder as it lunges at your companion. Dark blood spatters the wet flagstones and the warg snarls, skidding back on hooked claws.
"""

static func _clean_prose(raw: String) -> String:
	var kept := PackedStringArray()
	for chunk in raw.split("\n"):
		var line := chunk.strip_edges()
		if line.is_empty():
			if kept.size() > 0:
				break
			continue
		var head := line.get_slice(":", 0).strip_edges().to_lower()
		if ":" in line and head in ["player", "table", "dm", "gm", "system"]:
			break
		kept.append(line)
		if kept.size() >= 2:
			break
	return " ".join(kept).left(1200)

func narrate(s, action, result) -> String:
	if not models:
		if result == "No mechanical change.":
			if s.has("story"):
				return s.story.sites[s.world.id].description
			if s.has("world") and s.world.id != "court":
				return "Search this area for a survey scrap or take a marked exit."
			return "The keeper knows the gate’s secret. Try “talk to keeper”, “take pearl” or “open gate”."
		return ""
	var facts := "Location: %s. The keeper is alive and well. Gate open: %s. Carrying: %s." % [s.scene.name, s.open, s.inventory]
	if s.has("story"):
		var site_info: Dictionary = s.story.sites[s.world.id]
		facts = "Place: %s. %s Present here: %s (%s). Shards held: %d." % [
			site_info.name, site_info.description, site_info.npc, site_info.role, Sites.balance(s)]
	var roster := PackedStringArray()
	for pc in s.get("party",{}).values():
		var bg: String = " (%s)" % pc.get("background","") if pc.get("background","") else ""
		var cond: String = " [%s]" % ", ".join(pc.conditions) if pc.get("conditions",[]) else ""
		var hp_str := "%d/%d HP" % [int(pc.get("hp",1)), int(pc.get("max_hp",1))]
		var pack_str := ", pack: %s" % ", ".join(pc.inventory) if pc.get("inventory",[]) else ""
		var bio: String = " — " + pc.get("bio","") if pc.get("bio","") else ""
		roster.append("%s, %s%s (%s%s)%s%s" % [pc.name, pc.role, bg, hp_str, pack_str, cond, bio])
	if roster.size():
		facts += "\nCompany: " + "; ".join(roster) + "."
	if s.has("world"):
		for prop in Sites.props(s):
			if int(prop.at) == int(s.get("at", -1)):
				facts += "\nStanding right at: %s." % prop.label
				break
	if s.scene.has("shore"):
		facts += "\nRope location: " + {"wreck":"western wreck","carried":"party pack","rigged":"eastern winch"}[s.scene.shore] + "."
	if s.has("world"):
		var wview := World.public_view(s)
		var bp: Dictionary = wview.get("blueprint",{})
		var phase := World.atmosphere(int(s.get("turn",0)))
		var setting_kind := "%s %s (%s floor, %s light)" % [
			"Indoor" if bp.get("indoors",false) else "Outdoor",
			bp.get("archetype","wilds"), bp.get("floor","moss"), bp.get("lighting","torch")]
		var exit_names: Array = wview.get("destinations",{}).values()
		facts += "\nSetting: %s at %s. Time: %s. Exits: %s." % [
			setting_kind, s.scene.name, phase.label, ", ".join(exit_names)]
		var prop_names := []
		for prop in Sites.props(s).slice(0, 6):
			prop_names.append(prop.label)
		if prop_names:
			facts += "\nVisible nearby: " + ", ".join(prop_names) + "."
		var clues := Sites.discovered_lore(s)
		if clues:
			facts += "\nClues uncovered: " + " ".join(clues.slice(-2))
	if s.has("survey") and not s.has("story"):
		var courier := Survey.public_view(s)
		facts += "\nCourier objective: " + courier.objective
		if courier.alliance:
			facts += " Crew: " + courier.alliance
	if s.get("combat"):
		var intent := Party.foe_intent(s)
		var foe_state := " (Bloodied)" if intent.get("bloodied",false) else ""
		facts += "\nActive fight: %s%s, %d/%d HP, Round %d. Next threat: %s." % [s.combat.name,foe_state,s.combat.hp,s.combat.max_hp,s.combat.round,intent.get("title","Strike")]
	# Private events and host notes can only affect public text via explicitly
	# approved facts. The public transcript uses a separately editable guide.
	var prompt: String = "DM Notebook\nTone & rules: " + s.get("guide",Reach.NOTES) + "\n" + facts
	if s.has("story"):
		prompt += STORY_EXAMPLES
	else:
		prompt += """
Player: I wet my fingers in the shallows.
Table: The water is cold.
DM: Your fingertips sting. A tiny silver fish darts between them and vanishes under a stone.
"""
	var suffix: String = "\nPlayer: " + action + "\nTable: " + result + "\nDM: "
	var guard_on: bool = true
	if models and "config" in models and models.config is Dictionary:
		guard_on = bool(models.config.get("review_guard", true))
	for attempt in 2:
		var try_suffix := suffix if attempt == 0 else suffix + "In response, "
		var raw_prose = await Memory.request(s,models,false,prompt,try_suffix)
		var prose := _clean_prose(("In response, " + raw_prose) if attempt > 0 and raw_prose else raw_prose)
		if not is_narration(s,prose):
			continue
		if not guard_on:
			return prose
		var review = await models.structured("""Review this DM narration against the mechanical Table ruling.
APPROVE rich sensory atmosphere, weather, body language, and natural NPC dialogue.
REJECT ONLY if the narration directly contradicts the roll outcome (success vs failure), invents un-earned items/gold/healing, or kills/maims a character not killed by the ruling.
Output exactly {"verdict":"accept"} or {"verdict":"reject"}.
Context: %s
Ruling: %s
Narration: %s""" % [facts, result, prose])
		if review.get("verdict") == "accept":
			return prose
	return ""

func loom(s: Dictionary, count := 3) -> Array:
	var n := clampi(count, 2, 5)
	if not s.get("journal") is Array or s.journal.is_empty():
		return []
	var entry: String = s.journal.back()
	var dm_idx := entry.rfind("\nDM: ")
	var prefix := entry.left(dm_idx) if dm_idx >= 0 else entry
	var table_idx := prefix.find("\nTable: ")
	var action := prefix.left(table_idx).strip_edges() if table_idx >= 0 else prefix.strip_edges()
	var ruling := prefix.substr(table_idx + 8).strip_edges() if table_idx >= 0 else "The moment hangs in the air."
	if not models:
		var place: String = s.get("scene", {}).get("name", "the hall")
		var tones := [
			"Candlelight gutters across %s as the silence settles—every shadow seems to lean a fraction closer." % place,
			"Steel, damp stone, and old smoke hang heavy in %s; whatever comes next will not wait long." % place,
			"A distant timber creaks in %s, and for a heartbeat your company feels the weight of unseen eyes." % place,
			"Dust drifts down through the gloom of %s while the aftermath of the turn echoes off the walls." % place,
			"The air in %s cools noticeably, carrying a faint tang of iron and rain from beyond the threshold." % place
		]
		return tones.slice(0, n)
	var prior := s.duplicate(true)
	prior.journal.pop_back()
	var branches := []
	for i in n:
		var prose := await narrate(prior, action, ruling)
		if prose and prose not in branches:
			branches.append(prose)
	return branches
