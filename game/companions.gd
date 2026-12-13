extends RefCounted

const Grid = preload("res://game/board.gd")
const REACTIONS = {
	"aid":{"default":1,"Healer":2,"Paladin":2},
	"victory":{"default":1,"Guardian":2},
	"retreat":{"default":-1,"Rogue":1,"Ranger":1},
	"promise_kept":{"default":1,"Paladin":2},
	"promise_broken":{"default":-1,"Paladin":-2},
	"discovery":{"default":0,"Mage":2,"Ranger":1}
}
const TOPICS = {"aid":"Ask about helping allies","victory":"Reflect on the victory","retreat":"Discuss the retreat",
	"promise_kept":"Discuss the promise you kept","promise_broken":"Discuss the broken promise","discovery":"Discuss the discovery"}

static func valid(s: Dictionary) -> bool:
	var approval = s.get("companion_approval",{})
	if not approval is Dictionary:
		return false
	for id in approval:
		if id not in s.party or not s.party[id].ai or not approval[id] is Dictionary:
			return false
		for actor in approval[id]:
			var bond = approval[id][actor]
			if actor not in s.party or s.party[actor].ai or not bond is Dictionary or not bond.has_all(["score","event"]):
				return false
			var score = bond.get("score")
			if typeof(score) not in [TYPE_FLOAT,TYPE_INT] or score < -10 or score > 10 or score != int(score) or bond.get("event") not in REACTIONS:
				return false
			var memories = bond.get("memories",[])
			if not memories is Array or memories.size() > 4 or not memories.all(func(line):
				return line is String and line.length() <= 240 and not line.is_empty()):
				return false
	return true

static func _near(s: Dictionary, actor: String, id: String) -> bool:
	var site: String = s.get("world",{}).get("id","")
	if s.party[actor].get("site",site) != site or s.party[id].get("site",site) != site:
		return false
	return Grid.hex_distance(s.scene,s.party[actor].at,s.party[id].at) <= 2 and Grid.line_of_sight(s.scene,s.party[actor].at,s.party[id].at)

static func witnesses(s: Dictionary, actor: String) -> Array:
	return s.party.keys().filter(func(id):
		return s.party[id].ai and s.party[id].hp > 0 and _near(s,actor,id))

static func observe(s: Dictionary, fact: Dictionary):
	var event: String = {"aided":"aid","aid":"aid","victory":"victory","retreat":"retreat","discovery":"discovery"}.get(fact.kind,"")
	if event.is_empty() or fact.source == "migration":
		return
	for actor in fact.actors:
		var observed: Array = fact.get("witnesses",[])
		if fact.kind in ["aided","discovery"]:
			var nearby := witnesses(s,actor)
			observed = observed.filter(func(id): return id in nearby)
		record_action(s,actor,event,observed,fact.text)

static func record_action(s: Dictionary, actor: String, event: String, witnessed_by = null, memory := ""):
	if event not in REACTIONS or actor not in s.party or s.party[actor].ai:
		return
	if not s.has("companion_approval"):
		s.companion_approval = {}
	var eligible: Array = witnesses(s,actor) if witnessed_by == null else witnessed_by
	for id in eligible:
		if id == actor or not s.party[id].ai or s.party[id].hp <= 0:
			continue
		var companion: Dictionary = s.party[id]
		if id not in s.companion_approval:
			s.companion_approval[id] = {}
		var bonds: Dictionary = s.companion_approval[id]
		var bond: Dictionary = bonds.get(actor,{"score":0})
		var score := clampi(int(bond.score) + int(REACTIONS[event].get(companion.role,REACTIONS[event].default)),-10,10)
		bond.merge({"score":score,"event":event},true)
		if memory:
			bond.memories = (bond.get("memories",[]) + [memory]).slice(-4)
		bonds[actor] = bond

static func public_view(s: Dictionary, actor: String) -> Dictionary:
	var result := {}
	for id in s.party:
		var companion: Dictionary = s.party[id]
		if id == actor or not companion.ai:
			continue
		var bond: Dictionary = s.get("companion_approval",{}).get(id,{}).get(actor,{})
		var score := int(bond.get("score",0))
		var event: String = bond.get("event","")
		var choices := {}
		if not s.combat and _near(s,actor,id):
			choices.check_in = "Check in"
			if event:
				choices.reflect = TOPICS[event]
			if score >= 3:
				choices.trust = "Talk about trusting each other"
			elif score <= -3:
				choices.repair = "Ask how to make things right"
		result[id] = {"score":score,"event":event,"choices":choices}
		if bond.has("memories"):
			result[id].memories = bond.memories.duplicate()
	return result

static func converse(s: Dictionary, actor: String, id: String, choice: String) -> String:
	var bond: Dictionary = public_view(s,actor).get(id,{})
	if choice not in bond.get("choices",{}):
		return ""
	var reply := ""
	match choice:
		"check_in":
			reply = "I'm glad we're traveling together." if bond.score > 0 else ("I need time to see what kind of company we are." if bond.score < 0 else "Let's see what the road makes of us.")
		"reflect":
			var memories: Array = bond.get("memories",[])
			if memories:
				return "%s: I remember. %s" % [s.party[id].name,memories.back()]
			match bond.event:
				"aid":
					reply = "You stopped to help when it would have been easier to press on. I noticed."
				"victory":
					reply = "We won because we worked together. I want to remember that."
				"retreat":
					reply = "Knowing when to leave kept us alive." if s.party[id].role in ["Rogue","Ranger"] else "Walking away was hard. I'd like us to be better prepared next time."
				"promise_kept":
					reply = "Our word means something if we keep it when it's inconvenient."
				"promise_broken":
					reply = "The people who counted on us won't forget that. Neither will I."
				"discovery":
					reply = "There was more here than we expected. Let's keep looking."
		"trust":
			reply = "You've earned my trust. You won't have to face the next fight alone."
		"repair":
			reply = "I need to see a different choice, not just hear a different promise."
	return "%s: %s" % [s.party[id].name,reply]
