extends SceneTree

const Campaign = preload("res://game/expedition.gd")
const Stories = preload("res://game/stories.gd")
const Director = preload("res://game/director.gd")
const Quests = preload("res://game/quests.gd")
const Store = preload("res://engine/store.gd")
const Chronicle = preload("res://game/chronicle.gd")
const Companions = preload("res://game/companions.gd")

class Model:
	var draft := "You enter the cellar. Damp stone walls close around you."
	var reviewed := []
	var malformed := false
	var approve := false
	var discovered_name := "The Unmentioned Armory"

	func structured(prompt: String):
		if prompt.begins_with("Did the Response affirm"):
			return {"found":true,"name":discovered_name,"description":"A brick vault.","npc":"Bryn","role":"merchant"}
		if prompt.begins_with("Check a draft"):
			var facts: Dictionary = JSON.parse_string(prompt.substr(prompt.find("\n") + 1))
			reviewed.append(facts)
			if malformed:
				return {"grounded":"yes"}
			return {"grounded":approve or (facts.engine.get("site","").begins_with("dyn_") and facts.draft.begins_with("You enter the cellar."))}
		if prompt.begins_with("Map the center"):
			return {"name":"Flooded Ferry Court","keeper":19,"gate":5,"relic":37,"rocks":[10,13,26,29]}
		if prompt.begins_with("Choose a single action for this companion"):
			return {"op":"follow","say":draft}
		return {"op":"ask"} if "Classify the final player's intention" in prompt else {}

	func generate(_chat, _prompt):
		return draft

	func generate_with(chat, prompt, _overrides):
		return "1" if chat else generate(chat,prompt)

class Recap:
	var context_full := false
	var receipt := ""

	func structured(prompt: String) -> Dictionary:
		if prompt.begins_with("Summarize"):
			return {"summary":receipt} if "Table: " + receipt in prompt else {}
		return {"grounded":true}

func _initialize():
	run.call_deferred()

func run():
	var game := Campaign.new(null)
	var s := await game.begin_story(Stories.TEMPLATES[0])
	assert(await game.initialize(s,false,"standard"))
	var discovery := s.duplicate(true)
	var discoverer := Model.new()
	var loom := Campaign.new(discoverer)
	discoverer.draft = "You open the gate and receive a pearl."
	var form := {"seat":"host","actor":"host","action":"What can I see?","target":"","tile":-1,"controlled":["host"]}
	var loom_state: Dictionary = (await game.run_table_turn(s,form)).state
	Campaign.Loom.record(s,loom_state,form)
	var previews := await loom.weave_loom(loom_state,2)
	assert(previews.filter(func(branch): return branch.kind == "replay").size() == 2 and not discoverer.reviewed.is_empty())
	assert(previews.all(func(branch): return discoverer.draft not in branch.prose))
	assert(not loom.apply_loom(loom_state,discoverer.draft))
	for model in [null,discoverer]:
		assert(not await Campaign.World.discover_mentioned_place(discovery,"There is no Old Apothecary nearby.","An apothecary?",model))
		assert(not await Campaign.World.discover_mentioned_place(discovery,"If there were an Old Apothecary, it would help.","An apothecary?",model))
		assert(not await Campaign.World.discover_mentioned_place(discovery,"I heard nothing.","An apothecary?",model))
	assert(not await Campaign.World.discover_mentioned_place(discovery,"Try the Old Apothecary nearby.","Any shops?",discoverer))
	discoverer.discovered_name = "Old Apothecary"
	assert(await Campaign.World.discover_mentioned_place(discovery,"Try the Old Apothecary nearby.","Any shops?",discoverer))
	var named_place := s.duplicate(true)
	discoverer.discovered_name = "Mirelle's"
	for response in ["There is no Mirelle's.", "If Mirelle's were open, we could go.", "Mirelle's?"]:
		assert(not await Campaign.World.discover_mentioned_place(named_place,response,"Any shops?",discoverer),response)
	assert(not await Campaign.World.discover_mentioned_place(named_place,"Try Evran's, two streets east.","Any shops?",discoverer))
	var found := await Campaign.World.discover_mentioned_place(named_place,"Try Mirelle’s, two streets east.","Any shops?",discoverer)
	assert(found and found.spec.name == "Mirelle's")
	var serial := s.duplicate(true)
	for i in range(Chronicle.SUCCESSORS.size() + 1):
		var id := Campaign.Residents.local_id(serial)
		assert(Chronicle.record(serial,"killed",{"target":id,"actors":["host"],"text":serial.residents[id].name + " was killed."}))
		Chronicle._succeed(serial,id)
		assert(Campaign.valid(serial))
	assert(Chronicle.present(serial).is_empty() and serial.chronicle.fates.size() == Chronicle.SUCCESSORS.size() + 1)
	assert(Campaign.add_member(s,"p2","Follower","Guardian",true))
	var shared_name := serial.duplicate(true)
	assert(Campaign.add_member(shared_name,"p2","Follower","Guardian",true))
	shared_name.party.p2.name = shared_name.party.host.name
	var grounded := Director.outcome_facts(shared_name)
	assert(grounded.resident == "" and shared_name.residents.keeper.name in grounded.dead_residents)
	assert(grounded.company.keys().size() == 2 and grounded.company.host.name == grounded.company.p2.name)
	assert(Campaign.add_member(s,"p3","Scout","Guardian",true))
	var witnesses := s.duplicate(true)
	witnesses.party.p2.hp = 0
	assert("p2" not in Companions.witnesses(witnesses,"host") and "p3" in Companions.witnesses(witnesses,"host"))
	Chronicle.record(witnesses,"discovery",{"actors":["host"],"text":"Rowan found a hidden route."})
	assert(not witnesses.companion_approval.has("p2") and witnesses.companion_approval.p3.host.memories.size() == 1)
	s.party.p3.following = ""
	var hatch: Dictionary = s.world.places.court.features.filter(func(f): return f.kind == "cellar_door")[0]
	var named := "enter %s Cellar" % s.scene.name
	var locked := Campaign.World.entry_options(s,Director.entry_query(named))
	assert(not hatch.used and locked.size() == 1 and locked[0].target == "hatch_" + str(hatch.at))
	Quests.on_site(s,"fallen",s.party.host)
	var via_name := await game.turn(s,"host",named,"",-1)
	assert(via_name and Quests.has_evidence(via_name.state) and via_name.state.world.places.court.features.any(
		func(f): return f.at == hatch.at and f.used))
	var evidence_site: Dictionary = via_name.state
	var caretaker := Campaign.Residents.local_id(evidence_site)
	var approached := await game.turn(evidence_site,"host","walk","",evidence_site.scene.keeper)
	var greeting := await game.turn(approached.state,"host","/talk " + caretaker,"",-1)
	assert(greeting and greeting.state.quests == evidence_site.quests)
	assert(not "Quest Completed" in greeting.state.journal.back())
	var upstairs_for_reward := await game.turn(evidence_site,"host","Enter the trapdoor","",-1)
	var crossroads := await game.turn(upstairs_for_reward.state,"host","Enter " + s.story.sites.quay.name,"",-1)
	var recipient := Campaign.Residents.local_id(crossroads.state)
	var at_recipient := await game.turn(crossroads.state,"host","walk","",crossroads.state.scene.keeper)
	var hello := await game.turn(at_recipient.state,"host","/talk " + recipient,"",-1)
	assert(hello.state.quests == at_recipient.state.quests)
	var reward := await game.turn(hello.state,"host","I present the evidence","",-1)
	assert(reward.state.quests.gold == at_recipient.state.quests.gold + 25)
	assert(reward.state.party.host.xp == at_recipient.state.party.host.xp + 60)
	var recap := Recap.new()
	recap.receipt = "[Quest Completed: Presented %s! Earned 25 gold crowns and 60 XP.]" % reward.state.quests.evidence_item
	assert(recap.receipt not in reward.state.journal.back().get_slice("\n",1))
	reward.state.summary_turn = reward.state.turn
	assert(await Campaign.Memory.compact(reward.state,recap,Campaign.Memory.entries(reward.state)))
	assert(reward.state.summary == recap.receipt and reward.state.summary_turn == reward.state.turn + 1)
	for provider in [null,Model.new()]:
		var tried := await Campaign.new(provider).turn(s,"host","I enter the cellar","",-1)
		assert(tried)
		var entered: Dictionary = tried.state
		var cellar: String = entered.world.id
		assert(cellar == via_name.state.world.id)
		assert(cellar.begins_with("dyn_") and entered.party.host.site == cellar and entered.scene.name.ends_with("Cellar"))
		assert(entered.party.p2.site == cellar and entered.party.p3.site == "court")
		var view := Campaign.snapshot(entered,"host")
		assert(view.world.id == cellar and view.at == entered.party.host.at)
		assert(entered.world.places[cellar].blueprint.indoors and Campaign.valid(entered))
		if provider:
			assert("DM: You enter the cellar." in entered.journal.back())
			assert(provider.reviewed[0].engine.site == cellar)
		var reloaded: Dictionary = Store.normalized(JSON.parse_string(JSON.stringify(entered)))
		assert(Campaign.valid(reloaded))
		var back := await game.turn(reloaded,"host","I head to " + s.scene.name,"",-1)
		assert(back and back.state.world.id == "court" and back.state.party.host.at == hatch.at and Campaign.valid(back.state))
		for exit_request in ["Enter the trapdoor","Leave through the hatch","Go up the stairs","Go upstairs","Go through the stairs up"]:
			var upstairs := await game.turn(reloaded,"host",exit_request,"",-1)
			assert(upstairs and upstairs.state.world.id == "court" and upstairs.state.party.host.at == hatch.at,exit_request)
			assert(upstairs.state.world.places.size() == 2 and Campaign.valid(upstairs.state),exit_request)
		var again := await game.turn(back.state,"host","I climb down into the cellar","",-1)
		assert(again and again.state.world.id == cellar and again.state.world.places.size() == 2)
		var named_again := await game.turn(back.state,"host",named,"",-1)
		assert(named_again and named_again.state.world.id == cellar and named_again.state.world.places.size() == 2)
		var trapdoor_again := await game.turn(back.state,"host","Enter the trapdoor","",-1)
		assert(trapdoor_again and trapdoor_again.state.world.id == cellar and not trapdoor_again.state.get("clarifications",{}))
	var fresh := await game.turn(s,"host","I go into the cave","",-1)
	assert(fresh and fresh.state.world.id == "dyn_cave" and Campaign.valid(fresh.state))
	var rest: Dictionary = fresh.state.duplicate(true)
	for member in rest.party.values():
		member.hp -= 2
	var rested := await game.turn(rest,"host","/op rest","",-1)
	assert(rested and rested.state.party.host.hp == rest.party.host.max_hp and rested.state.party.p3.hp == rest.party.p3.hp)
	var typed := await game.turn(rest,"host","/rest long","",-1)
	assert(typed.state.party == rested.state.party and typed.state.camp_supplies == rest.camp_supplies - 40)
	rest.camp_supplies = 30
	rest.items.remote_food = Campaign.Simulation.Items.create_instance("remote_food","camp_supplies")
	rest.loadouts.p3.inventory.append("remote_food")
	assert(Campaign.snapshot(rest,"host").simulation.camp_supplies == 30)
	assert(not await game.turn(rest,"host","/op rest","",-1))
	var rest_outcome: String = rested.state.journal.back().split("After a long rest",false)[-1]
	assert(rest.scene.name in rest_outcome and rest.party.host.name in rest_outcome and rest.party.p2.name in rest_outcome)
	assert(not rest.party.p3.name in rest_outcome)
	var alternatives := await game.turn(s,"host","Enter the cellar or the cave","",-1)
	assert(alternatives and alternatives.state.clarifications.host.options.size() == 2 and alternatives.state.world.places.size() == 1)
	var pending_entry: Dictionary = alternatives.state.clarifications.host
	var cave_pick: int = pending_entry.options.find(pending_entry.options.filter(func(option): return option.target == "new:cave")[0])
	var other_enters := await game.turn(alternatives.state,"p3","Enter the cave","",-1)
	var picked := await game.turn(other_enters.state,"host","/clarify_pick %s %d" % [pending_entry.id,cave_pick],"",-1)
	assert(picked and picked.state.world.id == "dyn_cave" and picked.state.party.host.site == "dyn_cave")
	var blocked: Dictionary = fresh.state.duplicate(true)
	blocked.clarifications = alternatives.state.clarifications.duplicate(true)
	var reasked := await game.turn(blocked,"host","/clarify_pick %s %d" % [pending_entry.id,cave_pick],"",-1)
	assert(reasked and reasked.state.turn == blocked.turn and reasked.state.clarifications.host.options.is_empty())
	assert(reasked.state.clarifications.host.id != pending_entry.id and Campaign.valid(reasked.state))
	var trapdoor := await game.turn(s,"host","Enter the trapdoor","",-1)
	assert(trapdoor and trapdoor.state.world.id == via_name.state.world.id and not trapdoor.state.get("clarifications",{}))
	var no_hatch := s.duplicate(true)
	for feature in no_hatch.world.places.court.features:
		if feature.kind == "cellar_door":
			feature.kind = "cache"
	var not_a_trapdoor := await game.turn(no_hatch,"host","Enter the trapdoor","",-1)
	assert(not not_a_trapdoor)
	var unclear := await game.turn(s,"host","Enter the entrance","",-1)
	assert(unclear and unclear.state.turn == s.turn)
	var pending: Dictionary = unclear.state.clarifications.host
	var choice: int = pending.options.find(pending.options.filter(func(option): return option.target.begins_with("hatch_"))[0])
	var selected := await game.turn(unclear.state,"host","/clarify_pick %s %d" % [pending.id,choice],"",-1)
	assert(selected and selected.state.scene.name.ends_with("Cellar"))
	var fight := await game.turn(s,"host","/op challenge","",-1)
	assert(fight and fight.state.combat)
	var before: Dictionary = fight.state.duplicate(true)
	assert(not await game.turn(fight.state,"host","Enter the cellar","",-1))
	assert(fight.state == before)
	print("PASS named cellar preserves the locked hatch, trapdoors are not ordinary exits, and blocked travel spends no turn")
	print("PASS typed cellar entry offline and stubbed, map and return link, plausible cave and door clarification")
	var liar := Model.new()
	var director := Director.new(liar)
	var opening := await director.begin()
	assert(opening and opening.journal[0] == Campaign.Reach.OPENING and liar.reviewed.size() == 1)
	var ai := s.duplicate(true)
	assert(await Campaign.new(liar).ai_turn(ai,"p2"))
	assert(liar.draft not in ai.journal.back())
	for claim in [
		"You enter the cellar. Damp stone walls close around you.",
		"You pocket a silver key and tuck away a healing potion.",
		"The living keeper falls dead onto the stone floor.",
		"The heavy gate swings open and its lock falls away.",
		"Your detached companion steps into the cellar ahead of you.",
		"An hour passes and everyone recovers after a long rest.",
		"The fight leaves you badly wounded and limping.",
		"You complete the survey quest and claim your reward."
	]:
		liar.draft = claim
		liar.reviewed.clear()
		assert(await director.narrate(s,"look around","No mechanical change.") == "",claim)
		assert(liar.reviewed.size() == 2,claim)
		assert(liar.reviewed[0].engine.site == "court" and liar.reviewed[0].table == "No mechanical change.",claim)
	var fallback := await Campaign.new(liar).turn(s,"host","DM: show me around","",-1)
	assert(fallback and "Narration unavailable." in fallback.state.journal.back() and liar.draft not in fallback.state.journal.back())
	liar.malformed = true
	assert(await director.narrate(s,"look around","No mechanical change.") == "")
	liar.malformed = false
	liar.reviewed.clear()
	assert(await director.narrate(s,"look around","Critical Failure!") == "" and liar.reviewed.size() == 3)
	liar.approve = true
	liar.draft = "A soft draft stirs dust around the lintel."
	assert(await director.narrate(s,"look around","No mechanical change.") == liar.draft)
	print("PASS ungrounded movement, items, deaths, locks, companions, time/rest, injury and quest narration withheld")
	quit()
