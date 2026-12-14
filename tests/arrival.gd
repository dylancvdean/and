extends SceneTree

const Main = preload("res://main.tscn")
const Campaign = preload("res://game/expedition.gd")
var app = Main.instantiate()

func _initialize():
	app.args = PackedStringArray(["--offline","--slot=arrival_" + str(OS.get_process_id())])
	root.add_child(app)
	run.call_deferred()

func capture(name: String):
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/tmp/arrival-" + name + ".png")

func run():
	var v = app.view
	var before: Dictionary = app.state
	var pearl: int = before.scene.relic
	assert(v.pick(pearl))
	v.context.find_children("*","Button",true,false)[0].pressed.emit()
	assert(app.store.read().inventory == ["pearl"])
	assert(v.waiting and v.tween and v.mover == "host")
	v.tween.pause()
	v.tween.custom_step(0.33)
	assert(v.pawn != v.pos(before.at) and v.pawn != v.pos(pearl))
	assert(v.target_at(pearl) == "relic" and v.snapshot.shared.is_empty())
	assert(v.audio.last_turn == 0 and not "lift" in v.journal.get_parsed_text())
	v.send("open gate")
	assert(app.state.turn == 1)
	await capture("walking")
	v.tween.play()
	await v.settled
	assert(not v.waiting and v.pawn == v.pos(pearl) and not v.target_at(pearl))
	assert(v.audio.last_turn == 1 and "lift" in v.journal.get_parsed_text())
	assert(v.snapshot.shared[0].name == "Tide pearl")
	await capture("taken")

	# An observer receives a second turn during the first walk.
	var first := before.duplicate(true)
	first.party.p2 = Campaign.Party.create("Uma","Mage",false)
	var take = await app.game.turn(first,"host","/use pearl take","",-1)
	var unlock = await app.game.turn(take.state,"host","/use gate open","",-1)
	v.actor = "p2"
	v.refresh(Campaign.snapshot(first,"p2"),[],"")
	for result in [take,unlock]:
		var data := Campaign.snapshot(result.state,"p2")
		data.mover = "host"
		v.refresh(data,result.path,"")
	assert(v.mover == "host" and v.target_at(pearl) == "relic")
	await v.tween.finished
	assert(v.waiting and v.snapshot.turn == 1 and not v.snapshot.open)
	assert(v.snapshot.inventory == ["pearl"])
	await v.settled
	assert(v.snapshot.open and v.snapshot.turn == 2 and v.snapshot.at == first.party.p2.at)

	# Interacting at the current tile has no travel phase.
	var local = await app.game.turn(first,"host","walk","",pearl)
	v.actor = "host"
	v.refresh(Campaign.snapshot(local.state,"host"),[],"")
	var pickup = await app.game.turn(local.state,"host","/use pearl take","",-1)
	v.refresh(Campaign.snapshot(pickup.state,"host"),pickup.path,"")
	assert(not v.tween and not v.waiting and v.snapshot.inventory == ["pearl"])
	DirAccess.remove_absolute(app.store.path)
	print("PASS pickup timing, journal, speech, input, queued spectator movement and stationary actions")
	quit()
