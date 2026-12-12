extends SceneTree

const Campaign = preload("res://game/expedition.gd")
const Reach = preload("res://game/reach.gd")
const Store = preload("res://engine/store.gd")
const Seats = preload("res://engine/seats.gd")
const Memory = preload("res://engine/memory.gd")
const Models = preload("res://inference/models.gd")
var game: Campaign
var s: Dictionary
var store := Store.new("crossing_" + str(OS.get_process_id()))

func _initialize():
	run.call_deferred()

func check(ok: bool, label: String):
	if not ok:
		push_error(label)
		quit(1)
		assert(false,label)

func take(action: String, tile := -1, actor := "host"):
	var result := await game.turn(s,actor,action,"",tile)
	check(not result.is_empty(),"Rejected " + action)
	s = result.state
	while s.combat and s.party[Campaign.Party.current(s)].ai:
		check(await game.ai_turn(s,Campaign.Party.current(s)),"AI stalled")
	check(Campaign.valid(s),"Invalid state after " + action)
	check(store.write(s),"Save failed")
	s = store.read()
	check(Campaign.valid(s),"Reload failed")
	print(s.turn," ",s.journal.back().left(150))

func run():
	var provider = Models.new() if "--live" in OS.get_cmdline_user_args() else null
	if provider:
		root.add_child(provider)
	game = Campaign.new(provider)
	game.rng.seed = 91
	s = Reach.new_state(Reach.layout(Reach.SAMPLE),Reach.OPENING)
	check(await game.initialize(s,true,"standard"),"Legacy migration failed")
	var legacy := s.duplicate(true)
	legacy.erase("summary_turn")
	legacy.summarized = 1
	legacy.summary = "The ferry waits."
	legacy.pages = ["a".repeat(64)]
	legacy.turn += Store.PAGE_SIZE
	check(Campaign.upgrade(legacy) and legacy.summary_turn == Store.PAGE_SIZE + 1,"Legacy summary cursor")
	var seats := Seats.new()
	seats.enqueue(11,"a".repeat(64))
	check(seats.assign(11,s.claims,s.party,false) == "host","Dedicated host")
	seats.leave(11)
	seats.enqueue(15,"a".repeat(64))
	check(seats.assign(15,s.claims,s.party,false) == "host","Reconnect")
	seats.enqueue(12,"a".repeat(64))
	check(seats.assign(12,s.claims,s.party,false) == "","Duplicate claim")
	await take("/create Mage Fern")
	await take("/recruit Guardian Mira")
	check(await game.ai_turn(s,"p2"),"Scout")
	check((await game.turn(s,"host","/travel quay","",-1)).is_empty(),"Travel through closed gate")
	await take("/voice profile3")
	await take("walk",s.scene.keeper)
	await take("Who are you?")
	check(Campaign.snapshot(s,"host").npcs[0].met,"Keeper conversation")
	check(not Campaign.snapshot(s,"p2").npcs[0].met,"Separate NPC memory")
	await take("/op explore")
	await take("walk",s.scene.relic)
	await take("take pearl")
	await take("walk",s.scene.gate)
	await take("open gate")
	await take("/travel quay")
	var quay: Dictionary = s.scene.duplicate(true)
	await take("/op explore")
	await take("/op challenge")
	for i in 30:
		if not s.combat:
			break
		var choices: Array = Campaign.Party.actions(s,"host")
		var op := "guard"
		for choice in ["burst","attack","advance"]:
			if choice in choices:
				op = choice
				break
		await take("/op " + op)
	check(s.cleared,"Encounter failed")
	await take("/op equip")
	for destination in ["archive","quay","fen","quay","court"]:
		var view := Campaign.snapshot(s,"host")
		await take("walk",view.world.exits[destination])
		await take("/travel " + destination)
		if destination == "quay":
			check(s.scene == quay and s.cleared,"Lost persistence")
		if destination in ["archive","fen"]:
			await take("/op explore")
		if destination == "archive":
			await take("walk",s.scene.keeper)
			await take("/talk archivist")
			await take("/op challenge")
			var combat := Campaign.snapshot(s,"host")
			check(combat.foes.size() == 2,"Expected paired encounter")
			var other: String = combat.foes[1].id if combat.focus == combat.foes[0].id else combat.foes[0].id
			await take("/target " + other)
			check(Campaign.Party.focus(s) == other and Campaign.Party.current(s) == "host","Target selection ended turn")
			await take("/op flee")
		if destination == "court":
			await take("walk",s.scene.keeper)
			check(Campaign.snapshot(s,"host").npcs[0].met,"Forgot returning player")
			await take("/talk keeper")
	var rendered := Campaign.snapshot(s,"host")
	check(rendered.world.scraps == 4 and rendered.world.visits == 2,"Region incomplete")
	check(rendered.summary.is_empty() and Memory.entries(s).size() == s.turn + 1,"Premature compaction")
	check(not "private_event" in JSON.stringify(rendered) and not rendered.has("claims") and not rendered.has("notes"),"Disclosure")
	check(s.party.host.voice == "profile3" and s.party.host.level >= 2,"Progression")
	DirAccess.remove_absolute(store.path)
	print("PASS seats, migration, recruitment, equipment, combat, journal, region and return")
	quit()
