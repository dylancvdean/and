extends SceneTree

const Campaign = preload("res://game/expedition.gd")
const Residents = preload("res://game/residents.gd")
const Stories = preload("res://game/stories.gd")
const Store = preload("res://engine/store.gd")

class InvitationModel:
	var classified := []
	var sentence := ""

	func structured(prompt: String):
		if "Classify the final player's intention" in prompt:
			classified.append(prompt)
			return {"op":"invite","sentence":sentence} if sentence else {"op":"invite"}
		return {}

	func generate(_chat, _prompt):
		return ""

func _initialize():
	run.call_deferred()

func invite_flow(game, s: Dictionary) -> Dictionary:
	var walk: Dictionary = await game.turn(s,"host","walk","",s.scene.keeper)
	s = walk.state
	var id := Residents.local_id(s)
	var name: String = s.residents[id].name
	var role: String = s.residents[id].role
	var size: int = s.party.size()
	assert(not Campaign.snapshot(s,"host").npcs[0].invite)
	var early: Dictionary = await game.turn(s,"host","/invite " + id,"",-1)
	assert("trust" in early.state.journal.back() and early.state.party.size() == size)
	assert(not Residents.is_invitation("I would never ask you to join us"))
	assert(not Residents.is_invitation("Who did you invite to the feast?"))
	assert(not Residents.is_invitation("If things go badly, will you join us?"))
	assert(Residents.is_invitation("Come with us") and Residents.is_invitation("I'd like to recruit you"))
	for line in ["Thank you for the help","I appreciate your watch"]:
		s = (await game.turn(s,"host",line,id,-1)).state
	assert(Campaign.snapshot(s,"host").npcs[0].invite)
	for phrase in ["How about you join us?","Would you join us?","Want to come with us?","Recruit her","Recruit him","Recruit them",
		"Join us. Don't worry, you can ride with us."]:
		assert(Residents.is_invitation(phrase),phrase)
		var result: Dictionary = await game.turn(s,"host",phrase,id,-1)
		assert(result and result.state.party.size() == size + 1,phrase)
	for phrase in ["Don't join us","How about you don’t join us?","How about you ask her to join us?",
		"Why would you join us?","Who did you recruit?","If things go badly, will you join us?"]:
		assert(not Residents.is_invitation(phrase),phrase)
	for phrase in ["How about you join us if we win?","Come with us when the gate opens.",
		"Join us unless it rains.","Would you join us once the road is clear?",
		"Join us after the feast.","Come with us tomorrow."]:
		assert(not Residents.is_invitation(phrase),phrase)
		var deferred: Dictionary = await game.turn(s,"host",phrase,id,-1)
		assert(deferred and deferred.state.party.size() == size,phrase)
	for phrase in ["They fought in the last fight. With us, the inn was safe.",
		"Will they fight? With us, the inn was safe.","You can fight! With us, the inn is safe.",
		"They fought in the last fight; with us, the inn was safe."]:
		assert(not Residents.is_invitation(phrase),phrase)
		var talked: Dictionary = await game.turn(s,"host",phrase,id,-1)
		assert(talked and talked.state.party.size() == size,phrase)
	for phrase in ["Join us. Actually, don't join us.","Come with us. Actually, don't join.",
		"Join us. Never mind.","Join us. Forget it.","Recruit her. Actually, don't recruit her."]:
		assert(not Residents.is_invitation(phrase),phrase)
		var withdrawn: Dictionary = await game.turn(s,"host",phrase,id,-1)
		assert(withdrawn and withdrawn.state.party.size() == size,phrase)
	assert(Residents.is_invitation("Join us. I have no map."))
	var model := InvitationModel.new()
	var live := Campaign.new(model)
	for rephrased in ["Would you consider signing on as our guide?","How about you sign on as our guide?",
		"No. How about you sign on as our guide?","How about you sign on as our guide? No."]:
		assert(not Residents.is_invitation(rephrased))
		var interpreted := await live.turn(s,"host",rephrased,id,-1)
		assert(model.classified.back().ends_with("Player: " + rephrased))
		assert(interpreted and interpreted.state.party.size() == size + 1 and Campaign.valid(interpreted.state),rephrased)
	for phrase in ["Would you please not join us?","How about you sign on as our guide if the road clears?"]:
		var rejected := await live.turn(s,"host",phrase,id,-1)
		assert(model.classified.back().ends_with("Player: " + phrase) and rejected and rejected.state.party.size() == size,phrase)
	model.sentence = "How about you sign on as our guide?"
	var cited := await live.turn(s,"host",model.sentence + " I have no map.","",-1)
	assert(cited and cited.state.party.size() == size + 1)
	var reassured := await live.turn(s,"host",model.sentence + " Don't worry, you can ride with us.","",-1)
	assert(reassured and reassured.state.party.size() == size + 1)
	var withdrawn_citation := await live.turn(s,"host",model.sentence + " Never mind.","",-1)
	assert(withdrawn_citation and withdrawn_citation.state.party.size() == size)
	model.sentence = "The roads are quiet; would you sign on as our guide?"
	var semicolon := await live.turn(s,"host",model.sentence + " I have no map.","",-1)
	assert(semicolon and semicolon.state.party.size() == size + 1)
	model.sentence = "Don't sign on as our guide."
	var cited_negation := await live.turn(s,"host",model.sentence + " I have a map.","",-1)
	assert(cited_negation and cited_negation.state.party.size() == size)
	for citation in ["Sign on as our guide.","I have a","?"]:
		model.sentence = citation
		var uncited := "Don't sign on as our guide. I have a map."
		var rejected_citation := await live.turn(s,"host",uncited,id,-1)
		assert(model.classified.back().ends_with("Player: " + uncited))
		assert(rejected_citation and rejected_citation.state.party.size() == size,citation)
	var other: String = s.residents.keys().filter(func(r): return r != id)[0]
	var misaddressed: Dictionary = await game.turn(s,"host","Will you join us, " + s.residents[other].name + "?",id,-1)
	assert(misaddressed.state.party.size() == size and "not here" in misaddressed.state.journal.back())
	var joined: Dictionary = await game.turn(s,"host","Will you join us, " + name + "?",id,-1)
	s = joined.state
	assert(Campaign.valid(s))
	assert(s.party.size() == size + 1)
	var key: String = s.party.keys().filter(func(k): return s.party[k].name == name)[0]
	var member: Dictionary = s.party[key]
	assert(key in s.customized and not Campaign.can_create(s,key))
	assert(member.ai and member.following == "host" and member.role == Residents.recruit_class(role))
	assert(member.at == s.party.host.at and member.site == s.party.host.get("site",s.world.id))
	var successor := Residents.local_id(s)
	assert(member.person_id == id and s.residents[id].name == name and s.residents[id].contacts.has("host"))
	assert(s.residents[id].bonds.host >= Residents.RECRUIT_RAPPORT and member.appearance == s.residents[id].appearance and member.voice == s.residents[id].voice)
	assert(successor != id and Residents.public_view(s,"host")[0].id == successor and s.residents[successor].bonds.is_empty())
	if s.has("chronicle"):
		var kinds: Array = s.chronicle.facts.map(func(f): return f.kind)
		assert("recruited" in kinds and "succession" in kinds)
		assert(s.chronicle.facts.any(func(f): return f.kind == "recruited" and f.target == id))
		assert(s.chronicle.facts.any(func(f): return f.kind == "succession" and f.target == successor))
	var reloaded = Store.normalized(JSON.parse_string(JSON.stringify(s)))
	assert(Campaign.valid(reloaded))
	assert(reloaded.party[key].person_id == id and reloaded.residents[id] == s.residents[id] and Residents.local_id(reloaded) == successor)
	var legacy := s.duplicate(true)
	legacy.erase("posts")
	legacy.bonds = {}
	legacy.party[key].erase("person_id")
	legacy.residents[id] = legacy.residents[successor]
	legacy.residents.erase(successor)
	for person in legacy.residents.values():
		person.erase("post")
	if legacy.has("story"):
		legacy.story.sites[legacy.world.id].npc = legacy.residents[id].name
	legacy.chronicle.version = 1
	for fact in legacy.chronicle.facts:
		if fact.target == successor:
			fact.target = id
		fact.residents = fact.residents.map(func(person): return id if person == successor else person)
	for retained in [["recruited","succession"], ["succession"], ["recruited"], []]:
		var fixture := legacy.duplicate(true)
		fixture.chronicle.facts = fixture.chronicle.facts.filter(func(f): return f.kind in retained)
		var data := JSON.stringify(fixture)
		var migrated: Dictionary = Store.normalized(JSON.parse_string(data))
		var same: Dictionary = Store.normalized(JSON.parse_string(data))
		assert(Campaign.upgrade(migrated) and Campaign.valid(migrated),str(retained))
		assert(Campaign.upgrade(same) and migrated == same and Campaign.upgrade(migrated) and migrated == same)
		if retained:
			var former: String = migrated.party[key].person_id
			assert(former != id and migrated.residents[former].name == name and migrated.residents[former].post == id)
		else:
			assert(not migrated.party[key].has("person_id"))
	return s

func run():
	var game := Campaign.new(null)
	var s := Campaign.authored("res://content/harbor.xml")
	assert(await game.initialize(s,false,"standard"))
	s = await invite_flow(game, s)
	while s.party.size() < 4:
		assert(Campaign.add_member(s,"p%d" % (s.party.size()+1),"Filler %d" % s.party.size(),"Mage",true))
	var occupant := Residents.local_id(s)
	s.residents[occupant].bonds.host = 3
	assert(Residents.invite_refusal(s,"host",occupant) == "The company is already full.")
	var story: Dictionary = await game.begin_story(Stories.TEMPLATES[0])
	assert(await game.initialize(story,false,"standard"))
	var custom := await game.turn(story,"host","/recruit Mage Fresh Volunteer","",-1)
	assert(custom and custom.state.party.p2.name == "Fresh Volunteer")
	assert(custom.state.chronicle.facts.any(func(f):
		return f.kind == "recruited" and f.source == "engine" and f.actors == ["host","p2"] and f.target == "" and "Fresh Volunteer" in f.text))
	assert(Campaign.valid(custom.state))
	await invite_flow(game, story)
	print("PASS offline invitations and model-classified questions preserve recruitment guards")
	print("PASS resident invitations, rapport gate, succession, ledger fact and reload")
	quit()
