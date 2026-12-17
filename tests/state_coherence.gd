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
	await check_cast(game,s.duplicate(true))
	await check_items(game,s.duplicate(true))
	await check_conditions(game,s.duplicate(true))
	await check_gear(game,s.duplicate(true))
	await check_camp(game,s.duplicate(true))
	assert(not await game.turn(s, "host", "/cast fireball 18", "", -1))
	s = (await game.turn(s, "host", "/srd_class wizard", "", -1)).state
	assert(Game.valid(s) and s.party.host.role == "Mage" and Game.snapshot(s,"host").simulation.actors.host.class_id == "wizard")
	assert(not await game.turn(s, "host", "/cast fireball", "", -1))
	assert(not await game.turn(s, "host", "/cast fire_bolt 99999", "", -1))
	assert(not await game.turn(s,"host","/cast fire_bolt nonsense","",-1))
	var mage: Dictionary = Game.snapshot(s,"host").simulation.actors.host.sheet
	assert("fireball" not in mage.spells and "grease" in mage.spells)
	assert(mage.spellcasting.prepared == Game.Party.prepared(s.party.host))
	assert(mage.spells == Game.Director.company_facts(s).host.exploration_spells)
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

func check_gear(game, s: Dictionary):
	var first := Game.snapshot(s,"host")
	assert(first.simulation.actors.host.weapon.dice == [1,8])
	s = (await game.turn(s,"host","/unequip host_shield","",-1)).state
	var second := Game.snapshot(s,"host")
	assert(second.defense == first.defense - 2 and second.simulation.actors.host.weapon.dice == [1,10])
	s = (await game.turn(s,"host","/equip host_shield","",-1)).state
	s.items.blade = Simulation.Items.create_instance("blade","greatsword")
	s.loadouts.host.inventory.append("blade")
	s = (await game.turn(s,"host","/equip blade","",-1)).state
	assert(Game.valid(s) and not s.loadouts.host.equipment.has("off_hand"))
	assert(not await game.turn(s,"host","/equip host_shield","",-1))
	var facts := Game.Director.company_facts(s)
	assert(facts.host.ac == second.defense and facts.host.damage_dice == [2,6])
	assert(facts.host.weapon == Game.snapshot(s,"host").simulation.actors.host.weapon.name)
	var bad := s.duplicate(true)
	bad.loadouts.host.equipment.off_hand = "host_shield"
	assert(not Game.valid(bad) and Game.upgrade(bad) and bad == s)

func check_camp(game, s: Dictionary):
	s.camp_supplies = 35
	s.party.host.hp -= 2
	assert("rest" not in Game.snapshot(s,"host").actions)
	for action in ["/rest long","/op rest"]:
		assert(not await game.turn(s,"host",action,"",-1))
	s.items.food = Simulation.Items.create_instance("food","camp_supplies")
	s.loadouts.host.inventory.append("food")
	assert(Game.Director.camp_facts(s).local_supplies == 45)
	var button: Dictionary = (await game.turn(s,"host","/op rest","",-1)).state
	var typed: Dictionary = (await game.turn(s,"host","/rest long","",-1)).state
	for result in [button,typed]:
		assert(Game.valid(result) and result.camp_supplies == 5 and not result.items.has("food"))
		assert(result.party.host.hp == result.party.host.max_hp)
		assert(Game.World.elapsed_minutes(result) == Game.World.elapsed_minutes(s) + 480)
		assert(Game.snapshot(result,"host").simulation.camp_supplies == 5)
	s.short_rests_today = 2
	assert("short_rest" not in Game.snapshot(s,"host").actions)
	assert(not await game.turn(s,"host","/rest short","",-1))

func check_conditions(game, s: Dictionary):
	s = (await game.turn(s,"host","/srd_class cleric","",-1)).state
	s = (await game.turn(s,"host","/cast guidance","",-1)).state
	var pc: Dictionary = s.party.host
	assert("Guided" in pc.conditions and pc.concentration == "guidance")
	var check := Game.Party.check(pc,"insight",13,game.rng)
	assert("Guidance" in check.report and "Guided" not in pc.conditions and not pc.has("concentration"))
	assert("Guidance" not in Game.Party.check(pc,"insight",13,game.rng).report)
	pc.conditions.append("Hidden")
	var weapon := Game.Party.weapon(s,"host")
	var first := Game.Party._weapon_strike(pc,weapon,game.rng,10,false)
	assert("advantage" in first.report and "Hidden" not in pc.conditions)
	assert("advantage" not in Game.Party._weapon_strike(pc,weapon,game.rng,10,false).report)
	pc.conditions.append("Guided")
	pc.concentration = "guidance"
	assert(Game.Party.loses_concentration(pc,100,game.rng))
	assert("Guided" not in pc.conditions and not pc.has("concentration"))

func check_items(game, s: Dictionary):
	var gold: int = s.quests.gold
	s = (await game.turn(s,"host","/barter draught","",-1)).state
	assert(Game.valid(s) and s.quests.gold == gold - 8)
	var iid := "host_supply_healing_draught"
	assert(iid in s.loadouts.host.inventory and "Healing draught" in Game.Director.company_facts(s).host.pack)
	assert(not await game.turn(s,"host","/consume " + iid,"",-1))
	s.party.host.hp -= 1
	var restored: Dictionary = Game.Reach.Store.normalized(JSON.parse_string(JSON.stringify(s)))
	assert(Game.upgrade(restored) and restored == s)
	s = (await game.turn(restored,"host","/consume " + iid,"",-1)).state
	assert(Game.valid(s) and iid not in s.items and iid not in s.loadouts.host.inventory)
	assert(s.party.host.hp == s.party.host.max_hp and "Healing draught" not in Game.Director.company_facts(s).host.pack)
	s.party.host.hp -= 1
	assert(not await game.turn(s,"host","/consume " + iid,"",-1))
	s.items.host_potion_of_healing.qty = 2
	s = (await game.turn(s,"host","/consume host_potion_of_healing","",-1)).state
	assert(s.items.host_potion_of_healing.qty == 1 and Game.valid(s))
	s.party.host.inventory.append(Game.Party.ANTITOXIN)
	assert(Game.upgrade(s) and Game.upgrade(s))
	assert(Game.Party.supply_count(s,"host",Game.Party.ANTITOXIN) == 1)
	assert(Game.Party.ANTITOXIN not in s.party.host.inventory)
	s.party.host.conditions.append("Poisoned")
	s = (await game.turn(s,"host","/op antitoxin","",-1)).state
	assert(Game.valid(s) and "Poisoned" not in s.party.host.conditions)

func check_cast(game, s: Dictionary):
	s = (await game.turn(s,"host","/srd_class wizard","",-1)).state
	s = (await game.turn(s,"host","/prepare fire_bolt","",-1)).state
	var rng := RandomNumberGenerator.new()
	rng.seed = 47
	assert(Game.Party.resolve(s,"host","challenge",rng))
	s.combat.index = s.combat.order.find("host")
	s.combat.at = Game.Grid.neighbors(s.scene,s.party.host.at)[0]
	assert("firebolt" in Game.Party.actions(s,"host"))
	var button := s.duplicate(true)
	var before: int = s.party.host.slots
	game.rng.seed = 52
	var typed: String = await game.command(s,"host","/cast fire_bolt")
	game.rng.seed = 52
	assert(typed and typed == await game.command(button,"host","/op firebolt"))
	assert(s == button and s.party.host.slots == before - 1)
