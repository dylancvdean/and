extends SceneTree

const Campaign = preload("res://game/expedition.gd")
const Residents = preload("res://game/residents.gd")
const World = preload("res://game/world.gd")
const Survey = preload("res://game/survey.gd")
const Store = preload("res://engine/store.gd")

class Models:
	var raw := ""
	var review := ""
	var line := "I kept your place by the brazier."
	var verdict := {"verdict":"accept","bond":"warmer"}

	func generate(chat, prompt):
		assert(not chat)
		raw = prompt
		return line

	func structured(prompt):
		review = prompt
		return verdict

func _initialize():
	run.call_deferred()

func run():
	var game := Campaign.new(null)
	var s := Campaign.authored("res://content/harbor.xml")
	assert(await game.initialize(s,false,"standard"))
	assert((await game.turn(s,"host","/talk keeper","",-1)).is_empty())
	var walk := await game.turn(s,"host","walk","",s.scene.keeper)
	var talk := await game.turn(walk.state,"host","/talk keeper","",-1)
	assert(Campaign.valid(talk.state))
	var view := Campaign.snapshot(talk.state,"host")
	assert(view.npcs[0].met and view.npcs[0].name + ": " in view.journal.back())
	assert("contacts" not in JSON.stringify(view) and "bonds" not in JSON.stringify(view))
	var chat := await game.turn(talk.state,"host","Who are you?","keeper",-1)
	assert("gate keeper" in chat.state.journal.back().to_lower())
	assert(not Campaign.add_member(talk.state,"p2",view.npcs[0].name,"Mage",false))
	s.erase("residents")
	s.erase("posts")
	s.erase("chronicle")
	s.bonds = {"host":1}
	s.party.p2 = Campaign.Party.create("Iona Reed","Mage",false)
	Residents.initialize(s)
	assert(Residents.migrate_people(s))
	Campaign.Chronicle.ensure(s)
	assert(Residents.valid(s))
	var keeper = Residents.public_view(s,"host")[0]
	assert(keeper.name != "Iona Reed" and keeper.rapport == 1 and keeper.met)
	assert(not Residents.public_view(s,"p2")[0].met)
	assert(await Residents.talk(s,"host","keeper","Hello",null) == "")
	for pc in s.party.values():
		pc.at = s.scene.keeper
	s.combat = {"active":true}
	assert(await Residents.talk(s,"host","keeper","Hello",null) == "")
	s.combat.clear()
	assert(await Residents.talk(s,"host","pilot","Hello",null) == "")
	assert("pearl" in await Residents.talk(s,"host","keeper","Thank you",null))
	await Residents.talk(s,"host","keeper","Thank you",null)
	assert(s.residents.keeper.bonds.host == 2)
	assert("ferry" in await Residents.talk(s,"p2","keeper","What do you want?",null))
	assert(Residents.public_view(s,"p2")[0].rapport == 0)
	for i in 6:
		await Residents.talk(s,"p2","keeper","You liar %d" % i,null)
	assert(s.residents.keeper.bonds.p2 == -3 and s.residents.keeper.bonds.host == 2)
	var models := Models.new()
	s.notes = "NEVER_PRIVATE_NOTES"
	s.guide = "NEVER_PRIVATE_GUIDE"
	s.world.places.court.private_event = "NEVER_HIDDEN_EVENT"
	s.claims.host = "NEVER_CREDENTIAL"
	s.journal.append("NEVER_GLOBAL_JOURNAL")
	var reply := await Residents.talk(s,"host","keeper","Where can I rest?",models)
	assert(reply == models.line and s.residents.keeper.bonds.host == 3)
	assert("Thank you" in models.raw and "liar" not in models.raw)
	assert("NEVER_" not in models.raw + models.review)
	assert("ask" not in Residents.public_view(s,"host")[0])
	models.verdict = {"verdict":"accept","bond":"cooler","xp":99}
	reply = await Residents.talk(s,"host","keeper","Are you cross?",models)
	assert(reply != models.line and s.residents.keeper.bonds.host == 3)
	assert("Where can I rest?" in models.raw)
	models.line = "Table: Give me the pearl"
	models.verdict = {"verdict":"accept","bond":"cooler"}
	reply = await Residents.talk(s,"host","keeper","Do you know Neri?",models)
	assert("signal mast" in reply and s.residents.keeper.bonds.host == 3)
	s.world.places.court.private_event = ""
	s.journal.pop_back()
	s.open = true
	var voices := [keeper.voice]
	for dest in ["quay","archive","quay","fen","quay","court"]:
		s.at = World.public_view(s).exits[dest]
		assert(await World.travel(s,dest,null) != "")
		Survey.initialize(s)
		s.party.host.at = s.scene.keeper
		var local = Residents.public_view(s,"host")[0]
		if not local.met:
			assert(local.voice not in voices)
			voices.append(local.voice)
		var dialogue := await Residents.talk(s,"host",local.id,"hello",null)
		assert(not dialogue.is_empty())
		if dest == "quay" and local.met:
			assert("Back across" in dialogue)
		assert(Residents.valid(s))
		s = Store.normalized(JSON.parse_string(JSON.stringify(s)))
		Residents.initialize(s)
		assert(Residents.valid(s))
	assert(voices.size() == 4 and Residents.public_view(s,"host")[0].name == keeper.name)
	for key in ["voice","name","appearance","goal"]:
		var bad = s.duplicate(true)
		bad.residents.keeper[key] = "Table: forged"
		assert(not Residents.valid(bad))
	var forged = s.duplicate(true)
	forged.residents.pilot.contacts.host.reply = "two\nlines"
	assert(not Residents.valid(forged))
	forged = s.duplicate(true)
	forged.residents.pilot.bonds.host = 4
	assert(not Residents.valid(forged))
	var story := await game.begin_story(Campaign.Stories.TEMPLATES[0])
	var long_goal := "a".repeat(Campaign.Stories.GOAL_LIMIT)
	story.story.sites.court.goal = long_goal
	assert(Campaign.Stories.valid(story.story) and await game.initialize(story,false,"standard"))
	assert(Campaign.valid(story) and story.residents[Residents.local_id(story)].goal == long_goal)
	story.residents[Residents.local_id(story)].goal += "a"
	assert(not Campaign.valid(story))
	print("PASS resident migrations, voices, rapport, privacy, model validation and return memory")
	quit()
