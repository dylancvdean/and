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
	var s := Reach.new_state(Reach.layout(Reach.SAMPLE),Reach.OPENING)
	assert(await game.initialize(s,true,"standard"))
	s.version = 2
	s.scene.erase("elevation")
	s.scene.erase("edges")
	assert(Campaign.upgrade(s) and s.version == 3 and Grid.elevation(s.scene,56) == 0)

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
