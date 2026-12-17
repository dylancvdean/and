extends SceneTree

const Game = preload("res://game/expedition.gd")
const Simulation = Game.Simulation

func _initialize():
	run.call_deferred()

func run():
	var game := Game.new(null)
	game.rng.seed = 123
	var s := await game.begin_story(Game.Stories.TEMPLATES[0])
	assert(await game.initialize(s, false, "standard"))
	assert(not await game.turn(s, "host", "/cast fireball 18", "", -1))
	s = (await game.turn(s, "host", "/srd_class wizard", "", -1)).state
	assert(Game.valid(s) and s.party.host.role == "Mage" and Game.snapshot(s,"host").simulation.actors.host.class_id == "wizard")
	assert(not await game.turn(s, "host", "/cast fireball", "", -1))
	assert(not await game.turn(s, "host", "/cast fire_bolt 99999", "", -1))
	var slots: int = s.party.host.slots
	s = (await game.turn(s, "host", "/cast grease", "", -1)).state
	assert(s.party.host.slots == slots - 1 and Game.snapshot(s,"host").simulation.actors.host.sheet.spellcasting.slots["1"].cur == slots - 1)
	var blast := await game.turn(s,"host","/cast fire_bolt","",-1)
	assert(blast and Game.valid(blast.state))
	assert(blast.state.party.host.hp < s.party.host.hp and blast.state.party.host.hp >= 1)
	assert(Game.snapshot(blast.state,"host").simulation.actors.host.sheet.hp == blast.state.party.host.hp)
	assert("loses" in blast.state.journal.back())
	s.party.host.hp -= 2
	var start := Game.World.elapsed_minutes(s)
	s = (await game.turn(s, "host", "/rest short", "", -1)).state
	assert(Game.World.elapsed_minutes(s) == start + 60 and s.party.host.hit_dice == 0)
	s = (await game.turn(s, "host", "/rest long", "", -1)).state
	assert(Game.World.elapsed_minutes(s) == start + 540)
	assert(s.party.host.hp == s.party.host.max_hp and s.party.host.slots == slots)
	assert(Game.snapshot(s, "host").simulation.camp_supplies == 40)
	assert(s.memory.chronicle.facts.back().turn == s.turn)
	var npc := Game.Residents.local_id(s)
	assert(not Simulation.can_interact(s, "host", npc))
	s = (await game.turn(s, "host", "", "", s.scene.keeper)).state
	assert(Simulation.can_interact(s, "host", npc))
	var wares: Array = Simulation.trade_view(s, "host", npc).wares
	var item: Dictionary = wares[0]
	var gold: int = s.quests.gold + s.loadouts[npc].gold_gp
	s = (await game.turn(s, "host", "/buy %s %s" % [npc, item.id], "", -1)).state
	assert(item.name in Game.Director.outcome_facts(s).company.host.pack)
	assert(item.id not in s.loadouts[npc].stock)
	assert(s.quests.gold + s.loadouts[npc].gold_gp == gold)
	s = (await game.turn(s, "host", "/sell %s %s" % [npc, item.id], "", -1)).state
	assert(item.id not in s.loadouts.host.inventory and item.id in s.loadouts[npc].stock)
	assert(s.quests.gold + s.loadouts[npc].gold_gp == gold)
	var check := await Simulation.dialogue_check(s, "host", npc, "persuasion", 99, "Help us.", game.rng)
	assert("DC 13" in check.check)
	assert(check.reply == ("You have my attention." if check.passed else "That won't work on me."))
	assert(Game.valid(s))
	print("PASS state coherence across classes, spells, clocks, trade and social checks")
	quit()
