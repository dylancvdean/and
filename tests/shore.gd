extends SceneTree

const Main = preload("res://main.tscn")
const Grid = preload("res://game/board.gd")
const Store = preload("res://engine/store.gd")
const Campaign = preload("res://game/expedition.gd")
var app = Main.instantiate()

class SalvageModel:
	func structured(prompt):
		if prompt.begins_with("Check a draft of DM narration"):
			return {"grounded":true}
		if "salvage_wreck" in prompt:
			return {"op":"salvage_wreck"}
		return {"verdict":"accept"}

	func generate(_chat,_prompt):
		return "Salt flakes off the rope."

func _initialize():
	app.args = PackedStringArray(["--offline","--slot=shore_" + str(OS.get_process_id())])
	root.add_child(app)
	run.call_deferred()

func capture(title: String):
	await process_frame
	await process_frame
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/tmp/shore-" + title + ".png")

func click(at: Vector2):
	var down := InputEventMouseButton.new()
	down.pressed = true
	down.position = at
	down.button_index = MOUSE_BUTTON_RIGHT
	app.view._unhandled_input(down)
	var up := InputEventMouseButton.new()
	up.pressed = false
	up.position = at
	up.button_index = MOUSE_BUTTON_RIGHT
	app.view._unhandled_input(up)

func run():
	var v = app.view
	var s = app.state
	assert(s.scene.shore == "wreck")
	print("Board cells ",Grid.count(s.scene))
	assert(Grid.count(s.scene) > 100)
	for tile in Grid.count(s.scene):
		assert(v.hit_cell(v.pos(tile)) == tile)
		for adjacent in Grid.geometry(s.scene).edges[tile]:
			assert(tile in Grid.geometry(s.scene).edges[adjacent])
			assert(Grid.path(s.scene.merged({"rocks":[]},true),tile,adjacent) == [tile,adjacent])
	assert(Grid.geometry(s.scene).edges[27].size() == 6)
	assert(not Grid.route(56,64,[]))
	await capture("start")
	click(v.pos(s.scene.relic))
	assert(v.context.visible)
	await capture("pick")
	var buttons = v.context.find_children("*","Button",true,false)
	assert(buttons[0].text == "Take pearl" and buttons[1].text == "Inspect")
	buttons[1].pressed.emit()
	assert(v.waiting and v.snapshot.turn == 0 and app.state.turn == 1)
	await v.settled
	assert(app.state.at == s.scene.relic and not app.state.inventory and not app.state.open)
	assert("groove" in app.state.journal.back())
	v.send("inspect the pearl")
	assert(not app.state.inventory)
	var take = await app.game.turn(app.state,"host","pick up the pearl","",-1)
	assert(take.state.inventory == ["pearl"])
	var opened = await app.game.turn(take.state,"host","use the pearl on the gate","",-1)
	assert(opened.state.open and not opened.state.inventory)
	assert(not await app.game.turn(app.state,"host","/use winch rig","",-1))
	assert(not await app.game.turn(app.state,"host","/use wreck open","",-1))
	var live := Campaign.new(SalvageModel.new())
	var salvaged := await live.turn(s,"host","Untie the line on that broken boat.","",-1)
	assert(salvaged.state.scene.shore == "carried" and "Salt flakes" in salvaged.state.journal.back())
	assert(s.scene.shore == "wreck")
	var wreck = Campaign.Objects.shoreline(s.scene)[0].at
	await capture("inspect")
	click(v.pos(wreck))
	assert(v.context.visible)
	v.context.find_children("*","Button",true,false)[0].pressed.emit()
	var saved = app.store.read()
	assert(Campaign.valid(saved) and saved.at == wreck and saved.scene.shore == "carried")
	assert(not await app.game.turn(saved,"host","/use wreck salvage","",-1))
	assert(v.waiting and v.snapshot.scene.shore == "wreck" and not v.snapshot.shared)
	await v.settled
	assert(v.snapshot.shared[0].name == "Tarred rope")
	v.toggle_panel("Party")
	var rig = v.dashboard.find_children("*","Button",true,false).filter(func(b): return b.text == "Rig tide winch")
	assert(rig.size() == 1)
	rig[0].pressed.emit()
	assert(app.state.open and not v.snapshot.open and v.snapshot.scene.shore == "carried")
	await v.settled
	assert(app.state.open and app.view.snapshot.shared.is_empty())
	var both = await app.game.turn(saved,"host","take pearl","",-1)
	var keep = await app.game.turn(both.state,"host","/use winch rig","",-1)
	assert(keep.state.inventory == ["pearl"] and Campaign.valid(keep.state))
	var carrying: Dictionary = await app.game.turn(keep.state,"host","walk","",keep.state.scene.gate)
	var left_pearl: Dictionary = await app.game.turn(carrying.state,"host","/travel quay","",-1)
	var projected := Campaign.snapshot(left_pearl.state,"host")
	assert(projected.inventory.is_empty() and projected.shared[0].name == "Tide pearl (stored at %s)" % keep.state.scene.name)
	assert(projected.shared[0].command.is_empty() and left_pearl.state.world.places.court.away.inventory == ["pearl"])
	var result = await app.game.turn(saved,"host","use rope on winch","",-1)
	assert(result.state.open and result.state.scene.shore == "rigged")
	assert(result.path.front() == wreck and result.path.back() == result.state.at)
	assert(Campaign.valid(result.state))
	v.refresh(Campaign.snapshot(result.state,"host"),[],"")
	await capture("open")
	var game = app.game
	var gate = await game.turn(result.state,"host","walk","",s.scene.gate)
	var quay = await game.turn(gate.state,"host","/travel quay","",-1)
	var back = await game.turn(quay.state,"host","/travel court","",-1)
	assert(Campaign.valid(back.state) and back.state.scene.shore == "rigged")
	var pack = Campaign.authored("res://content/harbor.xml")
	assert(await game.initialize(pack,false,"standard"))
	assert(Grid.path(pack.scene,27,36) == [27,35,36])
	var lamp = await game.turn(pack,"host","light the lamp","",-1)
	assert(lamp.state.pack.entities.beacon.properties.lit == "yes")
	assert(not await game.turn(lamp.state,"host","/use pack_beacon light","",-1))
	var dim = await game.turn(lamp.state,"host","dim the lamp","",-1)
	assert(dim.state.pack.entities.beacon.properties.lit == "no")
	DirAccess.remove_absolute(app.store.path)
	print("PASS hex geometry, contextual pickup, inspection, rope, winch, XML lamp and returning")
	quit()
