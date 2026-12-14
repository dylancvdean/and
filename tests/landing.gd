extends SceneTree

const Main = preload("res://main.tscn")
const Store = preload("res://engine/store.gd")
var app = Main.instantiate()
var slot := "landing_" + str(OS.get_process_id())

func _initialize():
	app.args = PackedStringArray(["--menu"])
	root.add_child(app)
	run.call_deferred()

func capture(title: String):
	await process_frame
	await process_frame
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/tmp/reach-" + title + ".png")

func run():
	await capture("home")
	assert(app.menu.page == "home" and app.state.is_empty())
	assert(not app.menu.live and not app.menu.allow_offline)
	app.menu.open("new")
	assert(not app.menu.controls.has("mode"))
	assert(app.menu.controls.go.disabled)
	app.menu.start()
	assert(app.menu.warning.text and app.menu.page == "new" and app.state.is_empty())
	app.menu.open("resume")
	assert(app.menu.controls.go.disabled)
	app.menu.open("join")
	assert(not app.menu.controls.go.disabled)
	app.menu.controls.port.text = "0"
	app.menu.start()
	assert(app.menu.warning.text)
	app.offline_allowed = true
	app.menu.allow_offline = true
	app.menu.open("new")
	var fields = app.menu.controls
	fields.slot.text = "../other"
	app.menu.start()
	assert(app.menu.warning.text)
	fields.slot.text = slot
	fields.hero.text = "Petra"
	fields.role.select(1)
	fields.pack.select(1)
	app.menu.editor.select(1)
	fields.difficulty.select(2)
	fields.table.select(1)
	app.menu.warning.text = ""
	await capture("create")
	app.menu.start()
	await capture("voyage")
	assert(not app.menu and app.state.party.host.name == "Petra")
	assert(app.state.party.host.role == "Mage" and app.state.difficulty == "perilous")
	assert(app.state.has("pack") and app.can_fork())
	app.view.walk(app.state.scene.keeper)
	await app.view.settled
	app.view.send("/talk keeper")
	assert(app.state.turn == 2 and app.view.snapshot.npcs[0].met)
	app.view.send("Thanks for your help")
	assert(app.view.snapshot.npcs[0].rapport == 1)
	await capture("conversation")
	app.view.leave_requested.emit()
	await process_frame
	assert(app.menu and app.state.is_empty())
	app.menu.open("new")
	app.menu.controls.slot.text = slot
	app.menu.start()
	assert("new save" in app.menu.warning.text)
	app.menu.open("resume")
	var selected := -1
	for i in app.menu.saves.size():
		if app.menu.saves[i].slot == slot:
			selected = i
	assert(selected >= 0)
	app.menu.controls.save.select(selected)
	app.menu.describe(selected)
	await capture("resume")
	app.menu.start()
	await process_frame
	assert(app.state.turn == 3 and app.view.snapshot.npcs[0].rapport == 1)
	assert(not app.can_fork())
	for turn in 3:
		DirAccess.remove_absolute(Store.checkpoint_path(app.state.timeline,turn))
	DirAccess.remove_absolute(Store.new(slot).path)
	print("PASS landing, new character, slot protection, conversation, leave, resume")
	quit()
