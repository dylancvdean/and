extends SceneTree

const Campaign = preload("res://game/expedition.gd")
const Grid = Campaign.Grid
const Party = Campaign.Party
const Reach = Campaign.Reach
const Content = Campaign.Content

func _initialize():
	run.call_deferred()

func run():
	var game := Campaign.new(null)
	advance_fall()
	await ai_fall(game)
	await legacy_roles(game)
	await generated_return_routes(game)
	foe_routes_to_melee()
	foe_avoids_unaffordable_climb()
	var s := Reach.new_state(Reach.layout(Reach.SAMPLE),Reach.OPENING)
	assert(await game.initialize(s,true,"standard"))
	s.version = 2
	s.scene.erase("elevation")
	s.scene.erase("edges")
	assert(Campaign.upgrade(s) and s.version == 5 and Grid.elevation(s.scene,56) == 0)

	var scene: Dictionary = s.scene
	scene.elevation = []
	scene.elevation.resize(Grid.count(scene))
	scene.elevation.fill(0)
	scene.elevation[57] = 5
	scene.elevation[58] = 15
	scene.elevation[59] = 10
	scene.edges = [[56,57,"ledge"],[57,58,"climb"],[58,59,"stairs"]]
	assert(Grid.terrain_valid(scene))
	assert(Grid.step_cost(scene,56,57) == -1 and Grid.step_cost(scene,57,56) == 1)
	assert(Grid.step_cost(scene,57,58) == 3 and Grid.step_cost(scene,58,59) == 1)
	assert(Grid.fall_dice(scene,58,57) == 0 and Grid.fall_dice(scene,58,57,true) == 1)
	assert(Grid.path_cost(scene,Grid.path(scene,57,58)) == 3)
	var neighbors := Grid.neighbors(scene,57)
	assert(56 in neighbors and 58 in neighbors)
	assert(58 not in Grid.distances(scene,57,[],2))
	assert(not Grid.line_of_sight(scene,56,60))
	assert(Grid.line_of_sight(scene,58,60) and Grid.high_ground(scene,58,60) == 2)
	assert(Grid.jump_plan(scene,56,57,16,1,[]).dc > 0)
	assert(not Grid.jump_plan(scene,56,57,16,0,[]))
	assert(not Grid.jump_plan(scene,56,57,16,1,[57]))

	for direction in ["Climb up","Go up","Go down"]:
		assert(Campaign.Director.entry_query(direction).is_empty(),direction)
	var below := s.duplicate(true)
	below.at = 57
	below.party.host.at = 57
	var climbed := await game.turn(below,"host","Climb up","",-1)
	assert(climbed and climbed.state.world.id == below.world.id and climbed.state.party.host.at == 58)

	game.rng.seed = 91
	var typed := await game.turn(s,"host","jump onto the ledge","",-1)
	assert(typed.motion == "jump" and typed.state.turn == s.turn+1)
	var high: Dictionary = typed.state
	high.party.host.at = 58
	high.at = 58
	var drop := await game.turn(high,"host","/climb","",57)
	assert(drop and drop.state.party.host.at == 57 and drop.state.party.host.hp == high.party.host.hp)
	var landing := await game.turn(high,"host","/jump","",57)
	assert(landing.state.party.host.hp < high.party.host.hp and "1d6" in landing.state.journal.back())
	assert(Campaign.valid(landing.state))

	var fight: Dictionary = high.duplicate(true)
	assert(Party.resolve(fight,"host","challenge",game.rng))
	fight.combat.at = 0
	fight.combat.index = fight.combat.order.find("host")
	fight.combat.remaining = 1
	assert(57 not in Party.climb_options(fight,"host"))
	assert(57 in Party.jump_options(fight,"host"))
	assert(Party.jump(fight,"host",57,game.rng) and fight.combat.remaining == 0)
	fight.party.host = Party.create("High archer","Ranger",false)
	fight.party.host.at = 58
	fight.combat.at = 60
	assert("attack" not in Party.actions(fight,"host"))
	fight.items.bow = Campaign.Simulation.Items.create_instance("bow","longbow")
	fight.loadouts.host.inventory.append("bow")
	fight.loadouts.host.equipment.ranged = "bow"
	assert("High ground +2" in Party.resolve(fight,"host","attack",game.rng))

	var xml := FileAccess.get_file_as_string("res://content/harbor.xml")
	xml = xml.replace("</pack>",'<elevation at="57" feet="10"/><edge from="56" to="57" kind="climb"/></pack>')
	var pack := Content.parse(xml.to_utf8_buffer())
	assert(pack and Grid.elevation(Campaign.pack_layout(pack),57) == 10)
	assert(not Content.parse(xml.replace('from="56"','from="0"').to_utf8_buffer()))
	var raised := Reach.layout(Reach.SAMPLE)
	Campaign.Sites.expand(raised,2)
	var flat_count := Grid.distances(raised,56).size()
	Campaign.Architect.raise_terrain(raised,{"relief":"cliffs"})
	assert(raised.has("elevation") and Grid.terrain_valid(raised))
	assert(raised.edges.any(func(edge): return edge[2] == "stairs"))
	assert(Grid.distances(raised,56).size() == flat_count)
	print("PASS weighted terrain, targeted jumps, falls, LOS, migration and authored elevations")
	quit()

func generated_return_routes(game: Campaign):
	var s := await game.begin_story(Campaign.Stories.TEMPLATES[0])
	s.scene.shape = 1
	s.scene.rocks = [3,12,28,41,50,54,289,121,281,299,232,189,185,241,171,260,245,240,151,266,110,204,276,248,168,145]
	s.story_blueprint.relief = "plateau"
	assert(await game.initialize(s,false,"standard"))
	var scene: Dictionary = s.scene
	var exit: int = Campaign.World.public_view(s).exits.quay
	assert(scene.has("elevation") and not Grid.path(scene,56,120).is_empty())
	assert(not Grid.path(scene,120,exit).is_empty(), "Generated ledges must not strand party members below them")

	scene.elevation.fill(0)
	for tile in [108,109,112,113]:
		scene.elevation[tile] = 5
	scene.edges = [[108,64,"stairs"],[109,114,"climb"],[109,64,"ledge"],[109,65,"ledge"],[112,120,"ledge"],[113,114,"ledge"]]
	s.party.host.at = 120
	s.at = 120
	assert(Campaign.valid(s) and Grid.path(scene,120,exit).is_empty())
	assert(Campaign.upgrade(s) and scene.elevation[112] == 5 and Grid.edge_kind(scene,109,65) == "ledge")
	assert(Grid.edge_kind(scene,112,120) == "climb")
	var walked := await game.turn(s,"host","walk","",exit)
	assert(walked and walked.state.party.host.at == exit)

func encounter(cells: Array, heights: Dictionary, edges: Array) -> Dictionary:
	var scene := {"name":"Cliff","keeper":19,"gate":4,"relic":36,"rocks":[],
		"elevation":[],"edges":edges}
	scene.elevation.resize(Grid.CORE)
	scene.elevation.fill(0)
	for tile in Grid.CORE:
		if tile not in cells:
			scene.rocks.append(tile)
	for tile in heights:
		scene.elevation[tile] = heights[tile]
	return {"scene":scene,"at":56,"cleared":false,"difficulty":"standard",
		"party":{"host":Party.create("First","Guardian",false),
			"p2":Party.create("Second","Guardian",true),
			"p3":Party.create("Third","Guardian",true)},
		"turn":0,"journal":[],"world":{"id":"court"},
		"combat":{"id":Party.FOE,"name":"Foe","hp":18,"max_hp":18,"at":59,
			"round":1,"order":["host","p2","p3",Party.FOE],"index":0,
			"remaining":6,"guards":[],"other":{},"death_saves":{},"foe_effects":{}}}

func advance_fall() -> bool:
	var s := encounter([49,50,56,57,58,59],{56:10},[])
	s.party.host.hp = 1
	s.party.p2.at = 49
	s.party.p3.at = 50
	var rng := RandomNumberGenerator.new()
	rng.seed = 91
	var result := Party.resolve(s,"host","advance",rng)
	assert(s.party.host.hp == 0 and s.party.host.at == 57)
	assert(Party.current(s) == "p2" and "falls (1d6" in result)
	return true

func ai_fall(game) -> bool:
	var s := encounter([48,56,57,58,59],{56:10},[])
	s.party.host.at = 58
	s.party.host.hp = 0
	s.party.p2.at = 56
	s.party.p2.hp = 1
	s.party.p3.at = 48
	s.combat.index = 1
	assert(Party.plan_ai_turn(s,"p2").move == 57)
	game.rng.seed = 91
	assert(await game.ai_turn(s,"p2"))
	assert(s.party.p2.hp == 0 and s.party.p2.at == 57 and Party.current(s) == "p3")
	assert(s.turn == 1 and "falls (1d6" in s.journal.back())
	return true

func legacy_roles(game) -> bool:
	var s := Campaign.authored("res://content/harbor.xml")
	assert(await game.initialize(s,true,"standard"))
	for role in ["elevation","edges"]:
		var legacy: Dictionary = s.pack.entities.beacon.duplicate(true)
		legacy.role = role
		legacy.at = 17 if role == "elevation" else 16
		s.pack.entities["legacy_" + role] = legacy
		s.pack.scene[role] = legacy.at
	s.version = 2
	assert(Campaign.upgrade(s) and Campaign.valid(s))
	assert("inspect" in Content.actions(s.pack,17) and "inspect" in Content.actions(s.pack,16))
	assert(not s.scene.has("elevation") and not s.scene.has("edges"))
	return true

func foe_routes_to_melee() -> bool:
	var s := encounter([40,41,42,43,51,56,57,58,48],{51:5,58:10},
		[[57,58,"climb"],[42,51,"stairs"]])
	s.party = {"host":s.party.host}
	s.party.host.at = 58
	s.combat.at = 56
	assert(Grid.path(s.scene,56,58) == [56,57,58])
	assert(not Grid.melee_reach(s.scene,57,58) and Grid.melee_reach(s.scene,51,58))
	var rng := RandomNumberGenerator.new()
	rng.seed = 91
	var log := PackedStringArray()
	Party._wave(s,Party.FOE,rng,log)
	assert(s.combat.at != 57 and "closes in" in log[0])
	Party._wave(s,Party.FOE,rng,log)
	assert(s.combat.at == 51 and log.size() > 1)
	return true

func foe_avoids_unaffordable_climb():
	var s := encounter([32,33,34,35,40,43,51,48,56,57,58],{57:20,58:20,51:15,43:10,35:5},
		[[56,57,"climb"],[43,51,"stairs"],[35,43,"stairs"],[34,35,"stairs"]])
	s.party = {"host":s.party.host}
	s.party.host.at = 58
	s.combat.at = 56
	assert(Grid.step_cost(s.scene,56,57) == 5 and Party._foe(s).speed == 4)
	assert(Grid.melee_reach(s.scene,57,58) and Grid.melee_reach(s.scene,51,58))
	var rng := RandomNumberGenerator.new()
	rng.seed = 91
	var log := PackedStringArray()
	Party._wave(s,Party.FOE,rng,log)
	assert(s.combat.at != 56)
	Party._wave(s,Party.FOE,rng,log)
	assert(s.combat.at == 51 and log.size() > 2)
