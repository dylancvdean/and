extends SceneTree

const Reach = preload("res://game/reach.gd")
const View = preload("res://client/view.gd")
const Party = preload("res://game/party.gd")
const World = preload("res://game/world.gd")
var view := View.new()
var emitted := []

func _initialize():
	root.add_child(view)
	view.audio.enabled = false
	view.command.connect(func(op,target,tile,revision): emitted.append([op,target,tile,revision]))
	run.call_deferred()

func render(title):
	await process_frame
	await process_frame
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/tmp/and-client-" + title + ".png")

func press(label: String):
	for control in view.dashboard.find_children("*","Button",true,false):
		if control.text == label:
			control.pressed.emit()
			return
	assert(false,"Missing button " + label)

func run():
	var s := Reach.new_state(Reach.layout(Reach.SAMPLE),Reach.OPENING)
	s.party = {"host":Party.create("Rowan","Guardian",false),"p2":Party.create("Ivy","Mage",true)}
	s.combat = {}
	s.cleared = false
	await World.initialize(s,null)
	var data := Reach.public_view(s)
	data.party = s.party
	data.combat = {}
	data.current = ""
	data.actions = ["explore","challenge","short_rest","rest","equip","potion","inspect"]
	data.can_ai = true
	data.can_create = true
	data.can_recruit = true
	data.world = World.public_view(s)
	data.rapport = 2
	data.props = [{"at":35,"label":"Lantern","id":"lamp","asset":"res://content/lamp.svg","lit":true}]
	view.refresh(data,[],"")
	await render("start")
	assert(view.ops.get_child_count() == 8)
	view.ops.get_child(0).pressed.emit()
	assert(emitted.back()[0]=="/op explore")
	view.refresh(data,[],"")
	for panel in ["Party","Region","Voices"]:
		view.toggle_panel(panel)
		await render(panel)
		assert(view.dashboard.visible)
		view.toggle_panel(panel)
	for label in ["Create hero","Recruit AI"]:
		view.toggle_panel("Party")
		var field = view.dashboard.find_children("*","LineEdit",true,false)[0]
		field.text = "Lark"
		var role = view.dashboard.find_children("*","OptionButton",true,false)[0]
		role.select(1)
		press(label)
		assert(emitted.back()[0] == ("/create Mage Lark" if label == "Create hero" else "/recruit Mage Lark"))
		view.refresh(data,[],"")
	if view.audio.voices:
		view.toggle_panel("Voices")
		var profile = view.dashboard.find_children("*","OptionButton",true,false)[0]
		profile.select(7)
		press("Save profile")
		assert(emitted.back()[0] == "/voice profile8")
		view.refresh(data,[],"")
	data.world = {"id":"archive","name":"The Bell Archive","interior":true,"exits":{"quay":16},"destinations":{"quay":"Rushlight Quay"}}
	data.scene.name = data.world.name
	data.at = 16
	data.party.host.at = 16
	view.refresh(data,[],"")
	await render("archive")
	view.quick.pressed.emit()
	assert(emitted.back()[0]=="/travel quay")
	data.combat = {"name":"Ink revenant","at":20,"hp":8,"max_hp":15,"round":1}
	data.current = "host"
	data.actions = ["guard","attack","rally","flee"]
	data.can_ai = false
	view.refresh(data,[],"")
	await render("combat")
	assert(view.quick.disabled)
	view.ops.get_child(1).pressed.emit()
	assert(emitted.back()[0] == "/op attack")
	print("PASS client panels, actions, routes and combat")
	quit()
