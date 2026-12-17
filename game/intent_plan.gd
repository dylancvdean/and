extends RefCounted

# The planner may propose gifts. Only the host can choose the source actor or authorize
# payment. Confirmation stores only IDs and is revalidated against current state.
const Simulation = preload("res://game/simulation.gd")
const Residents = preload("res://game/residents.gd")

static func resources(s: Dictionary, actor: String) -> Dictionary:
	if s.combat or not s.has("story") or s.party[actor].hp <= 0:
		return {}
	var v := Simulation.rules_view(s)
	var giver: Dictionary = v.actors[actor]
	var recipients := {}
	for npc in Residents.public_view(s,actor):
		if npc.at == s.party[actor].at and npc.id in v.actors and v.actors[npc.id].alive:
			recipients[npc.id] = npc.name
	for id in s.party:
		var pc: Dictionary = s.party[id]
		if id != actor and pc.site == s.world.id and pc.at == s.party[actor].at and pc.hp > 0:
			recipients[id] = pc.name
	var items := {}
	for id in giver.inventory:
		if id in v.items and id not in giver.equipment.values() and int(v.items[id].get("qty",1)) == 1:
			items[id] = v.items[id].name
	return {"recipients":recipients,"items":items,"gold":giver.gold_gp}

static func gift(s: Dictionary, actor: String, proposal: Dictionary) -> Dictionary:
	var available := resources(s,actor)
	var to = proposal.get("to")
	if not available or not to is String or to not in available.recipients:
		return {}
	var value := ""
	var effect := {"op":"transfer_item","from":actor,"to":to}
	var target := [to]
	if proposal.has("amount") and not proposal.has("item_id"):
		var n = proposal.amount
		if typeof(n) not in [TYPE_INT,TYPE_FLOAT] or n < 1 or n > available.gold or n != int(n):
			return {}
		value = "%d gold" % int(n)
		effect.op = "transfer_gold"
		effect.amount = int(n)
		target.append(int(n))
	elif proposal.get("item_id") is String and proposal.item_id in available.items:
		value = available.items[proposal.item_id]
		effect.item_id = proposal.item_id
		target.append(proposal.item_id)
	else:
		return {}
	var label := "%s gives %s to %s" % [s.party[actor].name,value,available.recipients[to]]
	var encoded := JSON.stringify(target)
	if encoded.length() > 80 or label.length() > 160:
		return {}
	return {"option":{"op":"gift","target":encoded,"label":label},"effect":effect}

static func confirm(s: Dictionary, actor: String, option: Dictionary, rng: RandomNumberGenerator) -> String:
	var args = JSON.parse_string(option.target)
	if not args is Array or args.size() != 2:
		return ""
	var proposal := {"to":args[0]}
	proposal["item_id" if args[1] is String else "amount"] = args[1]
	var validated := gift(s,actor,proposal)
	if not validated or validated.option != option:
		return ""
	var result := Simulation.run_effects(s,actor,{"effects":[validated.effect]},rng)
	return result.receipt if result.ok else ""
