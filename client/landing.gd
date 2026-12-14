extends Control

signal launch(options: PackedStringArray)
const Composer = preload("res://client/composer.gd")
var editor: Composer
const Dashboard = preload("res://client/dashboard.gd")
const Store = preload("res://engine/store.gd")
const ModelSetup = preload("res://client/model_setup.gd")
const CREAM = Color("efe4cb")
const MINT = Color("b69c74")
const GOLD = Color("d8a95a")
const MUTED = Color("a6957c")
const LEFT = 56
var serif := Dashboard.serif_font()
var live := false
var allow_offline := false
var page := "home"
var fields := Control.new()
var warning: Label
var controls := {}
var saves := []
var model_status := {}
var model_request: HTTPRequest
var model_panel: ModelSetup
var offer_setup := true
var model_pending := false

func _ready():
	size = Vector2(1280,800)
	fields.size = size
	add_child(fields)
	open("home")
	if OS.has_environment("AND_MODEL_CONTROL"):
		model_request = HTTPRequest.new()
		model_request.timeout = 3
		model_request.body_size_limit = 128 * 1024
		add_child(model_request)
		model_request.request_completed.connect(model_response)
		var poll := Timer.new()
		poll.wait_time = 0.5
		poll.timeout.connect(fetch_models)
		add_child(poll)
		poll.start()
		fetch_models()

func fetch_models(tier := "", confirmed := false):
	if not model_request:
		return
	if model_pending:
		if tier:
			model_request.cancel_request()
		else:
			return
	var headers := PackedStringArray(["Authorization: " + OS.get_environment("AND_MODEL_TOKEN"),"Content-Type: application/json"])
	model_pending = model_request.request(OS.get_environment("AND_MODEL_CONTROL"),headers,HTTPClient.METHOD_POST if tier else HTTPClient.METHOD_GET,
		JSON.stringify({"tier":tier,"confirm":confirmed}) if tier else "") == OK

func model_response(result: int, code: int, _headers: PackedStringArray, bytes: PackedByteArray):
	model_pending = false
	var data = JSON.parse_string(bytes.get_string_from_utf8())
	if result != HTTPRequest.RESULT_SUCCESS or not data is Dictionary:
		if page == "models":
			model_panel.status.text = "Local model manager unavailable. Restart the launcher."
		return
	if code not in [200,202]:
		if page == "models":
			model_panel.status.text = data.get("message","Could not apply model tier.")
		return
	model_status = data
	var ready: bool = not str(data.get("active","")).is_empty() and data.get("stage") not in ["downloading","loading"]
	live = ready
	sync_model_ui()
	OS.set_environment("AND_LOOM_BRANCHES",str(data.get("loom",0)))
	if offer_setup and page == "home":
		offer_setup = false
		var has_model: bool = ready or bool(data.get("has_cached_model", false)) or not str(data.get("preference", "")).is_empty() or str(data.get("stage", "")) in ["downloading", "loading", "ready"]
		if (not has_model) or data.get("stage") == "confirmation":
			open("models")
	if page == "models":
		model_panel.configure(data)

func can_host() -> bool:
	return live or allow_offline

func model_summary() -> String:
	if live:
		return "Living Dungeon Master   ·   Dual-Model Engine"
	if OS.has_environment("AND_MODEL_CONTROL"):
		var msg := str(model_status.get("message",""))
		return msg if msg else "Local Models Required   ·   Open Local Models to set up"
	return "Models Required   ·   Launch with ./play.sh or --live"

func model_block_reason() -> String:
	if OS.has_environment("AND_MODEL_CONTROL"):
		if model_status.get("stage","") in ["downloading","loading"]:
			var msg := str(model_status.get("message","Preparing local models"))
			return msg + ". Wait for models to finish loading."
		return "Select and activate a model in Home → Local Models to start."
	return "A model is required to play. Launch with ./play.sh or --live."

func sync_model_ui():
	if page == "home" and controls.has("foot"):
		controls.foot.text = model_summary()
		controls.foot.add_theme_color_override("font_color",MINT if live else GOLD)
	if page in ["new","resume"]:
		if controls.has("model_note"):
			controls.model_note.text = "Dual-model engine ready. Only the host runs inference." if live else model_block_reason()
			controls.model_note.add_theme_color_override("font_color",MINT if live else GOLD)
		if controls.has("go"):
			if page == "resume":
				controls.go.disabled = saves.is_empty() or not can_host()
			else:
				controls.go.disabled = not can_host() or (editor != null and editor.drafting)
		if page == "new" and editor != null:
			editor.set_live(live)

func place(widget: Control, x, y, w, h, font := 17) -> Control:
	fields.add_child(widget)
	widget.position = Vector2(x,y)
	widget.size = Vector2(w,h)
	widget.add_theme_font_size_override("font_size",font)
	widget.add_theme_color_override("font_color",CREAM)
	return widget

func label(value: String, y, font := 16, tint := MUTED, x := LEFT, width := 444) -> Label:
	var item := Label.new()
	place(item,x,y,width,31,font)
	item.text = value
	item.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	item.add_theme_color_override("font_color",tint)
	return item

func button(title: String, x, y, width, callback, primary := false) -> Button:
	var control := Button.new()
	place(control,x,y,width,50,17)
	control.text = title
	if primary:
		Dashboard.crimson(control)
	else:
		Dashboard.skin(control)
	control.add_theme_font_override("font",serif)
	control.add_theme_font_size_override("font_size",18)
	control.pressed.connect(callback)
	return control

func input(key: String, value: String, x, y, width, limit := 40):
	var field := LineEdit.new()
	place(field,x,y,width,44)
	field.max_length = limit
	field.text = value
	field.add_theme_stylebox_override("normal",Dashboard.style(Color("15100c"),10,Color("6e5435")))
	controls[key] = field
	return field

func choice(key: String, entries: Array, x, y, width) -> OptionButton:
	var field := OptionButton.new()
	place(field,x,y,width,44)
	field.add_theme_stylebox_override("normal",Dashboard.style(Color("15100c"),10,Color("6e5435")))
	for item in entries:
		field.add_item(item)
	field.clip_text = true
	controls[key] = field
	return field

func open(which: String):
	for child in fields.get_children():
		fields.remove_child(child)
		child.queue_free()
	controls.clear()
	page = which
	queue_redraw()
	if page == "models":
		model_panel = ModelSetup.new()
		fields.add_child(model_panel)
		model_panel.position = Vector2(56,65)
		model_panel.size = Vector2(752,670)
		model_panel.selected.connect(fetch_models)
		model_panel.closed.connect(open.bind("home"))
		model_panel.configure(model_status)
		return
	var kicker := label("F O L I O   O F   F A T E   ·   5 E   T A B L E T O P",50,12,GOLD)
	kicker.add_theme_font_override("font",serif)
	if page == "home":
		var h1 := label("Chronicles",118,58,CREAM)
		h1.size.y = 76
		h1.add_theme_font_override("font",serif)
		var h2 := label("of the Realm",186,58,GOLD)
		h2.size.y = 76
		h2.add_theme_font_override("font",serif)
		var sub := label("Gather your company. Steel, torch, and fate await.",286,18,MUTED)
		sub.add_theme_font_override("font",serif)
		button("New Campaign",LEFT,382,436,open.bind("new"),true)
		button("Resume Chronicle",LEFT,448,436,open.bind("resume"))
		button("Join a Table",LEFT,514,436,open.bind("join"))
		button("Depart",LEFT,580,436,get_tree().quit)
		if OS.has_environment("AND_MODEL_CONTROL"):
			button("Local Models",LEFT,646,436,open.bind("models"))
		var foot := label(model_summary(),722,14,MINT if live else GOLD)
		foot.add_theme_font_override("font",serif)
		controls.foot = foot
		return
	warning = label("",643,15,GOLD)
	warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	warning.size.y = 52
	var title = {"new":"New Campaign","resume":"Resume Chronicle","join":"Join a Table","loading":"Kindling the Lanterns…"}[which]
	var heading := label(title,102,38,CREAM)
	heading.size.y = 52
	heading.add_theme_font_override("font",serif)
	if which == "loading":
		label("Preparing the table. Your host will handle the world.",188)
		return
	button("Back",LEFT,696,116,open.bind("home"))
	var go := button({"new":"Begin journey","resume":"Resume","join":"Connect"}[which],184,696,308,start,true)
	controls.go = go
	if which == "join":
		label("Host address",182)
		label("UDP port",182,16,MUTED,378)
		input("address","127.0.0.1",LEFT,219,308,128)
		input("port","7134",378,219,114,5)
		label("Player profile",290)
		input("profile","default",LEFT,327,436)
		label("Reuse the same profile to reclaim your character.",389,15)
		label("Use a trusted network. Traffic is unencrypted.",422,15,GOLD)
		return
	var settings_start := 0
	if which == "new":
		label("Save name",174)
		input("slot",fresh_slot(),LEFT,208,436)
		settings_start = fields.get_child_count()
		label("Character",266)
		label("Class",266,16,MUTED,302)
		input("hero","Rowan",LEFT,300,234,32)
		choice("role",Composer.Party.ROLES,302,300,190)
		label("Campaign",358)
		label("Difficulty",358,16,MUTED,302)
		var templates := Composer.CLASSICS + Composer.Stories.TEMPLATES
		var selector := choice("pack",templates.map(func(row): return row.title) + ["Start from scratch"],LEFT,392,234)
		selector.select(2)
		choice("difficulty",["Standard","Story","Perilous"],302,392,190)
	else:
		saves = catalogue()
		label("Campaign   /   Most recent first",178)
		var slots := choice("save",saves.map(func(item): return item.slot),LEFT,215,436)
		controls.site = label("",291,22,CREAM)
		controls.details = label("",335)
		controls.parent = label("",376,15,MINT)
		if saves.is_empty():
			go.disabled = true
			controls.site.text = "No saved campaigns yet"
		else:
			slots.item_selected.connect(describe)
			describe(0)
	label("Table",454)
	choice("table",["Single player","Creative Mode","Host on LAN   ·   UDP 7134"],LEFT,488,436)
	var model_note := label("",563,15,MINT if live else GOLD)
	model_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	model_note.size.y = 56
	controls.model_note = model_note
	if which == "new":
		editor = Composer.new()
		for widget in fields.get_children().slice(settings_start):
			if widget not in [controls.hero,controls.role]:
				editor.settings.append(widget)
		fields.add_child(editor)
		editor.build(controls,live)
	sync_model_ui()
	queue_redraw()

func fresh_slot() -> String:
	var index := 1
	while FileAccess.file_exists("user://journey_%d.json" % index):
		index += 1
	return "journey_%d" % index

func catalogue() -> Array:
	var items := []
	for file in DirAccess.get_files_at("user://"):
		if file.get_extension() != "json" or not file.get_basename().is_valid_identifier():
			continue
		var path := "user://" + file
		var parser := JSON.new()
		if parser.parse(FileAccess.get_file_as_string(path)) != OK:
			continue
		var s = parser.data
		if not s is Dictionary or not s.get("scene") is Dictionary or not s.get("journal") is Array:
			continue
		if not s.scene.get("name") is String or not s.get("turn") is float:
			continue
		var origin = s.get("origin",{})
		var parent := ""
		if origin is Dictionary and origin.get("slot") is String:
			parent = "From %s   ·   Turn %s" % [origin.slot,str(origin.get("turn","?"))]
		var location: String = s.scene.name
		if s.get("story") is Dictionary and s.story.get("title") is String:
			location = s.story.title + "  ·  " + location
		items.append({"slot":file.get_basename(),"site":location,"turn":int(s.turn),
			"date":FileAccess.get_modified_time(path),"difficulty":str(s.get("difficulty","standard")),
			"parent":parent,"combat":s.get("combat",{}) is Dictionary and not s.get("combat",{}).is_empty()})
	items.sort_custom(func(a,b): return a.date > b.date)
	return items

func describe(index: int):
	var save = saves[index]
	controls.site.text = save.site
	controls.details.text = "Turn %d   ·   %s   ·   %s" % [save.turn,save.difficulty.capitalize(),"In combat" if save.combat else "Exploring"]
	controls.parent.text = save.parent

func start():
	var options := PackedStringArray()
	if page == "join":
		var address: String = controls.address.text.strip_edges()
		var port: String = controls.port.text
		var profile: String = controls.profile.text.strip_edges()
		if address.is_empty() or " " in address or profile.is_empty() or not port.is_valid_int() or int(port) < 1 or int(port) > 65535:
			warning.text = "Enter an address, a port from 1 to 65535 and a profile."
			return
		options.append_array(["--join="+address,"--port="+port,"--profile="+profile])
	else:
		if not can_host():
			warning.text = model_block_reason()
			return
		if page == "new":
			var slot: String = controls.slot.text.strip_edges()
			var hero: String = controls.hero.text.strip_edges()
			if not slot.is_valid_identifier():
				warning.text = "Start with a letter. Use letters, digits and underscores."
				return
			if FileAccess.file_exists(Store.new(slot).path):
				warning.text = "Choose a new save name or resume that campaign."
				return
			options.append_array(["--new","--slot="+slot,"--hero="+hero,"--role="+controls.role.text,"--difficulty="+controls.difficulty.text.to_lower()])
			if editor.drafting:
				return
			var group := editor.lineup()
			if not group:
				editor.tabs(true)
				warning.text = editor.problem
				return
			options.append("--lineup="+JSON.stringify(group))
			options.append("--preset-config="+JSON.stringify(editor.preset_config()))
			if editor.classic():
				if controls.pack.selected == 1:
					options.append("--pack=res://content/harbor.xml")
			else:
				var seed := editor.values()
				if not seed.premise or seed.premise.length()>1200:
					editor.tabs(false)
					warning.text = "Write or accept a premise of 1–1200 characters."
					return
				options.append("--story="+JSON.stringify(seed))
		elif page == "resume" and saves:
			options.append_array(["--resume-slot","--slot="+saves[controls.save.selected].slot])
		else:
			return
		if controls.table.selected == 1:
			options.append("--creative")
		if controls.table.selected == 2:
			options.append("--host")
		if live:
			options.append("--live")
		elif allow_offline:
			options.append("--offline")
	open("loading")
	launch.emit(options)

func _unhandled_input(event):
	if event.is_action_pressed("ui_cancel") and page not in ["home","loading"]:
		if page == "new" and editor.party.visible:
			editor.tabs(false)
		else:
			open("home")

func _draw():
	if page == "models":
		draw_rect(Rect2(0,0,1280,800),Color("130f0c"))
		return
	# Left folio panel: deep candlelit walnut with gilded brass border & rivets
	draw_rect(Rect2(0,0,1280,800),Color("130f0c"))
	draw_rect(Rect2(14,14,520,772),Color("18130f"))
	draw_rect(Rect2(14,14,520,772),Color("7d5f39"),false,1.5)
	draw_rect(Rect2(20,20,508,760),Color("453421"),false,1.0)
	for corner in [Vector2(24,24),Vector2(524,24),Vector2(24,776),Vector2(524,776)]:
		draw_circle(corner,2.5,GOLD)
	if page == "home":
		draw_line(Vector2(56,336),Vector2(492,336),Color("7d5f39"),1.2)
		draw_colored_polygon(PackedVector2Array([Vector2(274,330),Vector2(280,336),Vector2(274,342),Vector2(268,336)]),GOLD)
	if page == "new":
		draw_rect(Rect2(548,0,732,800),Color("191410"))
		draw_line(Vector2(548,0),Vector2(548,800),Color("7d5f39"),1.5)
		return
	# Right-hand painterly gothic dark-fantasy vista
	var rng := RandomNumberGenerator.new()
	rng.seed = 907
	for y in 490:
		var t := float(y) / 490.0
		var sky := Color("0a0b12").lerp(Color("24171d"), minf(1.0, t * 1.4)).lerp(Color("783c23"), pow(t, 2.3))
		draw_rect(Rect2(548,y,732,1),sky)
	# Stars in upper twilight
	for i in 85:
		var sy := rng.randf_range(12, 240)
		var alpha := (1.0 - sy / 250.0) * rng.randf_range(0.3, 0.9)
		draw_circle(Vector2(rng.randf_range(556,1272), sy), rng.randf_range(0.5, 1.5), Color(0.95, 0.89, 0.76, alpha))
	# Pale crescent moon & misty halo
	var moon := Vector2(1062, 168)
	for r in [115, 88, 64, 44]:
		draw_circle(moon, r, Color("e6bd7c12"))
	draw_circle(moon, 34, Color("efe0ba"))
	draw_circle(moon + Vector2(12, -6), 31, Color("111018"))
	# Layered jagged alpine crags
	for i in 3:
		var pts := PackedVector2Array([Vector2(548, 500)])
		for x in range(548, 1300, 18):
			var ridge := 290 + 58 * i - absf(sin(x * 0.011 + i * 2.1)) * (78 - i * 16) + rng.randf_range(-14, 14)
			pts.append(Vector2(x, ridge))
		pts.append(Vector2(1290, 500))
		draw_colored_polygon(pts, [Color("271c22"), Color("1c161b"), Color("120e12")][i])
	# Ruined Gothic Keep & Watchtower on the central crag
	var kx := 915.0
	var ky := 390.0
	# Crag pedestal
	draw_colored_polygon(PackedVector2Array([Vector2(790,500),Vector2(845,412),Vector2(895,388),Vector2(980,392),Vector2(1038,432),Vector2(1095,500)]), Color("120e10"))
	# Curtain wall & battlements
	draw_rect(Rect2(kx - 52, ky - 46, 114, 52), Color("191416"))
	for m in 7:
		draw_rect(Rect2(kx - 52 + m * 17, ky - 56, 10, 11), Color("191416"))
	# Main gothic keep tower
	draw_rect(Rect2(kx - 16, ky - 118, 42, 120), Color("1e181a"))
	draw_colored_polygon(PackedVector2Array([Vector2(kx - 22, ky - 118), Vector2(kx + 5, ky - 166), Vector2(kx + 32, ky - 118)]), Color("141013"))
	# Flanking ruined turret
	draw_rect(Rect2(kx - 60, ky - 86, 26, 90), Color("191416"))
	draw_colored_polygon(PackedVector2Array([Vector2(kx - 60, ky - 86), Vector2(kx - 47, ky - 112), Vector2(kx - 34, ky - 86)]), Color("141013"))
	# Tall spire & crimson banner
	draw_rect(Rect2(kx + 42, ky - 96, 22, 98), Color("191416"))
	draw_colored_polygon(PackedVector2Array([Vector2(kx + 40, ky - 96), Vector2(kx + 53, ky - 134), Vector2(kx + 66, ky - 96)]), Color("141013"))
	draw_line(Vector2(kx + 5, ky - 166), Vector2(kx + 5, ky - 188), Color("3c2f24"), 2)
	draw_colored_polygon(PackedVector2Array([Vector2(kx + 6, ky - 187), Vector2(kx + 32, ky - 180), Vector2(kx + 24, ky - 174), Vector2(kx + 6, ky - 172)]), Color("8a2920"))
	# Warm candlelit gothic arrow-slit windows
	for win in [Vector2(kx + 1, ky - 96), Vector2(kx + 1, ky - 66), Vector2(kx - 50, ky - 62), Vector2(kx + 50, ky - 72), Vector2(kx - 28, ky - 28), Vector2(kx + 28, ky - 28)]:
		draw_circle(win + Vector2(2, 5), 14, Color("ff9d421a"))
		draw_rect(Rect2(win, Vector2(5, 11)), Color("f5b962"))
	# Drifting valley mist
	for i in 14:
		var mx := 580 + i * 52
		var my := 472 + sin(i * 1.3) * 14
		draw_circle(Vector2(mx, my), 48, Color("2e262c22"))
	# Dark water below the stone bridge
	for y in 310:
		var wt := float(y) / 310.0
		draw_rect(Rect2(548, 490 + y, 732, 1), Color("1b161c").lerp(Color("09080b"), wt))
	for i in 320:
		var p := Vector2(rng.randf_range(552, 1276), rng.randf_range(496, 794))
		var torch_glow := absf(p.x - 758) < 42 or absf(p.x - 916) < 48 or absf(p.x - 1062) < 55
		draw_line(p, p + Vector2(rng.randf_range(6, 44), 0), Color("e0964855") if torch_glow else Color("685b5e24"), rng.randf_range(1, 2.4))
	# Three-arch stone bridge across the chasm
	draw_rect(Rect2(548, 534, 732, 26), Color("161214"))
	draw_line(Vector2(548, 534), Vector2(1280, 534), Color("4f3e2e"), 2.0)
	for pier_x in [640, 790, 940, 1090, 1240]:
		draw_rect(Rect2(pier_x - 14, 558, 28, 120), Color("120e10"))
		# Arches between piers
		draw_arc(Vector2(pier_x - 75, 588), 58, PI, TAU, 20, Color("161214"), 18.0)
	# Bridge watch-braziers with warm firelight
	for bx in [758, 916, 1074]:
		draw_rect(Rect2(bx - 3, 504, 6, 32), Color("221a16"))
		draw_rect(Rect2(bx - 9, 498, 18, 8), Color("36281f"))
		for r in [36, 22, 12]:
			draw_circle(Vector2(bx, 494), r, Color("ff943b1e"))
		draw_colored_polygon(PackedVector2Array([Vector2(bx - 6, 498), Vector2(bx, 480), Vector2(bx + 6, 498)]), Color("f7b859"))
	# Crooked dark pines on left shore
	for i in 18:
		var px := 556 + i * 14
		var ph := rng.randf_range(50, 150) * (1.0 - float(i) / 24.0)
		draw_colored_polygon(PackedVector2Array([Vector2(px, 535 - ph), Vector2(maxi(548, px - 22), 542), Vector2(px + 22, 542)]), Color("0d0b0c"))
	# Foreground thorny silhouette & gilded right-panel border
	for i in 64:
		var fx := rng.randf_range(548, 1280)
		draw_line(Vector2(fx, 804), Vector2(fx + rng.randf_range(-24, 24), rng.randf_range(746, 805)), Color("080708"), 4.5)
	draw_line(Vector2(548, 0), Vector2(548, 800), Color("8a6a3f"), 2.0)
