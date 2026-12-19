extends SceneTree

const Campaign = preload("res://game/expedition.gd")
const Chronicle = preload("res://game/chronicle.gd")
const Factions = preload("res://game/factions.gd")
const Stories = preload("res://game/stories.gd")
const World = preload("res://game/world.gd")
const Residents = preload("res://game/residents.gd")
const Director = preload("res://game/director.gd")
const Quests = preload("res://game/quests.gd")
const Store = preload("res://engine/store.gd")
const Party = Campaign.Party
const Grid = Campaign.Grid

class Liar:
	var target := ""
	var kind := "killed"
	func structured(_prompt):
		return {"kind":kind,"target":target}

class Clarifier:
	var proposal: Dictionary
	var prompt := ""
	func structured(text: String):
		prompt = text
		return proposal

func _initialize():
	run.call_deferred()

func _check_action(s: Dictionary, row: Array):
	assert(Chronicle.read_action(s,row[0]).get("kind","") == row[1], "Wrong intent: " + row[0])
	assert(Chronicle._guess(s,row[0]) == row[2], "Wrong target: " + row[0])

func travel(game, s: Dictionary, dest: String) -> Dictionary:
	var walked = await game.turn(s, "host", "walk", "", int(World.public_view(s).exits[dest]))
	assert(walked)
	var moved = await game.turn(walked.state, "host", "/travel " + dest, "", -1)
	assert(moved and Campaign.valid(moved.state) and moved.state.world.id == dest)
	return moved.state

func clarifications(game: Campaign, start: Dictionary):
	var cases := [
		["I kill Iona Reed unless I get a signal",["kill","wait"]],
		["I kill Iona Reed and flee, but only if she attacks first",["kill","wait"]],
		["I kill the Iona Reed look-alike",["kill","wait"]],
		["I kill the gate keeper impersonator",["kill","wait"]],
		["I kill Iona Reed or knock her out, whichever is easier",["kill","knock_out"]],
		["I kill Iona Reed or do nothing",["kill","wait"]],
		["I attack",["harm","wait"]],
	]
	for row in cases:
		var result := await game.turn(start,"host",row[0],"",-1)
		assert(result and result.state.turn == start.turn and result.state.journal == start.journal, row[0])
		var pending: Dictionary = result.state.clarifications.host
		assert(pending.options.map(func(option): return option.op) == row[1] and Campaign.valid(result.state), row[0])
		assert(Chronicle.alive(result.state,"keeper"))
	var asked := await game.turn(start,"host",cases[4][0],"",-1)
	var store := Store.new("clarification_test")
	assert(store.write(asked.state))
	var loaded: Dictionary = store.read()
	assert(Campaign.upgrade(loaded) and loaded.clarifications == asked.state.clarifications)
	var token: String = loaded.clarifications.host.id
	var pick := "/clarify_pick %s 1" % token
	var answered := {}
	for seed in 40:
		game.rng.seed = seed
		var selected := await game.turn(loaded,"host",pick,"",-1)
		assert(selected and selected.state.turn == start.turn + 1 and not selected.state.has("clarifications"))
		if selected.state.chronicle.facts.any(func(f): return f.kind == "harmed" and f.target == "keeper"):
			answered = selected.state
			break
	assert(answered and Chronicle.alive(answered,"keeper") and "Knock out Iona Reed" in answered.journal.back())
	var replied := await game.turn(loaded,"host","/clarify_reply %s I bandage Iona Reed" % token,"",-1)
	assert(replied and "DC " in replied.state.journal.back() and replied.state.turn == start.turn + 1 and not replied.state.has("clarifications"))
	for answer in ["second","option 2","The second one?","Can I go with option 2?"]:
		var selected := await game.turn(loaded,"host","/clarify_reply %s %s" % [token,answer],"",-1)
		assert(selected and "Knock out Iona Reed" in selected.state.journal.back() and not selected.state.has("clarifications"),answer)
	var knockout := await game.turn(loaded,"host","/clarify_reply %s knock her out" % token,"",-1)
	assert(knockout and "knock her out" in knockout.state.journal.back() and "DC " in knockout.state.journal.back())
	var missing := await game.turn(start,"host","I attack","",-1)
	var reply_prefix: String = "/clarify_reply %s " % missing.state.clarifications.host.id
	var question := "What does the pearl do?"
	var ordinary := await game.turn(start,"host",question,"",-1)
	var side_question := await game.turn(missing.state,"host",reply_prefix + question,"",-1)
	assert(side_question and side_question.state.turn == start.turn + 1 and side_question.state.journal == ordinary.state.journal)
	assert(side_question.state.residents.keeper.contacts.host.ask == question)
	assert(side_question.state.clarifications == missing.state.clarifications)
	assert(await game.turn(side_question.state,"host",reply_prefix + "The second one?","",-1))
	var named := await game.turn(missing.state,"host",reply_prefix + "Iona Reed","",-1)
	assert(named and "Attack Iona Reed" in named.state.journal.back() and "DC " in named.state.journal.back())
	var specified := await game.turn(missing.state,"host",reply_prefix + "I mean the keeper","",-1)
	assert(specified and "Attack Iona Reed" in specified.state.journal.back())
	var unresolved := await game.turn(missing.state,"host",reply_prefix + "I'm not sure?","",-1)
	assert(unresolved.state == missing.state and unresolved.state.turn == start.turn)
	var not_iona := await game.turn(missing.state,"host",reply_prefix + "Not Iona Reed","",-1)
	assert(not_iona and "You wait" in not_iona.state.journal.back() and not not_iona.state.has("clarifications"))
	assert(not_iona.state.chronicle.facts == start.chronicle.facts)
	var neither := await game.turn(loaded,"host","/clarify_reply %s Not Iona Reed" % token,"",-1)
	assert(neither and neither.state.turn == start.turn and neither.state.clarifications.host.options.is_empty())
	assert(Campaign.valid(neither.state))
	var replacement_prefix: String = "/clarify_reply %s " % neither.state.clarifications.host.id
	for action in ["Wait","Ready","Cancel"]:
		var replacement := await game.turn(neither.state,"host",replacement_prefix + action,"",-1)
		assert(replacement and not replacement.state.has("clarifications"),action)
		assert(replacement.state.turn == start.turn + (0 if action == "Cancel" else 1),action)
	var risk_preserved := false
	for seed in 40:
		game.rng.seed = seed
		var kicked := await game.turn(missing.state,"host",reply_prefix + "I kick Iona Reed","",-1)
		assert(kicked and "I kick Iona Reed" in kicked.state.journal.back() and not kicked.state.has("clarifications"))
		if "mishap damage" in kicked.state.journal.back() and not "Natural 1" in kicked.state.journal.back():
			risk_preserved = true
			break
	assert(risk_preserved,"A kick must retain its injury risk on a noncritical failure")
	var cancelled := await game.turn(loaded,"host","/clarify_cancel " + token,"",-1)
	assert(cancelled.state.turn == start.turn and not cancelled.state.has("clarifications"))
	var replaced := await game.turn(loaded,"host",cases[0][0],"",-1)
	assert(replaced.state.clarifications.size() == 1 and replaced.state.clarifications.host.id != token)
	assert(not await game.turn(replaced.state,"host",pick,"",-1))
	var dead := loaded.duplicate(true)
	assert(Chronicle.commit(dead,"host",{"kind":"killed","target":"keeper"},"engine"))
	var reasked := await game.turn(dead,"host",pick,"",-1)
	assert(reasked and reasked.state.turn == dead.turn and reasked.state.clarifications.host.id != token)
	assert(not reasked.state.clarifications.host.options.any(func(option): return option.target == "keeper"))
	var model := Clarifier.new()
	model.proposal = {"question":"What is your approach?","options":[
		{"op":"kill","target":"keeper"},{"op":"aid","target":"pilot"},{"op":"wait","target":""},
		{"op":"open","target":"invented"},{"op":"kill","target":"keeper"}]}
	var live := Campaign.new(model)
	var proposed := await live.turn(start,"host","I have a plan","",-1)
	assert(proposed and proposed.state.turn == start.turn)
	assert(proposed.state.clarifications.host.options.map(func(option): return option.op) == ["kill","wait"])
	var live_token: String = proposed.state.clarifications.host.id
	model.proposal.options = [{"op":"wait","target":""},{"op":"kill","target":"invented"}]
	var fallback = await live.director.interpret(start,"I'll explain","",[],{},Campaign.Rulings.clarification_actions(start,"host"))
	assert(fallback == "talk")
	model.proposal.options.append({"op":"aid","target":"keeper"})
	var followup := await live.turn(proposed.state,"host","/clarify_reply %s I want to help" % live_token,"",-1)
	assert(followup and followup.state.turn == start.turn and "What is your approach?" in model.prompt and "I want to help" in model.prompt and "I have a plan" in model.prompt)
	model.proposal = {"choice":"Wait — do not act now"}
	var interpreted := await live.turn(proposed.state,"host","/clarify_reply %s Not yet" % live_token,"",-1)
	assert(interpreted and interpreted.state == proposed.state)
	var accepted := await live.turn(proposed.state,"host","/clarify_reply %s I'll hold back" % live_token,"",-1)
	assert(accepted and accepted.state.turn == start.turn + 1 and "You wait" in accepted.state.journal.back())
	model.proposal = {"question":"What will you do?","options":[
		{"op":"kill","target":"keeper"},{"op":"aid","target":"keeper"},{"op":"wait","target":""}]}
	var three := await live.turn(start,"host","I'm deciding what to do","",-1)
	var three_token: String = three.state.clarifications.host.id
	for rejection in ["Not the second one","Not option 2","Not 2","Not Aid Iona Reed"]:
		var narrowed := await live.turn(three.state,"host","/clarify_reply %s %s" % [three_token,rejection],"",-1)
		assert(narrowed and narrowed.state.turn == start.turn and narrowed.state.clarifications.host.id != three_token,rejection)
		assert(narrowed.state.clarifications.host.options.map(func(option): return option.op) == ["kill","wait"],rejection)
		assert(narrowed.state.clarifications.host.request == three.state.clarifications.host.request,rejection)
	var company := start.duplicate(true)
	assert(Campaign.add_member(company,"p2","Cora","Guardian",true))
	var companion := await game.turn(company,"p2",cases[0][0],"",-1,"host")
	assert(companion and store.write(companion.state))
	var resumed: Dictionary = store.read()
	assert(Campaign.upgrade(resumed) and resumed.clarifications.host.actor == "p2")
	var answer: String = "/clarify_pick %s 1" % resumed.clarifications.host.id
	assert(not await game.turn(resumed,"p2",answer,"",-1,"p2"))
	var from_hero := await game.turn(resumed,"host",answer,"",-1,"host")
	assert(from_hero and from_hero.actor == "p2" and from_hero.state.journal.back().begins_with("Cora: Wait"))
	company.party.p2.at = 56
	Party._begin(company,game.rng,PackedStringArray())
	company.combat.initiative.host = 20
	company.combat.initiative.p2 = 19
	for foe in Party.foes(company):
		company.combat.initiative[foe.id] = 5
	company.combat.order = Party._order(company.combat.initiative)
	company.combat.index = 0
	assert(Campaign.valid(company) and Party.current(company) == "host")
	var focus := Party.focus(company)
	model.proposal = {"question":"What will you do?","options":[{"op":"guard","target":focus},{"op":"flee","target":focus}]}
	var combat_question := await live.turn(company,"host","I need a moment","",-1)
	var combat_token: String = combat_question.state.clarifications.host.id
	var guarded := await live.turn(combat_question.state,"host","/clarify_pick %s 0" % combat_token,"",-1)
	assert("host" in guarded.state.combat.guards and Party.current(guarded.state) == "p2")
	for response in ["Do nothing","nothing","pass","wait","hold"]:
		var passed := await live.turn(combat_question.state,"host","/clarify_reply %s %s" % [combat_token,response],"",-1)
		assert(passed and passed.state.turn == company.turn + 1 and not passed.state.has("clarifications"),response)
		assert(Party.current(passed.state) == "p2" and passed.state.combat.guards.is_empty() and Campaign.valid(passed.state),response)
	var bystander := "I stab the bandit beside Iona Reed"
	var tried := await game.turn(start,"host",bystander,"",-1)
	assert(tried and tried.state.turn == start.turn + 1 and bystander in tried.state.journal.back())
	assert("No mechanical change" in tried.state.journal.back() and not tried.state.has("clarifications"))
	assert(tried.state.chronicle.facts == start.chronicle.facts)
	var choices := Chronicle.clarification(start,bystander)
	assert(choices.unmatched and choices.options == [{"op":"wait","target":""}])
	var liar := Liar.new()
	liar.target = "Iona Reed"
	liar.kind = "harmed"
	assert(await Chronicle.propose(start,"host",bystander,"Iona Reed falls.",liar) == "")
	var coordinated := "attack the keeper but tell Iona Reed to surrender"
	assert(Chronicle.excluded_residents(start,coordinated).is_empty())
	var proof := start.duplicate(true)
	assert(await Chronicle.propose(proof,"host",coordinated,"",null))
	assert(proof.chronicle.facts.any(func(fact): return fact.kind == "harmed" and fact.target == "keeper"))
	for request in ["I kill or knock out anyone but Iona Reed","I kill or knock out everyone but Iona Reed"]:
		assert(Chronicle.excluded_residents(start,request) == ["keeper"],request)
		assert(Chronicle.clarification(start,request).options == [{"op":"wait","target":""}],request)
		var preserved := await game.turn(start,"host",request,"",-1)
		assert(preserved and not preserved.state.has("clarifications") and Chronicle.alive(preserved.state,"keeper"),request)
	print("PASS validated offline and model clarification, option execution, freeform reply, cancel and reload")

func run():
	var game := Campaign.new(null)
	# Lantern Reach campaigns get a ledger and their two guilds as factions.
	var reach := Campaign.authored("res://content/harbor.xml")
	assert(await game.initialize(reach, false, "standard"))
	assert(Chronicle.valid(reach) and reach.factions.guild.name == reach.world.region.guild)
	var padded := reach.duplicate(true)
	padded.erase("chronicle")
	padded.erase("factions")
	padded.world.region.guild = "  " + reach.world.region.guild + "  "
	padded.world.region.rival = "\t" + reach.world.region.rival + "\n"
	assert(World.valid(padded) and Campaign.upgrade(padded) and Campaign.valid(padded))
	assert(padded.factions.guild.name == reach.world.region.guild and padded.factions.rival.name == reach.world.region.rival)
	assert(padded.world.region.guild.begins_with("  "))
	# Killing the Lantern Reach keeper cannot leave the court without a keeper.
	var iona: String = reach.residents.keeper.name
	var actions := [
		["I stab the keeper","harmed","keeper"],
		["I stab Iona Reed twice","harmed","keeper"],
		["I quickly stab Iona Reed","harmed","keeper"],
		["I kill the gate keeper impersonator","",""],
		["I kill Iona Reed impersonator","",""],
		["I kill Iona impersonator","",""],
		["I kill the keeper family","",""],
		["I kill Iona Reed imitator","",""],
		["I kill the keeper body double","",""],
		["I kill Iona Reed right now","killed","keeper"],
		["I stab the keeper straight away","harmed","keeper"],
		["I bandage Iona Reed very carefully","aided","keeper"],
		["I stab the keeper again","harmed","keeper"],
		["I stab Iona Reed, with my sword!","harmed","keeper"],
		["I stab Iona Reed quickly.","harmed","keeper"],
		["Please, I very suddenly try to quietly stab Reed twice","harmed","keeper"],
		["I helpfully bandage Iona twice","aided","keeper"],
		["I bandage my friend Iona Reed","aided","keeper"],
		["I bandage poor old Iona Reed","aided","keeper"],
		["I bandage my friend Iona Reed look-alike","",""],
		["I kill anyone except Iona Reed","killed",""],
		["I kill anyone other than Iona Reed","killed",""],
		["I kill anyone but Iona Reed","",""],
		["I kill not Iona Reed","killed",""],
		["attack the keeper but tell Iona Reed to surrender","harmed","keeper"],
		["I stab the bandit beside Iona Reed","harmed",""],
		["I kill the bandit beside Iona Reed","killed",""],
		["I stab the bandit guarding Iona Reed","harmed",""],
		["I stab Iona Reed beside the bandit","harmed","keeper"],
		["I stab Iona Reed without killing them","harmed","keeper"],
		["I disarm Iona Reed without killing them","",""],
		["I stab the bandit and help Iona Reed","",""],
		["I deliberately do not kill Iona Reed","",""],
		["I never stab Iona Reed","",""],
		["I carefully avoid killing Iona Reed","",""],
		["I bandage Iona Reed without hurting them","aided","keeper"],
		["Can I help you?","",""],
	]
	var at_iona := reach.duplicate(true)
	at_iona.at = at_iona.scene.keeper
	at_iona.party.host.at = at_iona.at
	var away := reach.duplicate(true)
	away.at = 56
	away.party.host.at = away.at
	await clarifications(game,at_iona)
	var rejected := PackedStringArray()
	for row in actions.slice(0,3):
		var harmed := {}
		for seed in 40:
			game.rng.seed = seed
			var tried := await game.turn(at_iona,"host",row[0],"",-1)
			if tried and tried.state.chronicle.facts.any(func(f): return f.kind == "harmed" and f.target == "keeper"):
				harmed = tried.state
				break
		if not harmed or harmed.factions.folk.standing >= 0 or "Success" not in harmed.journal.back():
			rejected.append(row[0])
	assert(rejected.is_empty(), "Attacks did not roll and record harm: " + ", ".join(rejected))
	for row in actions:
		_check_action(reach,row)
	for row in [
		["I kill Iona Reed unless I get a signal","",""],
		["I kill Iona Reed and flee, but only if she attacks first","",""],
		["I kill the Iona Reed look-alike","",""],
		["I kill the Iona Reed look‑alike","",""],
		["I kill Iona Reed or knock her out, whichever is easier","",""],
		["I kill Iona Reed or do nothing","",""],
		["I kill Iona Reed, flee to the gate","",""],
		["I only kill Iona Reed if she attacks me first","",""],
		["I stab Iona Reed unless she surrenders","",""],
		["I stab Iona Reed once she draws her sword","",""],
		["When Iona Reed draws her sword, then I stab her","",""],
		["I stab Iona Reed when she attacks","",""],
		["I only stab Iona Reed once.","harmed","keeper"],
		["I stab Iona Reed once with my sword","harmed","keeper"],
		["I stab Iona Reed once beside the gate","harmed","keeper"],
		["I stab Iona Reed once the guards return","",""],
		["I stab Iona Reed if she can attack","",""],
		["I stab Iona Reed if necessary","",""],
		["I stab Iona Reed until the bell","",""],
		["I stab Iona Reed and ask if she can stand, but only if I get a signal","",""],
		["I bandage Iona Reed and ask if she can stand","aided","keeper"],
		["I bandage Iona Reed and quietly wonder if she can stand","aided","keeper"],
		["I bandage Iona Reed, then I ask if she can stand","aided","keeper"],
		["I help Iona Reed by asking if she can stand","aided","keeper"],
		["I bandage Iona Reed and Wren Ashby if they agree","",""],
		["I bandage Iona Reed if she agrees and ask how she feels","",""],
		["I quickly stab Iona Reed with my sword.","harmed","keeper"],
	]:
		_check_action(reach,row)
		var immediate: bool = not row[1].is_empty()
		assert(await game.director.interpret(at_iona,row[0],"") == ("attempt" if immediate else "talk"), row[0])
		if not immediate:
			var discussed := await game.turn(at_iona,"host",row[0],"",-1)
			assert(discussed and discussed.state.turn == at_iona.turn and discussed.state.has("clarifications") and Chronicle.alive(discussed.state,"keeper"), row[0])
			assert(await game.director.interpret(away,row[0],"") == "ask", row[0])
	assert(Chronicle.record(reach, "killed", {"site":"court", "target":"keeper", "actors":["host"], "faction":"folk", "text":"%s was killed." % iona}))
	Chronicle.take_notes(reach)
	assert(Residents.public_view(reach, "host").is_empty())
	Chronicle._simulate(reach, "court")
	Chronicle.take_notes(reach)
	var next_keeper := Residents.local_id(reach)
	assert(Chronicle.alive(reach,next_keeper) and reach.residents[next_keeper].name != iona and Residents.public_view(reach, "host").size() == 1)
	for row in [
		["I stab Iona Reed twice","harmed",""],
		["I quickly stab Iona the gate keeper","harmed",""],
		["I quickly stab the keeper twice","harmed",next_keeper],
	]:
		_check_action(reach,row)
	assert(Campaign.valid(reach))

	var s: Dictionary = await game.begin_story(Stories.TEMPLATES[0])
	assert(await game.initialize(s, false, "standard"))
	assert(Campaign.valid(s) and s.chronicle.version == Chronicle.VERSION and Factions.valid(s))
	var keeper: String = s.residents.keeper.name
	var pilot: String = s.residents.pilot.name
	var bystander := s.duplicate(true)
	assert(await Chronicle.propose(bystander,"host","I stab the bandit beside " + keeper,"",null) == "",
		"A resident named only in a location phrase must not be harmed")
	assert(Chronicle.alive(bystander,"keeper") and bystander.factions.folk.standing == 0 and Quests.blood_owed(bystander,"court").is_empty())
	assert(Chronicle._guess(s,"I stab " + keeper + " beside the bandit") == "keeper")
	assert(Chronicle._guess(s,"I stab the bandit and help " + keeper) == "")
	var nonlethal := s.duplicate(true)
	var false_kill := Liar.new()
	false_kill.target = keeper
	assert(await Chronicle.propose(nonlethal,"host","I disarm %s without killing them" % keeper,
		"The weapon falls to the floor.",false_kill) == "", "A negated lethal clause must not authorize a death")
	assert(Chronicle.alive(nonlethal,"keeper") and nonlethal.factions.folk.standing == 0)
	assert(Chronicle.intent("I stab %s without killing them" % keeper) == "harmed")
	assert(Chronicle.intent("I do not kill %s" % keeper) == "")
	var at_keeper := s.duplicate(true)
	at_keeper.at = s.scene.keeper
	at_keeper.party.host.at = s.scene.keeper
	var aided := {}
	for seed in 40:
		game.rng.seed = seed
		var tried := await game.turn(at_keeper,"host","I bandage %s without hurting them" % keeper,"",-1)
		if tried and tried.state.chronicle.facts.any(func(f): return f.kind == "aided" and f.target == "keeper"):
			aided = tried.state
			break
	assert(aided and aided.factions.folk.standing == 1 and "Success" in aided.journal.back(),
		"Direct physical aid on the resident tile must roll and record aid")
	var conversation := await game.turn(at_keeper,"host","Can I help you?","",-1)
	assert(conversation and not "DC " in conversation.state.journal.back() and conversation.state.factions.folk.standing == 0)

	# Save migration: a pre-ledger save gains seeded facts, factions and agenda.
	var old := s.duplicate(true)
	old.world.places.court.explored = true
	old.erase("chronicle")
	old.erase("factions")
	assert(not Campaign.valid(old))
	assert(Campaign.upgrade(old) and Campaign.valid(old))
	assert(old.chronicle.facts.any(func(f): return f.kind == "explore" and f.source == "migration"))
	assert(old.chronicle.agenda.size() == 4)
	var loaded = Store.normalized(JSON.parse_string(JSON.stringify(old)))
	assert(Campaign.upgrade(loaded) and Campaign.valid(loaded))

	# Model proposals are checked against the ledger before they become facts.
	assert(Chronicle.check(s, "host", "I hug " + keeper, {"kind":"killed","target":keeper}).error == "intent")
	assert(Chronicle.check(s, "host", "I kill the stranger", {"kind":"killed","target":"Nobody"}).error == "unknown")
	assert(Chronicle.check(s, "host", "I kill " + s.residents.tender.name, {"kind":"killed","target":s.residents.tender.name}).error == "absent")
	assert(Chronicle.check(s, "host", "I kill", ["killed"]).error == "invalid")
	var bad := s.duplicate(true)
	bad.chronicle.facts.append({"id":999})
	assert(not Campaign.valid(bad))

	# Turn flow: a successful hostile attempt becomes a ledger fact.
	var hit := {}
	for seed in 40:
		game.rng.seed = seed
		var tried = await game.turn(s, "host", "I attack %s with my fists" % keeper, "", -1)
		if tried and "attacked" in tried.state.journal.back():
			hit = tried.state
			break
	assert(hit and Campaign.valid(hit) and hit.factions.folk.standing == -1)
	assert(hit.chronicle.facts.any(func(f): return f.kind == "harmed" and f.target == "keeper" and f.actors == ["host"]))

	# Kill a resident: fate, faction hostility, quest lead, memory and privacy.
	var killed := await Chronicle.propose(s, "host", "I kill %s with my axe" % keeper, "", null)
	assert(keeper in killed and "hostile" in killed and "Quest Updated" in killed)
	assert(not Chronicle.alive(s, "keeper") and s.factions.folk.standing == -3)
	assert(Factions.stance(s.factions.folk.standing) == "hostile")
	assert(Quests.blood_owed(s, "court") == ["folk"])
	var survivors := Residents.public_view(s,"host")
	assert(survivors.size() == s.site_cast.court.size())
	assert(not survivors.any(func(n): return n.id == "keeper"))
	assert(await Residents.talk(s, "host", "keeper", "Hello", null) == "")
	assert(Chronicle.check(s, "host", "I kill " + keeper, {"kind":"killed","target":keeper}).error == "dead")
	var liar := Liar.new()
	liar.target = keeper
	assert(await Chronicle.propose(s, "host", "I murder " + keeper + " again", "Steel flashes.", liar) == "")
	assert(Director.narration_defect(s, "%s waves you over and pours an ale by the hearth." % keeper, "look around") == "dead")
	assert(Director.narration_defect(s, "%s lies dead and cold beside the hearth." % keeper, "look around") != "dead")
	assert(keeper in Chronicle.brief(s) and "hostile" in Chronicle.brief(s))
	var ghost := World.register_site(s, "court", {"name":"Ghost Inn","description":"A grey inn.","npc":keeper,"role":"innkeeper","goal":"Pour."})
	assert(ghost == "")
	assert(Campaign.valid(s))

	# Rumors travel outward on the offscreen schedule; arrival tells the news.
	for i in 48:
		assert(Campaign.push_entry(s, "Table: Time passes."))
		Chronicle.advance(s)
	var fact: Dictionary = s.chronicle.facts.filter(func(f): return f.kind == "killed")[0]
	assert("quay" in fact.heard and "fen" in fact.heard and "archive" in fact.heard)
	# A dead resident's post is filled; the ledger still remembers the dead.
	var heir_id := Residents.local_id(s)
	var heir: String = s.residents[heir_id].name
	assert(heir_id != "keeper" and heir != keeper and Chronicle.alive(s,heir_id) and keeper in Chronicle.dead_names(s))
	assert(s.residents.keeper.name == keeper and s.story.sites.court.npc == keeper and Campaign.valid(s))
	assert(s.residents[heir_id].role == s.residents.keeper.role)
	for field in ["goal","voice","appearance"]:
		assert(s.residents[heir_id][field] != s.residents.keeper[field])
	assert(s.residents[heir_id].bonds.is_empty() and s.residents[heir_id].contacts.is_empty() and Factions.of_resident(s,heir_id).is_empty())
	assert(Factions.of_resident(s,"keeper") == "folk" and Director.outcome_facts(s).resident_id == heir_id)
	assert(Chronicle._guess(s, "I stab %s the %s" % [keeper, s.residents.keeper.role]) == "")
	s.residents.keeper.name = heir.split(" ")[0] + " Coal-Eye"
	assert(Chronicle._guess(s, "I stab %s" % heir) == heir_id and Chronicle._guess(s, "I stab %s Coal-Eye" % heir.split(" ")[0]) == "")
	assert(Chronicle._guess(s, "I stab %s the delver" % heir.split(" ")[0]) == "" and Chronicle._guess(s, "I stab him in the eye") == heir_id)
	s.residents.keeper.name = keeper
	assert(s.chronicle.facts.any(func(f): return f.kind == "succession" and f.target == heir_id and f.cause == fact.id and heir in f.text))
	assert(Director.narration_defect(s, "%s waves you over and pours an ale by the hearth." % keeper, "look around") == "dead")
	assert(Chronicle.check(s, "host", "I kill " + keeper, {"kind":"killed","target":keeper}).error == "dead")
	var post_save := s.duplicate(true)
	post_save.erase("posts")
	post_save.residents.keeper.name = heir
	post_save.residents.erase(heir_id)
	for person in post_save.residents.values():
		person.erase("post")
	post_save.bonds = {"host":2}
	post_save.story.sites.court.npc = heir
	post_save.chronicle.version = 1
	post_save.chronicle.fates = {"keeper":[keeper]}
	for event in post_save.chronicle.facts:
		if event.target == heir_id:
			event.target = "keeper"
		if event.has("residents"):
			event.residents = event.residents.map(func(id): return "keeper" if id == heir_id else id)
	var legacy_json := JSON.stringify(post_save)
	var migrated: Dictionary = Store.normalized(JSON.parse_string(legacy_json))
	var same: Dictionary = Store.normalized(JSON.parse_string(legacy_json))
	assert(Campaign.upgrade(migrated) and Campaign.upgrade(same) and Campaign.valid(migrated) and migrated == same)
	assert(Residents.local_id(migrated) == "keeper" and migrated.residents.keeper.name == heir and migrated.residents.keeper.bonds.host == 2)
	var deaths: Array = migrated.chronicle.facts.filter(func(event): return event.kind == "killed")
	var former_id: String = deaths[0].target
	assert(former_id != "keeper" and migrated.chronicle.fates == {former_id:true} and migrated.residents[former_id].name == keeper)
	assert(deaths[0].residents == [former_id])
	assert(migrated.chronicle.facts.any(func(event): return event.kind == "succession" and event.target == "keeper" and event.cause == deaths[0].id))
	assert(Factions.of_resident(migrated,former_id) == "folk" and Factions.of_resident(migrated,"keeper").is_empty())
	for shared_name in [keeper,heir]:
		var namesake := post_save.duplicate(true)
		namesake.party.host.name = shared_name
		assert(Campaign.upgrade(namesake) and Campaign.valid(namesake))
		assert(not namesake.party.host.has("person_id") and keeper in Chronicle.dead_names(namesake))
	s = await travel(game, s, "quay")
	assert("Word has reached" in s.journal.back() and keeper in s.journal.back())
	# Same-faction residents elsewhere remember: the pilot is cold toward the company.
	var near = await game.turn(s, "host", "walk", "", s.scene.keeper)
	var chat = await game.turn(near.state, "host", "Any work going?", "", -1)
	assert(chat and pilot in chat.state.journal.back() and "Keep your distance" in chat.state.journal.back())
	s = chat.state

	# Faction pressure decides the outward sign when returning to a site.
	s.chronicle.pressure.court = "aid"
	s = await travel(game, s, "court")
	assert(s.world.places.court.sign == "shelter" and "court" not in s.chronicle.pressure)

	# Amends close the blood lead and restore standing.
	assert("cost" in (await game.turn(s, "host", "/amends", "", -1)).state.journal.back())
	s.quests.gold = 40
	var paid = await game.turn(s, "host", "/amends", "", -1)
	assert(paid and Campaign.valid(paid.state))
	s = paid.state
	assert(s.factions.folk.standing == 0 and Quests.blood_owed(s, "court").is_empty())

	# Rumors that arrive after a visit are told on the next one, once.
	Chronicle.news(s, "archive")
	while Chronicle.news(s, "archive"):
		pass
	var late := Chronicle.record(s, "aided", {"site":"fen", "target":"tender", "actors":["host"], "faction":Factions.of_resident(s, "tender"), "text":"Someone pulled a child from the fen."})
	assert(late and Chronicle.news(s, "archive") == "")
	late.heard.append("archive")
	assert("pulled a child" in Chronicle.news(s, "archive") and Chronicle.news(s, "archive") == "")
	var queued := []
	for i in 3:
		var rumor := Chronicle.record(s,"combat_down",{"text":"Pending rumor %d." % i})
		rumor.heard.append("archive")
		queued.append(rumor)
	assert(Chronicle.news(s,"archive",0) == "" and queued.all(func(f): return "archive" not in f.told))
	var first := Chronicle.news(s,"archive")
	assert("Pending rumor 1. Pending rumor 2." in first and not "Pending rumor 0." in first)
	assert("archive" not in queued[0].told and "archive" in queued[1].told and "archive" in queued[2].told)
	assert("Pending rumor 0." in Chronicle.news(s,"archive") and Chronicle.news(s,"archive") == "")
	assert(Campaign.valid(s))

	assert(Chronicle.intent("How do we stop the attacks?") == "" and Chronicle.intent("I attack the guard") == "harmed")
	assert(Chronicle.intent("Wait, did someone try to kill you, Iona?") == "" and Chronicle.intent("I punch him and yell where is it?") == "harmed" and Chronicle.intent("Do attack him") == "harmed" and Chronicle.intent("I punch him and yell \"where is it?\"") == "harmed")
	var again := Quests.on_fact(s, {"kind":"killed","faction":"folk","site":"fen"}, {"target_name":"Ash","faction_name":"Folk","site_name":"Fen"})
	var reopened: Dictionary = s.quests.leads.filter(func(l): return l.id == "blood_folk")[0]
	assert(again and reopened.status == "active" and reopened.site == "fen" and "Ash" in reopened.title)
	Quests._set_lead(s.quests, "blood_folk", "done")

	# Threat agendas create leads; engine victories close them.
	s.factions.threat.progress = Factions.AGENDA - 1
	s.cleared = false
	var occupied_before: int = s.chronicle.next
	Chronicle._simulate(s, "court")
	assert(s.chronicle.next == occupied_before and s.factions.threat.progress == Factions.AGENDA - 1)
	var actor_site: String = s.party.host.site
	s.party.host.site = "quay"
	Chronicle._simulate(s, "court")
	s.party.host.site = actor_site
	assert(s.quests.leads.any(func(l): return l.id == "threat_court" and l.status == "active"))
	var before := Chronicle.digest(s)
	s.cleared = true
	Campaign.settle(s, before, "host")
	assert(s.chronicle.facts.any(func(f): return f.kind == "victory" and f.site == "court" and f.source == "engine"))
	assert(s.quests.leads.any(func(l): return l.id == "threat_court" and l.status == "done"))
	assert(Campaign.valid(s))

	# The site graph grows past the old six-place cap and stays valid.
	var grown := s.duplicate(true)
	for i in 12:
		var id := World.register_site(grown, "court", {"name":"Lane House %d" % i, "description":"A narrow timber house.",
			"npc":"Hollis", "role":"merchant", "goal":"Sell lamp oil."})
		assert(id.begins_with("dyn_"))
		Residents.register_resident(grown, id, grown.story.sites[id])
	Chronicle.ensure(grown)
	assert(grown.story.sites.size() == 16 and Campaign.valid(grown))
	for site in grown.chronicle.agenda:
		assert(World._spare(grown, site) >= 0)
	var due: int = grown.chronicle.agenda.keys().size()
	for i in 200:
		Campaign.push_entry(grown, "Table: Time passes.")
	var stamp: Dictionary = grown.chronicle.agenda.duplicate()
	Chronicle.advance(grown)
	var ticked: int = grown.chronicle.agenda.keys().filter(func(k): return grown.chronicle.agenda[k] != stamp[k]).size()
	assert(due > Chronicle.BUDGET and ticked == Chronicle.BUDGET)
	assert(Factions.of_site(grown, grown.world.dynamic_links.keys().filter(func(k): return k.begins_with("dyn_"))[0]) != "")

	# Snapshots expose public facts and faction standing, never private agendas.
	var view := Campaign.snapshot(s, "host")
	var text := JSON.stringify(view)
	assert(view.chronicle.factions.size() == 4 and view.chronicle.fallen == [keeper])
	assert("agenda" not in text and "bonds" not in text and "contacts" not in text)
	await integrated_outcomes(game)
	print("PASS split-party witnesses, tactical ledger, escape, companion memory and terrain context")
	print("PASS ledger facts, factions, proposal validation, rumors, schedules, migration and scaling")
	quit()

func integrated_outcomes(game: Campaign):
	var s := Campaign.Reach.new_state(Campaign.Reach.layout(Campaign.Reach.SAMPLE),Campaign.Reach.OPENING)
	assert(await game.initialize(s,false,"standard"))
	assert(Campaign.add_member(s,"p2","Here","Guardian",true))
	assert(Campaign.add_member(s,"p3","Away","Guardian",true))
	s.open = true
	s.party.p3.following = ""
	s.party.p3.at = World.public_view(s).exits.quay
	var trip := await game.turn(s,"p3","/travel quay","",-1)
	assert(trip and Campaign.valid(trip.state))
	assert(trip.state.chronicle.facts.any(func(f): return f.kind == "separated" and f.site == "court" and f.witnesses == ["host","p2"]))
	s = Campaign.scope(trip.state,"host")
	s.scene.rocks.erase(56)
	s.scene.rocks.erase(57)
	s.scene.rocks.erase(58)
	s.scene.elevation = []
	s.scene.elevation.resize(Grid.count(s.scene))
	s.scene.elevation.fill(0)
	s.scene.elevation[56] = 15
	s.scene.elevation[57] = 15
	s.party.host.at = 56
	s.party.p2.at = 56
	assert(Director.party_locations(s).host.elevation_ft == 15 and not Director.party_locations(s).p3.present)
	assert(Director.terrain_facts(s).adjacent[57].elevation_ft == 15)
	assert(Chronicle.check(s,"p3","kill the keeper",{"kind":"killed","target":"keeper"}).has("error"))
	assert(Chronicle.check(s,"host","kill the keeper",{"kind":"killed","target":"keeper","hex":99}).has("error"))
	game.rng.seed = 987
	var challenge := await game.turn(s,"host","/op challenge","",-1)
	assert(challenge)
	s = challenge.state
	s.party.host.at = 56
	s.party.p2.at = 56
	s.combat.at = 57
	s.combat.hp = 1
	s.combat.index = s.combat.order.find("host")
	var escape := s.duplicate(true)
	for seed in 100:
		game.rng.seed = seed
		if Party.Character.check(s.party.host,"athletics",11,game.rng).success:
			game.rng.seed = seed
			break
	var pushed := await game.turn(s,"host","/op push","",-1)
	assert(pushed and Campaign.valid(pushed.state) and pushed.state.cleared)
	var new_facts: Array = pushed.state.chronicle.facts.filter(func(f): return f.id >= s.chronicle.next)
	for kind in ["ledge_shove","fall_death","victory"]:
		assert(new_facts.any(func(f): return f.kind == kind and f.witnesses == ["host","p2"] and f.residents == ["keeper"]))
	assert(pushed.state.factions.threat.power < s.factions.threat.power and Chronicle.alive(pushed.state,"keeper"))
	assert(pushed.state.companion_approval.p2.host.memories.size() == 1 and not pushed.state.companion_approval.has("p3"))
	Chronicle._simulate(pushed.state,"court")
	assert(Chronicle.heard(pushed.state,"quay",20).any(func(line): return "died from the fall" in line))

	escape.scene.elevation.fill(0)
	escape.combat.at = World.public_view(escape).exits.quay
	escape.combat.order = ["host",Party.FOE,"p2"]
	escape.combat.initiative = {"host":20,Party.FOE:10,"p2":2}
	escape.combat.index = 0
	var fled := await game.turn(escape,"host","/op guard","",-1)
	assert(fled and Campaign.valid(fled.state) and fled.state.cleared)
	assert(fled.state.chronicle.facts.any(func(f): return f.kind == "foe_fled"))
	assert(not fled.state.chronicle.facts.any(func(f): return f.kind in ["combat_kill","fall_death"]))
