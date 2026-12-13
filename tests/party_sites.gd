extends SceneTree

const Campaign = preload("res://game/expedition.gd")
const Reach = Campaign.Reach
const Party = Campaign.Party
const World = Campaign.World
const Grid = Campaign.Grid
const Store = Reach.Store
const View = preload("res://client/view.gd")
const Main = preload("res://main.tscn")

func _initialize():
	run.call_deferred()

func run():
	var game := Campaign.new(null)
	game.rng.seed = 91
	var s := Reach.new_state(Reach.layout(Reach.SAMPLE),Reach.OPENING)
	assert(await game.initialize(s,false,"standard"))
	assert(Campaign.add_member(s,"p2","Shadowheart","Healer",true))
	assert(Campaign.add_member(s,"p3","Lae'zel","Guardian",true))
	s.version = 3
	s.linked = true
	for pc in s.party.values():
		pc.erase("site")
		pc.erase("following")
	assert(Campaign.upgrade(s) and s.version == 4 and s.party.p2.following == "host")
	await chained_follow(game,s)
	var walk := await game.turn(s,"host","walk","",59)
	assert(walk.motions.size() == 2 and walk.motions[0].path == [56,57,58])
	assert(walk.state.party.p2.at == 58 and walk.state.party.p3.at == 57)
	var view := View.new()
	root.add_child(view)
	view.refresh(Campaign.snapshot(s,"host"),[],"")
	var data := Campaign.snapshot(walk.state,"host")
	data.motions = walk.motions
	view.refresh(data,walk.path,"")
	assert(view.moving_pawns.size() == 3)
	view.tween.pause()
	view.tween.custom_step(0.16)
	assert(view.moving_pawns.p2 != view.pos(56) and view.moving_pawns.p3 != view.pos(56))
	view.queue_free()
	var wait := await game.turn(walk.state,"host","Shadowheart, wait here","",-1)
	assert(wait.state.party.p2.following == "" and wait.state.party.p3.following == "host")
	s = wait.state
	s.open = true
	var gate := await game.turn(s,"host","walk","",s.scene.gate)
	var travel := await game.turn(gate.state,"host","/travel quay","",-1)
	assert(travel.state.party.host.site == "quay" and travel.state.party.p3.site == "quay")
	assert(travel.state.party.p2.site == "court" and travel.state.party.p2.at == 58)
	s = Store.normalized(JSON.parse_string(JSON.stringify(travel.state)))
	assert(Campaign.valid(s))
	assert(Campaign.snapshot(s,"p2").world.id == "court")
	await switched_companion_order(s)
	var remote := await game.turn(s,"p2","walk","",57)
	assert(remote.state.party.p2.at == 57 and remote.state.party.host.site == "quay")
	var fight := await game.turn(remote.state,"host","/op challenge","",-1)
	assert(fight and "p2" not in fight.state.combat.order and "p3" in fight.state.combat.order)
	assert(Campaign.valid(fight.state))
	assert((await game.turn(fight.state,"p2","/op challenge","",-1)).is_empty())
	var regroup := await game.turn(remote.state,"host","everyone follow me","",-1)
	assert(regroup and regroup.state.party.p2.site == "quay" and regroup.state.party.p2.following == "host")
	assert(regroup.motions.any(func(track): return track.id == "p2" and track.site == "court"))
	assert(Campaign.valid(regroup.state))
	assert(terrain_follow(game.rng))
	print("PASS party formation, named orders, split saves, scoped encounters, cross-site regroup and terrain")
	quit()

func chained_follow(game: Campaign, original: Dictionary):
	var s := original.duplicate(true)
	s.party.p2.following = ""
	s.party.p3.following = "p2"
	var link := await game.turn(s,"host","/link p2","",-1)
	assert(link and Campaign.valid(link.state))
	var walk := await game.turn(link.state,"host","walk","",59)
	assert(walk.motions.map(func(track): return track.id) == ["p2","p3"],"A nested follower did not walk")
	link.state.open = true
	link.state.party.host.at = link.state.scene.gate
	var travel := await game.turn(link.state,"host","/travel quay","",-1)
	assert(travel and travel.state.party.p3.site == "quay","A nested follower did not cross")
	assert(Campaign.valid(travel.state))

func switched_companion_order(original: Dictionary):
	var app = Main.instantiate()
	app.args = PackedStringArray(["--slot=party_orders_" + str(OS.get_process_id())])
	root.add_child(app)
	app.state = original.duplicate(true)
	assert(Campaign.add_member(app.state,"p4","Astarion","Rogue",true))
	app.state.party.p4.site = "court"
	app.state.party.p4.at = 56
	var revision: int = app.state.turn
	var remote_hex: int = app.state.party.p3.at
	await app.request("/switch p2","",-1,revision)
	assert(app.controlled_actor(1) == "p2" and app.state.world.id == "quay")
	await app.request("/ai","",-1,revision)
	assert(app.state.party.p4.at == original.party.p2.at and app.state.party.p3.at == remote_hex,
		"An order at Court did not move the Court companion")
	assert(app.state.turn == revision+1 and Campaign.valid(app.state))
	DirAccess.remove_absolute(app.store.path)
	app.queue_free()

func terrain_follow(rng: RandomNumberGenerator) -> bool:
	var scene := {"rocks":[],"elevation":[],"edges":[[56,57,"climb"],[57,58,"ledge"]]}
	scene.elevation.resize(Grid.CORE)
	scene.elevation.fill(0)
	scene.elevation[57] = 10
	scene.elevation[58] = 30
	var pc := Party.create("Climber","Guardian",true)
	var track := {"path":[56],"jumps":[]}
	assert(Party.march_leg(scene,pc,57,rng,track) and track.path == [56,57])
	assert(not Party.march_leg(scene,pc,58,rng,track,true) and pc.at == 57)
	scene.elevation[58] = 10
	scene.edges = [[56,57,"ledge"]]
	scene.elevation[57] = 5
	pc.at = 56
	track = {"path":[56],"jumps":[]}
	assert(Party.march_leg(scene,pc,57,rng,track) and track.path.size() > 2)
	return true
