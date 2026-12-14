extends SceneTree

const Main = preload("res://main.tscn")
const Store = preload("res://engine/store.gd")
var app = Main.instantiate()

func _initialize():
	var slot := "timeline_" + str(OS.get_process_id())
	app.args = PackedStringArray(["--offline","--creative","--slot="+slot])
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
	await loom_checkpoints(slot + "_weft")
	quit()

func loom_checkpoints(slot: String):
	await app.request("What do I see?","",-1,app.request_revision)
	assert(app.state.turn == 3)
	var old_owner := Store.checkpoint_owner(app.state,2)
	await app.request("/loom_history","",-1,app.request_revision)
	var candidates: Array = app.view.loom.branches
	var earlier: Dictionary = candidates.filter(func(row): return row.turn == 1)[0]
	await app.request("/loom_pick " + earlier.id,"",-1,app.request_revision)
	await app.request("Walk to tile 56","",56,app.request_revision)
	var restored_owner := Store.checkpoint_owner(app.state,1)
	assert(Store.previous(restored_owner,1).at == app.state.scene.relic)
	await app.request("/loom","",-1,app.request_revision)
	candidates = app.view.loom.branches
	var replay: Dictionary = candidates.filter(func(row): return row.kind == "replay")[0]
	await app.request("/loom_pick " + replay.id,"",-1,app.request_revision)
	assert(Store.checkpoint_owner(app.state,1) == restored_owner)
	assert(Store.previous(Store.checkpoint_owner(app.store.read(),1),1).at == app.state.scene.relic)
	await app.request("What do I see?","",-1,app.request_revision)
	assert(app.state.turn == 3)
	var new_owner := Store.checkpoint_owner(app.state,2)
	assert(old_owner != new_owner and Store.previous(old_owner,2).at == app.state.scene.gate)
	assert(Store.previous(new_owner,2).at == 56)
	await app.request("/loom_history","",-1,app.request_revision)
	candidates = app.view.loom.branches
	var old: Dictionary = candidates.filter(func(row): return row.turn == 3)[0]
	await app.request("/loom_pick " + old.id,"",-1,app.request_revision)
	assert(Store.checkpoint_owner(app.state,2) == old_owner)
	assert("Continuing" in app.fork_campaign(slot + " 2") and app.state.at == app.state.scene.gate)
	for path in [app.store.path,Store.checkpoint_path(old_owner,2),Store.checkpoint_path(restored_owner,1),Store.checkpoint_path(new_owner,2)]:
		DirAccess.remove_absolute(path)
	print("PASS Creative forks use the restored Loom outcome's checkpoint")
