extends SceneTree

const Reach = preload("res://game/reach.gd")
const View = preload("res://client/view.gd")
const Party = preload("res://game/party.gd")
const World = preload("res://game/world.gd")
const Residents = preload("res://game/residents.gd")
const Stories = preload("res://game/stories.gd")
const Landing = preload("res://client/landing.gd")
var view := View.new()
var emitted := []
var searches := []
var exits := 0

class NarrationLog extends "res://client/speech.gd":
	var lines := []
	func say(key: String, profile: String, line: String, interrupt := false):
		lines.append([key,profile,line])

func _initialize():
	root.add_child(view)
	view.audio.enabled = false
	view.command.connect(func(op,target,tile,revision): emitted.append([op,target,tile,revision]))
	view.browse.connect(func(before,query): searches.append([before,query]))
	view.leave_requested.connect(func(): exits += 1)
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

func shortcut(code: Key):
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	view._unhandled_input(event)

func click(cell: int):
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = view.pos(cell)
	view._unhandled_input(event)

func large_maps(source: Dictionary):
	var data := source.duplicate(true)
	data.actions = ["challenge","explore"]
	data.world = {"id":"court","name":"Camp","interior":false,"visits":1,
		"exits":{"quay":6},"destinations":{"quay":"Eastern Trail"}}
	data.survey = {"objective":"Search the wilds and meet the locals."}
	data.scene.rocks = [4,11,45,57,102,144]
	data.scene.shore = "wreck"
	data.props = []
	data.interactions = []
	data.journal = ["The trail breaks into a dozen winding paths."]
	data.npcs[0].name = "Veya"
	data.npcs[0].role = "Cartographer"
	var tiles := [29,36,67,111,135,155,205]
	for kind in ["cache","shrine","fire","tree","crystal","ruin","tent"]:
		var tile: int = tiles.pop_front()
		var prop := {"at":tile,"kind":kind,"label":kind.capitalize(),"asset":"","id":"site_"+kind,"lit":kind=="fire"}
		data.props.append(prop)
		data.interactions.append({"id":prop.id,"label":prop.label,"at":tile,"ops":["inspect"]})
	for index in Stories.TEMPLATES.size():
		data.story = Stories.TEMPLATES[index]
		data.scene.shape = index+1
		data.scene.name = Stories.CASTS[data.story.biome][0][0]
		view.refresh(data,[],"")
		await render(data.story.biome)
		assert(view.centers.size()>205 and not view.court and view.target_at(6) == "")
		for i in view.centers.size():
			assert(view.MAP_RECT.has_point(view.pos(i)))
			assert(view.hit_cell(view.pos(i)) == i)
		assert(view.labels.size() <= 3)
		var before := emitted.size()
		assert(view.nearby.get_child_count() == 3)
		view.nearby.get_child(0).pressed.emit()
		assert(view.context.visible and emitted.size() == before)
		view.context.hide()
		shortcut(KEY_X)
		assert(view.show_labels and view.tools.get_child(1).active)
		shortcut(KEY_X)
		assert(view.pick(29))
		view.context.hide()
		var start := view.pos(29)
		view.zoom_at(2.4,start)
		assert(view.pos(29).distance_to(start)<1 and view.hit_cell(start)==29)
		view.hover = 29
		view.preview = view.path_to(29)
		await render(data.story.biome+"-zoom")
		view.fit_map()
		assert(view.pos(29).distance_to(start)<1)
		view.toggle_panel("Region")
		await render(data.story.biome+"-region")
		view.toggle_panel("Region")

func run():
	model_tiers()
	var s := Reach.new_state(Reach.layout(Reach.SAMPLE),Reach.OPENING)
	s.party = {"host":Party.create("Rowan","Guardian",false),"p2":Party.create("Ivy","Mage",true)}
	s.combat = {}
	s.cleared = false
	s.bonds = {"host":2}
	Residents.initialize(s)
	assert(Residents.migrate_people(s))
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
	data.npcs = Residents.public_view(s,"host")
	data.rapport = 2
	data.props = [{"at":18,"label":"Lantern","id":"lamp","asset":"res://content/lamp.svg","lit":true},
		{"at":42,"label":"Signal mast","id":"courier_court","asset":"","lit":false}]
	data.survey = {"objective":"Listen at the signal mast in The Salt Steps."}
	view.refresh(data,[],"")
	await render("start")
	assert(not view.menu.disabled)
	view.menu.pressed.emit()
	assert(exits == 1)
	data.hosting = true
	view.menu.pressed.emit()
	assert(view.confirm_leave.visible and exits == 1)
	view.confirm_leave.hide()
	view.confirm_leave.confirmed.emit()
	assert(exits == 2)
	data.hosting = false
	var narrator := NarrationLog.new()
	narrator.enabled = true
	narrator.voices = [{}]
	narrator.last_turn = 0
	var npc = data.npcs[0]
	narrator.update({"turn":1,"party":data.party,"npcs":data.npcs,"journal":[npc.name+": Greetings."]})
	assert(narrator.lines == [[npc.name,npc.voice,"Greetings."]])
	assert(view.path_to(42).back()==42 and view.path_to(41).is_empty())
	assert(view.ops.get_child_count() == 8)
	assert(view.rail.get_child_count() == 2)
	view.rail.get_child(1).pressed.emit()
	assert(view.map_scale > view.fit_scale)
	view.fit_map()
	shortcut(KEY_ENTER)
	var before := emitted.size()
	shortcut(KEY_1)
	shortcut(KEY_P)
	assert(view.input.has_focus() and emitted.size() == before and not view.dashboard.visible)
	view.input.release_focus()
	shortcut(KEY_P)
	assert(view.dashboard.visible and view.ops.get_child(0).disabled)
	shortcut(KEY_P)
	assert(not view.dashboard.visible and not view.ops.get_child(0).disabled)
	view.filter_log("Table")
	assert(not view.journal.get_parsed_text().contains(Reach.OPENING))
	view.filter_log("All")
	assert(view.journal.get_parsed_text().contains(Reach.OPENING))
	shortcut(KEY_1)
	shortcut(KEY_2)
	assert(emitted.size() == before+1)
	assert(emitted.back()[0]=="/op explore")
	assert(view.menu.disabled)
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
	view.quick.pressed.emit()
	assert(emitted.back()[2] == npc.at)
	data.at = npc.at
	data.party.host.at = npc.at
	view.refresh(data,[],"")
	view.quick.pressed.emit()
	assert(emitted.back()[0] == "/talk keeper")
	view.refresh(data,[],"")
	view.send("Have you met Neri?")
	assert(emitted.back()[0] == "Have you met Neri?")
	data.at = 56
	data.party.host.at = 56
	for site in ["quay","fen"]:
		s.world.id = site
		data.npcs = Residents.public_view(s,"host")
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
	s.world.id = "archive"
	data.npcs = Residents.public_view(s,"host")
	data.at = 16
	data.party.host.at = 16
	view.refresh(data,[],"")
	await render("archive")
	view.quick.pressed.emit()
	assert(emitted.back()[0]=="/travel quay")
	data.combat = {"name":"Ink revenant","at":20,"hp":8,"max_hp":15,"round":1,"remaining":6,"order":["host"],"index":0}
	data.combat.id = "@foe"
	data.combat.other = {"id":"@echo","name":"Ink echo","at":26,"hp":4,"max_hp":6}
	data.foes = Party.foes(data)
	data.focus = Party.focus(data)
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
	assert(not view.quick.disabled)
	assert(view.path_to(26).is_empty())
	assert(view.initiative.get_child_count() == 3)
	view.initiative.get_child(2).pressed.emit()
	assert(emitted.back()[0] == "/target @echo")
	view.refresh(data,[],"")
	click(26)
	assert(emitted.back()[0] == "/target @echo")
	view.refresh(data,[],"")
	view.quick.pressed.emit()
	assert(emitted.back()[0] == "/target @echo")
	view.refresh(data,[],"")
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
	data.combat = {}
	data.current = ""
	data.foes = []
	data.reachable = []
	await large_maps(data)
	print("PASS client panels, actions, routes, history search, tactical movement, NPC speech, foe targeting and leave confirmation")
	quit()

func model_tiers():
	var landing := Landing.new()
	root.add_child(landing)
	var rows := [
		{"id":"small","title":"Small","base":"Gemma Base","rules":"Qwen IT","fit":"tight","download":100,"need":6*1073741824,"available":7*1073741824},
		{"id":"big","title":"Big","base":"Gemma Base 31B","rules":"Qwen4 IT","fit":"too big","download":200,"need":12*1073741824,"available":7*1073741824},
	]
	var data := {"tiers":rows,"recommended":"small","active":"","stage":"idle","preference":""}
	landing.model_response(HTTPRequest.RESULT_SUCCESS,200,PackedStringArray(),JSON.stringify(data).to_utf8_buffer())
	assert(landing.page == "models")
	var panel = landing.model_panel
	assert(panel.options.get_item_text(0).contains("Recommended") and panel.summary.text.contains("Warning: tight"))
	var choices := []
	panel.selected.connect(func(id,confirmed): choices.append([id,confirmed]))
	panel.options.select(1)
	panel.describe()
	assert(panel.summary.text.contains("12.0 GiB needed / 7.0 GiB available"))
	panel.choose()
	assert(choices.is_empty() and panel.dialog.visible)
	panel.dialog.confirmed.emit()
	panel.dialog.hide()
	assert(choices == [["big",true]])
	data.stage = "downloading"
	data.received = 25
	data.total = 50
	panel.configure(data)
	assert(panel.apply.disabled and panel.progress.visible and panel.progress.value == 50.0)
	data.merge({"stage":"ready","active":"small","preference":"small","loom":0},true)
	landing.model_response(HTTPRequest.RESULT_SUCCESS,200,PackedStringArray(),JSON.stringify(data).to_utf8_buffer())
	assert(landing.live)
	OS.set_environment("AND_MODEL_CONTROL","http://127.0.0.1:1/tiers")
	panel.closed.emit()
	assert(landing.page == "home")
	for button in landing.fields.find_children("*","Button",true,false):
		if button.text == "Local Models":
			button.pressed.emit()
			break
	assert(landing.page == "models" and landing.model_panel.apply.text == "Active")
	OS.unset_environment("AND_MODEL_CONTROL")
	OS.unset_environment("AND_LOOM_BRANCHES")
	landing.queue_free()
	var returning := Landing.new()
	root.add_child(returning)
	data.merge({"stage":"confirmation","active":"","preference":"big","tier":"big","message":"12.0 GiB needed / 7.0 GiB available. Confirm here or choose another preset."},true)
	returning.model_response(HTTPRequest.RESULT_SUCCESS,200,PackedStringArray(),JSON.stringify(data).to_utf8_buffer())
	assert(returning.page == "models" and not returning.live)
	assert(returning.model_panel.options.get_selected_items() == PackedInt32Array([1]))
	assert(returning.model_panel.status.text.contains("Confirm here"))
	returning.model_panel.choose()
	assert(returning.model_panel.dialog.visible)
	returning.queue_free()
	OS.unset_environment("AND_LOOM_BRANCHES")
	print("PASS model setup recommendations, warnings, confirmation, progress and Home reopening")
