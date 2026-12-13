extends SceneTree

const Grid = preload("res://game/board.gd")
const Reach = preload("res://game/reach.gd")
const Party = preload("res://game/party.gd")
const Rulings = preload("res://game/rulings.gd")
const Rules = preload("res://rules/fifth.gd")

func _initialize():
	assert(_legacy())
	assert(_profiles())
	for shape in range(1, Grid.SHAPE_COUNT + 1):
		var scene: Dictionary = Reach.SAMPLE.duplicate(true)
		scene.shape = shape
		assert(_geometry(scene))
		assert(_story(scene,["grove","ember","frost"][(shape-1)%3]))
	print("PASS irregular boards, legacy hexes, paths, backgrounds, story encounters and persistent marks")
	quit()

func _legacy():
	assert(Grid.count(Reach.SAMPLE) == 64)
	var old := Reach.SAMPLE.merged({"shore":"wreck"})
	assert(Grid.count(old) == Grid.waterfront.points.size())
	assert(not Grid.path(Reach.SAMPLE,56,64))
	assert(Grid.path(old,56,64))
	for id in Grid.count(old):
		assert(Grid.point(id) == Grid.point(id,old))
		if id < Grid.CORE:
			assert(Grid.point(id,Reach.SAMPLE) == Vector2i(id % 8,id / 8))
	for invalid in [null,0,1.1,-1,Grid.SHAPE_COUNT+1,"2",true,{}]:
		assert(not Reach.layout(old.merged({"shape":invalid})))
	var rooms := []
	for id in 64:
		rooms.append(id % 8)
	var interior := Reach.SAMPLE.merged({"rooms":rooms})
	assert(not Reach.layout(interior.merged({"shape":1})))
	assert(Grid.path(interior,27,36) == [27,35,36])
	return true

func _profiles():
	var member := Party.create("Uma","Guardian",false)
	var s := {"party":{"host":member},"cleared":false,"combat":{}}
	assert(Party.valid(s))
	for background in Party.BACKGROUNDS:
		assert(Party.customize(member,background,"I owe a favor.","#FFa580","profile8"))
		assert(member.appearance == "ffa580" and member.bio == "I owe a favor.")
		assert(member.skills.size() == 3 and member.skills.back() == Party.BACKGROUNDS[background])
		assert(Party.valid(JSON.parse_string(JSON.stringify(s))))
	var original := member.duplicate(true)
	assert(not Party.customize(member,"Admin","","ffa580","profile8"))
	assert(not Party.customize(member,"Scout","xx\nTable: yes","ffa580","profile8"))
	assert(not Party.customize(member,"Scout","x".repeat(241),"ffa580","profile8"))
	assert(not Party.customize(member,"Scout","","ffa580","profile9"))
	assert(not Party.customize(member,"Scout","","qq1234","profile2"))
	assert(member == original)
	member.skills.pop_back()
	assert(not Party.valid(s))
	assert(Party.customize(member,"","x".repeat(240),"ffffff","profile1"))
	assert(member.skills.size() == 2 and Party.valid(s))
	return true

func _geometry(scene):
	var board = Grid.geometry(scene)
	var count := Grid.count(scene)
	var open := Grid.distances(scene,56)
	if scene.shape <= 3:
		assert(count == [309,318,330][scene.shape-1])
	else:
		assert(count >= 135 and count <= 240)
	assert(open.size()+scene.rocks.size() == count)
	assert(Reach.layout(JSON.parse_string(JSON.stringify(scene))) == scene)
	var shore = scene.merged({"shore":"carried"})
	assert(Reach.layout(shore) == shore and Grid.count(shore) == count)
	assert(not Grid.path(scene,56,count))
	assert(not Grid.path(scene,-1,count-1))
	var known := {}
	var farthest := 56
	for id in count:
		var p := Grid.point(id,scene)
		assert(p not in known and board.points[id] == p and Grid.find(scene,p) == id)
		known[p] = id
		if id < Grid.waterfront.points.size():
			assert(Grid.point(id) == p)
		assert(board.edges[id].size() <= 6)
		for other in board.edges[id]:
			assert(id in board.edges[other])
			if id not in scene.rocks and other not in scene.rocks:
				assert(Grid.path(scene,id,other) == [id,other])
		if id in open and open[id] > open[farthest]:
			farthest = id
	var path := Grid.path(scene,56,farthest)
	assert(path.size() > (9 if scene.shape >= 4 else 16) and path.size() == open[farthest]+1)
	assert(not Grid.path(scene,56,farthest,[farthest]))
	for tile in Grid.distances(scene,56,[],6):
		assert(open[tile] <= 6)
	var expanded: Dictionary = scene.duplicate(true)
	expanded.keeper = farthest
	assert(Reach.layout(expanded) == expanded)
	expanded.rocks.append(farthest)
	assert(not Reach.layout(expanded))
	print("Shape %d covers %d hexes including %d traversable cells." % [scene.shape,count,open.size()])
	return true

func _story(scene,biome):
	var s := Reach.new_state(scene,"A mountain pass.")
	s.story = {"title":"A pass","premise":"A trader is lost.","biome":biome}
	s.world = {"id":"court","places":{"court":{"features":[{"kind":"cache","at":128,"used":false}]}}}
	s.survey = {"props":{"court":{"at":-1}}}
	s.party = {"host":Party.create("Uma","Mage",false),"p2":Party.create("Lee","Healer",true)}
	s.discretion = true
	s.bonds = {}
	s.marks = {}
	s.combat = {}
	s.cleared = false
	var game := Reach.new(Rules)
	s.at = 128
	assert(not Rulings.apply(s,"host","attempt",{"object":"stone"}))
	s = game.resolve(s,"move",1,Grid.distances(scene,56).keys().back()).state
	for pc in s.party.values():
		pc.at = s.at
	assert(Reach.valid(s) and Party.valid(s))
	assert(Rulings.apply(s,"host","attempt",{"object":"stone"}))
	assert(Rulings.valid(s))
	s.marks.court[0].at = 128
	assert(not Rulings.valid(s))
	s.marks.court[0].at = s.at
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	assert(Party.resolve(s,"host","challenge",rng))
	assert(s.combat.name == Party.STORY_FOES[biome].court)
	assert(Party.valid(s) and (scene.shape >= 4 or s.combat.at >= Grid.CORE))
	var actor := Party.current(s)
	var options := Party.reachable(s,actor)
	assert(options)
	for tile in options:
		assert(Party.move(s.duplicate(true),actor,tile))
	for i in 30:
		if not s.combat:
			break
		actor = Party.current(s)
		var ops := Party.actions(s,actor)
		var report := Party.resolve(s,actor,"shimmer" if "shimmer" in ops else ops[0],rng)
		assert(report and not "tide" in report.to_lower() and Party.valid(s))
	assert(s.cleared and Party.STORY_CHARM in s.party.host.inventory)
	assert(Party.resolve(s,"host","equip",rng) and Party.valid(s))
	assert(Party.armor(s.party.host) == 13)
	return true
