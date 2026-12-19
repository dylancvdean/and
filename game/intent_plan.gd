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
		if id != actor and pc.get("site",s.world.id) == s.world.id and pc.at == s.party[actor].at and pc.hp > 0:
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

const Party = preload("res://game/party.gd")
const Grid = preload("res://game/board.gd")
const Items = preload("res://rules/items.gd")
const Combat = preload("res://game/combat.gd")

# A proposal names resources and actions, never numerical outcomes or arbitrary
# state patches. Validate the entire chain on a private candidate before use.
static func options(s: Dictionary, actor: String, include_stock := true) -> Dictionary:
	var owned := {}
	var stock := {}
	var people := {}
	for iid in s.loadouts[actor].inventory:
		owned[iid] = s.items[iid].name
	if not s.combat:
		for npc in Residents.public_view(s,actor):
			if npc.at == s.party[actor].at:
				people[npc.id] = npc.name
				if not include_stock:
					continue
				for iid in Simulation.ensure_npc_stock(s,npc.id):
					stock[iid] = {"owner":npc.id,"name":s.items[iid].name}
	return {"owned":owned,"people_here":people,"stock":stock,"hex":s.party[actor].at,
		"surfaces":s.world.places[s.world.id].get("surfaces",{}),"foes":Party.foes(s)}

static func propose(s: Dictionary, actor: String, steps) -> Dictionary:
	if not steps is Array or steps.size() not in range(1,4) or s.active_confrontation or s.party[actor].hp <= 0:
		return {}
	if s.combat and Party.current(s) != actor:
		return {}
	var available := options(s,actor,steps.size() == 1 and steps[0] is Array and steps[0].size() == 3 and steps[0][0] == "steal")
	var labels := PackedStringArray()
	var used := {}
	for step in steps:
		if not step is Array or step.size() != 3 or not step[0] is String or not step[1] is String:
			return {}
		var iid: String = step[1]
		if iid in used or iid not in s.items:
			return {}
		used[iid] = true
		var item: Dictionary = s.items[iid]
		var target = step[2]
		if step[0] == "steal":
			if steps.size() != 1 or iid not in available.stock or target != available.stock[iid].owner:
				return {}
			labels.append("Steal %s from %s (risk confrontation)" % [item.name,available.people_here[target]])
			continue
		if iid not in available.owned:
			return {}
		match step[0]:
			"give":
				var transfer := gift(s,actor,{"to":target,"item_id":iid})
				if not transfer:
					return {}
				labels.append(transfer.option.label)
			"treat","return":
				if not target is String or target not in available.people_here or iid in s.loadouts[actor].equipment.values():
					return {}
				if step[0] == "treat":
					var body: Dictionary = s.bodies[target]
					if body.hp >= body.max_hp or Items.template(item).get("use") != "potion":
						return {}
					labels.append("Treat %s with %s" % [available.people_here[target],item.name])
				else:
					if s.get("stolen",{}).get(iid) != target:
						return {}
					labels.append("Return %s to %s" % [item.name,available.people_here[target]])
			"pour","ignite":
				if typeof(target) not in [TYPE_FLOAT,TYPE_INT] or target != int(target) or not Grid.cell(target,Grid.count(s.scene)):
					return {}
				var tile := int(target)
				if not Grid.occupiable(s.scene,tile) or (tile != s.party[actor].at and tile not in Grid.neighbors(s.scene,s.party[actor].at)):
					return {}
				if step[0] == "pour" and item.catalog_id != "oil_flask":
					return {}
				if step[0] == "ignite" and item.catalog_id not in ["torch","alchemists_fire"]:
					return {}
				labels.append("%s %s at hex %d" % ["Pour" if step[0] == "pour" else "Ignite with",item.name,tile])
			_:
				return {}
	var packed := JSON.stringify([s.turn,preload("res://engine/store.gd").normalized(steps)])
	var label := " then ".join(labels)
	if packed.length() > 512 or label.length() > 160:
		return {}
	return {"op":"sequence","target":packed,"label":label}

static func execute(s: Dictionary, actor: String, option: Dictionary, rng: RandomNumberGenerator) -> String:
	var data = preload("res://engine/store.gd").normalized(JSON.parse_string(option.target))
	if not data is Array or data.size() != 2 or data[0] != s.turn or propose(s,actor,data[1]) != option:
		return ""
	var lines := PackedStringArray()
	for step in data[1]:
		var iid: String = step[1]
		var item: Dictionary = s.items[iid]
		var target = step[2]
		match step[0]:
			"give":
				var transfer := gift(s,actor,{"to":target,"item_id":iid})
				if not transfer:
					return ""
				var result := Simulation.run_effects(s,actor,{"effects":[transfer.effect]},rng)
				if not result.ok:
					return ""
				lines.append(result.receipt)
			"steal":
				var roll := Party.check(s.party[actor],"sleight of hand",14,rng)
				lines.append(roll.report)
				if roll.success:
					s.loadouts[target].stock.erase(iid)
					s.loadouts[actor].inventory.append(iid)
					if not s.has("stolen"):
						s.stolen = {}
					s.stolen[iid] = target
					lines.append("%s stole %s." % [s.party[actor].name,item.name])
				else:
					lines.append("The theft failed.")
				var crime := Simulation.report_crime(s,actor,"theft",s.party[actor].at,target,iid if roll.success else "")
				if crime:
					lines.append(crime)
			"return":
				s.loadouts[actor].inventory.erase(iid)
				s.loadouts[target].stock.append(iid)
				lines.append("Returned %s to %s." % [item.name,Residents.display_name(s,target)])
			"treat":
				var body: Dictionary = s.bodies[target]
				if body.hp >= body.max_hp:
					return ""
				var effect: Dictionary = Party._consume(s,actor,"potion",iid).effect
				var healed := mini(body.max_hp-body.hp,Party.Rules.roll(rng,effect.heal_dice[0],effect.heal_dice[1])+int(effect.get("heal_flat",0)))
				body.hp += healed
				lines.append("%s regains %d HP." % [Residents.display_name(s,target),healed])
			"pour","ignite":
				var tile := int(target)
				var view := Simulation.rules_view(s)
				var kind := "oil" if step[0] == "pour" else "fire"
				var result := Combat.apply_surface(view,s.world.id,tile,kind,3,rng,false)
				if not result.ok:
					return ""
				var surfaces: Dictionary = view.sites[s.world.id].surfaces
				surfaces[str(tile)].created = s.turn + 1
				s.world.places[s.world.id].surfaces = surfaces
				lines.append("%s creates %s at hex %d." % [item.name,kind,tile])
				if item.catalog_id != "torch":
					item.qty -= 1
					if item.qty == 0:
						s.loadouts[actor].inventory.erase(iid)
						s.items.erase(iid)
				var damage: int = result.damage
				if item.catalog_id == "alchemists_fire":
					damage += Party.Rules.roll(rng,1,4)
				if damage:
					lines.append(Simulation.blast(s,actor,tile,damage,rng))
	if s.combat:
		lines.append(Party.finish_stunt(s,actor,rng))
	return " ".join(lines)
