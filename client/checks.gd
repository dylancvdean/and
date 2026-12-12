extends SceneTree

const Reach = preload("res://game/reach.gd")
const View = preload("res://client/view.gd")
const Party = preload("res://game/party.gd")
const World = preload("res://game/world.gd")
var view := View.new()
var emitted := []
var searches := []

func _initialize():
	root.add_child(view)
	view.audio.enabled = false
	view.command.connect(func(op,target,tile,revision): emitted.append([op,target,tile,revision]))
	view.browse.connect(func(before,query): searches.append([before,query]))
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

func click(cell: int):
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = view.pos(cell)
	view._unhandled_input(event)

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
	data.can_fork = true
	data.can_recruit = true
	data.world = World.public_view(s)
	data.rapport = 2
	data.props = [{"at":18,"label":"Lantern","id":"lamp","asset":"res://content/lamp.svg","lit":true},
		{"at":42,"label":"Signal mast","id":"courier_court","asset":"","lit":false}]
	data.survey = {"objective":"Listen at the signal mast in The Salt Steps."}
	view.refresh(data,[],"")
	await render("start")
	assert(view.path_to(42).back()==42 and view.path_to(41).is_empty())
	assert(view.ops.get_child_count() == 8)
	view.ops.get_child(0).pressed.emit()
	assert(emitted.back()[0]=="/op explore")
	view.refresh(data,[],"")
	view.toggle_panel("History")
	assert(view.history.visible and searches.back() == [-1,""])
	view.history.find("ferry")
	assert(searches.back() == [-1,"ferry"])
	view.history.receive({"query":"ferry","before":-1,"next":-1,"rows":[{"turn":0,"text":Reach.OPENING,"checkpoint":true}],"error":""})
	assert(view.history.book.get_parsed_text().contains(Reach.OPENING))
	await render("history")
	view.history.slot.text = "split_ferry"
	view.history.turns.select(1)
	view.history.fork()
	assert(emitted.back()[0]=="/fork split_ferry 0")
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
	for site in ["quay","fen"]:
		data.world = {"id":site,"name":"Rushlight Quay" if site=="quay" else "Glass Fen","interior":false,
			"exits":{"archive":23,"court":62,"fen":32} if site=="quay" else {"quay":39},
			"destinations":{"quay":"Rushlight Quay","court":"The Salt Steps","archive":"The Bell Archive","fen":"Glass Fen"}}
		data.scene.name = data.world.name
		data.props = [{"at":42,"label":"Boat hire" if site=="quay" else "Reed raft","id":"courier_"+site,"asset":"","lit":false}]
		data.survey.objective = "Meet the pilot at Boat hire." if site=="quay" else "Guide Neri to safety from Glass Fen."
		view.refresh(data,[],"")
		view.hover = 42
		view.preview = view.path_to(42)
		await render(site)
	data.world = {"id":"archive","name":"The Bell Archive","interior":true,"exits":{"quay":16},"destinations":{"quay":"Rushlight Quay"}}
	data.props = [{"at":42,"label":"Map press","id":"courier_archive","asset":"","lit":false}]
	data.survey.objective = "Copy the chart in the Bell Archive."
	data.scene.name = data.world.name
	data.at = 16
	data.party.host.at = 16
	view.refresh(data,[],"")
	await render("archive")
	view.quick.pressed.emit()
	assert(emitted.back()[0]=="/travel quay")
	data.combat = {"name":"Ink revenant","at":20,"hp":8,"max_hp":15,"round":1,"remaining":6,"order":["host"],"index":0}
	data.current = "host"
	data.actions = ["guard","advance","rally","flee"]
	data.attack_range = 1
	data.distance = 4
	data.reachable = Party.reachable(data,"host")
	data.can_ai = false
	view.refresh(data,[],"")
	assert(view.in_range.has(19))
	assert(view.path_to(19) == [16,17,18,19])
	assert(view.path_to(21).is_empty())
	var count := emitted.size()
	click(20)
	assert(emitted.size() == count)
	view.hover = 19
	view.preview = view.path_to(19)
	await render("combat")
	assert(view.quick.disabled)
	click(19)
	assert(emitted.back()[2]==19)
	data.at = 19
	data.party.host.at = 19
	data.combat.remaining = 3
	data.distance = 1
	data.actions[1] = "attack"
	data.reachable = Party.reachable(data,"host")
	view.refresh(data,[],"")
	view.ops.get_child(1).pressed.emit()
	assert(emitted.back()[0] == "/op attack")
	print("PASS client panels, actions, routes and combat, history search and tactical movement")
	quit()
