extends SceneTree
const Game = preload("res://game/expedition.gd")
const LongMemory = preload("res://engine/long_memory.gd")

class Model:
	var plan := {}
	var prompt := ""
	func structured(p: String):
		if p.begins_with("Classify"):
			return {"op":"attempt"}
		if p.begins_with("Propose one supported"):
			return plan
		if p.begins_with("Check a draft"):
			return {"grounded":true}
		if p.begins_with("Did the Response affirm"):
			return {"found":true,"name":"Old Apothecary","description":"A brick vault.","npc":"Bryn","role":"merchant"}
		return {}
	func generate(_chat,p):
		prompt = p
		return "Rain falls near the Old Apothecary."

func _initialize():
	run.call_deferred()

func run():
	var game := Game.new(null)
	var s := await game.begin_story({"title":"The Sea","premise":"Find the dolphins' lost songs.","biome":"grove"})
	assert(await game.initialize(s,false,"standard"))
	assert(Game.add_member(s,"p2","Juno","Mage",true))
	Game.Quests.ensure(s)
	var model := Model.new()
	game = Game.new(model)
	s.secrets = {"notes":"unrevealed motive","clues":["buried diamond"]}
	var ask := await game.turn(s,"host","DM: Any shops?","",-1)
	assert(ask and ask.state.story.sites == s.story.sites and "unrevealed motive" not in model.prompt)
	var unsupported := await game.turn(s,"host","I weave a rope bridge.","",-1)
	assert(unsupported and "No mechanical change" in unsupported.state.journal.back() and "Success" not in unsupported.state.journal.back())
	assert(not await game.turn(s,"host","/effect {}","",-1))
	model.plan = {"op":"scout"}
	var trial := s.duplicate(true)
	trial.world.places.court.seen = [trial.at]
	var outcomes := []
	for seed in 40:
		game.rng.seed = seed
		var scouted := await game.turn(trial,"host","I scout the surrounding terrain. " + "I look toward the hills. ".repeat(10),"",-1)
		assert(scouted and Game.valid(scouted.state))
		var revealed: bool = scouted.state.world.places.court.seen.size() > 1
		var report: String = scouted.state.memory.chronicle.facts.back().text
		assert(("Success" in report) == revealed and ("Failure" in report) != revealed)
		assert("I look toward" not in report)
		if revealed not in outcomes:
			outcomes.append(revealed)
		if outcomes.size() == 2:
			break
	assert(outcomes.size() == 2)
	model.plan = {"op":"gift","to":"p2","amount":3}
	var pending := await game.turn(s,"host","I give Juno three coins.","",-1)
	assert(pending and pending.state.turn == s.turn and Game.valid(pending.state))
	var pick := "/clarify_pick %s 0" % pending.state.clarifications.host.id
	var paid := await game.turn(pending.state,"host",pick,"",-1)
	assert(paid and Game.valid(paid.state))
	assert(paid.state.quests.gold == s.quests.gold - 3 and paid.state.loadouts.p2.gold_gp == 13)
	assert(not await game.turn(paid.state,"host",pick,"",-1))
	pending.state.party.p2.at = s.scene.keeper
	var stale := await game.turn(pending.state,"host",pick,"",-1)
	assert(stale and stale.state.turn == s.turn and stale.state.quests.gold == s.quests.gold)
	model.plan = {"op":"gift","to":"p2","item_id":"host_potion_of_healing"}
	var offered := await game.turn(s,"host","I hand Juno my healing potion.","",-1)
	var accepted := await game.turn(offered.state,"host","/clarify_pick %s 0" % offered.state.clarifications.host.id,"",-1)
	assert(accepted and Game.valid(accepted.state))
	var actors: Dictionary = accepted.state.loadouts
	assert(model.plan.item_id in actors.p2.inventory and model.plan.item_id not in actors.host.inventory)
	accepted.state.party.host.hp -= 1
	accepted.state.party.p2.hp -= 1
	assert(not await game.turn(accepted.state,"host","/consume host_potion_of_healing","",-1))
	var used := await game.turn(accepted.state,"p2","/consume host_potion_of_healing","",-1)
	assert(used and Game.valid(used.state) and "host_potion_of_healing" not in used.state.items)
	model.plan = {"op":"mark","label":"sun"}
	var marked := await game.turn(s,"host","Juno, draw a sun.","",-1)
	assert(marked and marked.actor == "p2" and marked.state.marks.court[0].label == "sun")
	var fact: Dictionary = marked.state.memory.chronicle.facts.back()
	assert(fact.actors == ["p2"] and fact.turn == marked.state.turn and "Old Apothecary" not in fact.text)
	assert(marked.state.chronicle.facts.any(func(f): return f.kind == "mark" and f.actors == ["p2"]))
	var edited := await game.revise(marked.state,"/edit The sky clears.")
	assert(edited and "Old Apothecary" not in Game.Simulation.recalled_memory_block(edited.state,"sun"))
	LongMemory.record_fact(edited.state.memory,"secret","hidden diamond",{"public":false})
	assert("diamond" not in Game.Simulation.recalled_memory_block(edited.state,"diamond"))
	print("PASS authoritative intent, confirmed transfers, delegated attribution and public memory")
	quit()
