extends RefCounted

const Reach = preload("res://game/reach.gd")
var models

func _init(provider):
	models = provider

func begin(guide := Reach.NOTES) -> Dictionary:
	if not models:
		return Reach.new_state(Reach.layout(Reach.SAMPLE), Reach.OPENING)
	var intro = await models.generate(false, "DM notes: " + guide + """
The keeper stands on the stones. The loose pearl rests far from the locked gate. The tide is rising.

Player: What does the flooded ferry court look like?
DM: """)
	if intro.is_empty():
		return {}
	intro += "\nThe ferry is trapped. Find the loose pearl or force the tide gate."
	for attempt in 3:
		var obj = await models.structured("""Map this opening to an 8x8 stone court. Choose from the given tile IDs (row-major, 0-63). Use exactly five JSON keys.
name: short original location name
keeper: one integer from %s
gate: one integer from %s
relic: one integer from %s
rocks: array of four distinct integers from %s
Opening: %s""" % [options([17,18,19,25,26,33]), options([1,2,3,4,5,6]),
			options([29,30,37,38,44,45]), options([9,11,13,16,21,23,27,32,35,39,42,46,50,52,54],8), intro])
		var scene := Reach.layout(obj)
		if not scene.is_empty():
			return Reach.new_state(scene, intro)
	return {}

func options(tiles: Array, count := 3) -> Array:
	tiles.shuffle()
	return tiles.slice(0,count)

func interpret(s, action, target, choices := []) -> String:
	if action.to_lower().begins_with("dm:"):
		return "ask"
	if not models:
		if action.to_lower() in choices:
			return action.to_lower()
		return Reach.scripted(action, target)
	var context := Reach.public_view(s)
	context.combat = s.get("combat",{})
	context.journal = context.journal.slice(-3)
	var proposal = await models.structured("""Classify the final player's intention. Allowed op values are talk (keeper), take (obtain pearl), open (any attempt to release the gate), ask (DM questions, observation, conversation), attempt (other uncertain action). Never grant outcomes. Return exactly {"op":"one value"}.
Other legal operations if explicitly requested: """ + str(choices) + "\nContext: " + JSON.stringify(context) + "\nSelection: " + target + "\nPlayer: " + action)
	if proposal.get("op") in ["talk","take","open","ask","attempt"] + choices:
		return proposal.op
	return ""

func narrate(s, action, result) -> String:
	if not models:
		if result == "No mechanical change.":
			if s.has("world") and s.world.id != "court":
				return "Search this area for a survey scrap or take a marked exit."
			return "The keeper knows the gate’s secret. Try “talk to keeper”, “take pearl” or “open gate”."
		return ""
	var transcript := "\n".join(s.journal.slice(-5))
	var facts := "Location: %s. The keeper is alive and well. Gate open: %s. Carrying: %s." % [s.scene.name, s.open, s.inventory]
	if s.has("world"):
		facts += " " + s.world.region.premise + " Difficulty: " + s.difficulty
	# Private events and host notes can only affect public text via explicitly
	# approved facts. The public transcript uses a separately editable guide.
	var prompt: String = "DM notes: " + s.get("guide",Reach.NOTES) + "\n" + facts + "\nEarlier: " + s.get("summary","") + """
Session transcript
Player: I wet my fingers in the shallows.
Table: The water is cold.
DM: Your fingertips sting. A tiny silver fish darts between them and vanishes under a stone.

DM: """ + transcript + "\nPlayer: " + action + "\nTable: " + result + "\nDM:"
	for attempt in 2:
		var prose = await models.generate(false, prompt)
		prose = prose.split("\n")[0]
		if prose.is_empty() or prose.begins_with("Table:") or prose.begins_with("Player:") or prose.begins_with("DM:"):
			continue
		var review = await models.structured("""Approve sensory details and dialogue. Reject only contradictions of the ruling, invented serious injuries or death, or changes to inventory or gate state beyond the ruling. Output exactly {"verdict":"accept"} or {"verdict":"reject"}.
""" + facts + "\nRuling: " + result + "\nNarration: " + prose)
		if review.get("verdict") == "accept":
			return prose
		prompt += " " + result + " "
	return ""
