extends SceneTree

const Main = preload("res://main.tscn")
const Store = preload("res://engine/store.gd")
var app = Main.instantiate()

func _initialize():
	var slot := "timeline_" + str(OS.get_process_id())
	app.args = PackedStringArray(["--creative","--slot="+slot])
	root.add_child(app)
	run.call_deferred(slot)

func run(slot):
	var original = app.store
	var id = app.state.timeline
	var view = app.view
	assert(view.snapshot.can_fork)
	view.walk(app.state.scene.relic)
	await view.settled
	view.send("take pearl")
	assert(app.state.turn == 2 and app.state.inventory == ["pearl"])
	var panel = view.history
	view.toggle_panel("History")
	assert(panel.visible and panel.turns.item_count == 3)
	panel.find("lift")
	assert("lift" in panel.book.get_parsed_text() and "wet flagstones" not in panel.book.get_parsed_text())
	panel.find("")
	if "--capture" in OS.get_cmdline_user_args():
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/tmp/and-timeline.png")
	panel.turns.select(1)
	assert(panel.turns.get_selected_id() == 1)
	var branch: String = slot + "_fork"
	panel.slot.text = branch
	var legacy = Store.previous(id,1)
	legacy.erase("residents")
	legacy.erase("posts")
	legacy.erase("factions")
	legacy.erase("chronicle")
	assert(Store.checkpoint(legacy))
	panel.fork()
	assert(app.state.residents.size() == 4)
	assert(app.state.turn == 1 and app.state.inventory.is_empty())
	assert(app.state.timeline != id and app.state.origin.slot == slot)
	assert(app.state.at == app.state.scene.relic)
	assert(original.read().inventory == ["pearl"])
	view.walk(app.state.scene.gate)
	await view.settled
	assert(app.state.turn == 2 and app.state.at == app.state.scene.gate)
	assert(original.read().at == app.state.scene.relic)
	assert("exists" in app.fork_campaign(slot))
	assert("unavailable" in app.fork_campaign("nowhere 200000"))
	assert(Store.previous(id,-1) == null)
	for path in [original.path,app.store.path,Store.checkpoint_path(id,0),Store.checkpoint_path(id,1),Store.checkpoint_path(app.state.timeline,1)]:
		DirAccess.remove_absolute(path)
	print("PASS history search, checkpoint selection and independent branch")
	quit()
