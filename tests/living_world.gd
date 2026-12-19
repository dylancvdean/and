extends SceneTree

const Game = preload("res://game/expedition.gd")
const Sim = Game.Simulation
const Memory = Sim.LongMemory

class Planner:
	var steps := []
	var reviews := []
	var prompts := []
	func structured(prompt: String):
		if prompt.begins_with("Classify"):
			return {"op":"attempt"}
		if prompt.begins_with("Propose one supported"):
			return {"op":"sequence","steps":steps}
		if prompt.begins_with("Check a draft"):
			reviews.append(prompt)
			return {"grounded":true}
		return {}
	func generate(_chat,prompt):
		prompts.append(prompt)
		return "The air smells of rain."

var model := Planner.new()
var game := Game.new(model)

func _initialize():
	run.call_deferred()

func offer(s: Dictionary, steps: Array, text: String) -> Dictionary:
	model.steps = steps
	var proposal := await game.turn(s,"host",text,"",-1)
	assert(proposal and proposal.state.has("clarifications"),str(proposal.get("state",{}).get("journal",[])).right(250))
	assert(Game.valid(proposal.state))
	return proposal.state

func accept(s: Dictionary) -> Dictionary:
	var cmd := "/clarify_pick %s 0" % s.clarifications.host.id
	var result := await game.turn(s,"host",cmd,"",-1)
	assert(result and Game.valid(result.state))
	return result.state

func run():
	var setup := Game.new(null)
	var s := await setup.begin_story(Game.Stories.TEMPLATES[0])
	assert(await setup.initialize(s,false,"standard"))
	game.rng.seed = 4
	s = (await game.turn(s,"host","","",s.scene.keeper)).state
	var npc := Game.Residents.local_id(s)
	var tile: int = s.at
	for item in ["oil_flask","torch"]:
		s.items[item] = Sim.Items.create_instance(item,item)
		s.loadouts.host.inventory.append(item)
	var plan: Array = JSON.parse_string(JSON.stringify([["pour","oil_flask",tile],["ignite","torch",tile]]))
	var pending := await offer(s,plan,"I pour oil here and ignite it with my torch.")
	assert(pending.turn == s.turn and pending.items.has("oil_flask"))
	var cancelled := await game.turn(pending,"host","/clarify_pick %s 1" % pending.clarifications.host.id,"",-1)
	assert(cancelled.state == s)
	var stale := pending.duplicate(true)
	stale.loadouts.host.inventory.erase("torch")
	var seed_before := game.rng.state
	var rejected := await accept(stale)
	assert(rejected.turn == s.turn and rejected.items.has("oil_flask") and game.rng.state == seed_before)
	var fire := await accept(pending)
	assert(fire.turn == s.turn+1 and "oil_flask" not in fire.items)
	assert(fire.party.host.hp < s.party.host.hp and fire.bodies[npc].hp < s.bodies[npc].hp)
	assert(Game.Quests._lead_status(fire.quests,"care_"+npc) == "active")
	assert(fire.active_confrontation.witness_id)
	assert(model.prompts.back().count("I pour oil here and ignite it with my torch.") == 1)
	assert(fire.memory.chronicle.facts.any(func(f): return f.kind == "crime" and f.turn == fire.turn))
	var corrupt := fire.duplicate(true)
	corrupt.active_confrontation.erase("culprit_id")
	assert(not Game.valid(corrupt))
	var restored: Dictionary = Game.Reach.Store.normalized(JSON.parse_string(JSON.stringify(fire)))
	assert(Game.upgrade(restored) and restored == fire)
	assert(model.reviews and ('"turn":%d' % fire.turn) in model.reviews.back())
	assert(not await game.turn(fire,"host","/rest long","",-1))
	var fight := await game.turn(fire,"host","/crime fight","",-1)
	assert(fight and Game.valid(fight.state))
	assert(fight.state.combat.resident == fire.active_confrontation.witness_id)
	assert(fight.state.combat.name == Game.Residents.display_name(fire,fire.active_confrontation.witness_id))
	var duel: Dictionary = Game.Reach.Store.normalized(JSON.parse_string(JSON.stringify(fight.state)))
	assert(Game.upgrade(duel) and duel == fight.state)
	duel.combat.hp = 1
	var enemy: int = duel.combat.at
	duel.items.oil_flask = Sim.Items.create_instance("oil_flask","oil_flask")
	duel.loadouts.host.inventory.append("oil_flask")
	var attack := await offer(duel,[["pour","oil_flask",enemy],["ignite","torch",enemy]],"I pour oil under the opponent and light it.")
	var won := await accept(attack)
	assert(not won.combat and won.bodies[duel.combat.resident].hp == 1 and won.cleared == duel.cleared)
	var escaped := await game.turn(fight.state,"host","/op flee","",-1)
	assert(escaped and Game.valid(escaped.state) and not escaped.state.combat)
	var free: Dictionary = (await game.turn(fire,"host","/crime surrender","",-1)).state
	for i in 3:
		free = (await game.turn(free,"host","DM: What do I see?","",-1)).state
	assert(not free.world.places.court.surfaces.has(str(tile)))
	free.bodies[npc].hp = free.bodies[npc].max_hp - 1
	var aid := await offer(free,[["treat","host_potion_of_healing",npc]],"I give my healing potion to the wounded merchant.")
	var healed := await accept(aid)
	assert(Game.Quests._lead_status(healed.quests,"care_"+npc) == "done")
	assert(healed.bodies[npc].hp == healed.bodies[npc].max_hp)
	var exchange := await offer(s,[["give","torch",npc],["pour","oil_flask",tile]],"I give the merchant my torch and pour oil here.")
	var gifted := await accept(exchange)
	assert("torch" in gifted.loadouts[npc].inventory and "oil_flask" not in gifted.items)
	var stock := Sim.ensure_npc_stock(s,npc)
	var theft := await offer(s,[["steal",stock[0],npc]],"I pickpocket the merchant.")
	var stolen := {}
	for seed_value in 20:
		game.rng.seed = seed_value
		var attempt := await accept(theft)
		if stock[0] in attempt.loadouts.host.inventory:
			stolen = attempt
			break
	assert(stolen and stolen.active_confrontation and stock[0] not in stolen.loadouts[npc].stock)
	var unseen := theft.duplicate(true)
	unseen.party.host.conditions.append("Hidden")
	for seed_value in 20:
		game.rng.seed = seed_value
		var trial := await accept(unseen)
		if stock[0] in trial.loadouts.host.inventory:
			assert(not trial.active_confrontation and "Hidden" not in trial.party.host.conditions)
			break
		assert(seed_value < 19)
	var paid := await game.turn(stolen,"host","/crime pay","",-1)
	assert(paid and paid.state.quests.gold == stolen.quests.gold - 10 and not paid.state.active_confrontation)
	assert(Game.Quests._lead_status(paid.state.quests,"return_"+stock[0]) == "active")
	var returned: Dictionary = (await game.turn(stolen,"host","/crime surrender","",-1)).state
	assert(stock[0] in returned.loadouts[npc].stock and stock[0] not in returned.loadouts.host.inventory)
	assert(Game.Quests._lead_status(returned.quests,"return_"+stock[0]) == "done")
	var saved: Dictionary = Game.Reach.Store.normalized(JSON.parse_string(JSON.stringify(returned)))
	assert(Game.upgrade(saved) and saved == returned)
	var memory := {}
	Memory.record_fact(memory,"state","Old owner",{"subject":"shop"})
	for i in 100:
		Memory.record_fact(memory,"event","Other event")
	Memory.record_fact(memory,"state","New owner",{"subject":"shop"})
	var recall := Memory.retrieve(memory,"owner")
	assert(recall.size() == 1 and recall[0].text == "New owner" and recall[0].supersedes == 1)
	Memory.record_fact(memory,"secret","Private",{"public":false,"actors":["host"]})
	assert(not Memory.get_dossier(memory,"actors","host"))
	print("PASS live plans, witnesses, combat, recovery, provenance, quests and save/load")
	quit()
