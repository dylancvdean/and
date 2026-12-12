extends Control

signal launch(options: PackedStringArray)
const Composer = preload("res://client/composer.gd")
var editor: Composer
const Dashboard = preload("res://client/dashboard.gd")
const Store = preload("res://engine/store.gd")
const CREAM = Color("fff0d3")
const MINT = Color("8de2cf")
const GOLD = Color("ffca83")
const MUTED = Color("a3bdba")
const LEFT = 56
var live := false
var page := "home"
var fields := Control.new()
var warning: Label
var controls := {}
var saves := []

func _ready():
	size = Vector2(1280,800)
	fields.size = size
	add_child(fields)
	open("home")

func place(widget: Control, x, y, w, h, font := 17) -> Control:
	fields.add_child(widget)
	widget.position = Vector2(x,y)
	widget.size = Vector2(w,h)
	widget.add_theme_font_size_override("font_size",font)
	widget.add_theme_color_override("font_color",CREAM)
	return widget

func label(value: String, y, font := 16, tint := MUTED, x := LEFT, width := 444):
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
	Dashboard.skin(control)
	control.add_theme_font_size_override("font_size",17)
	if primary:
		control.add_theme_stylebox_override("normal",Dashboard.style(MINT))
		control.add_theme_color_override("font_color",Color("0c282c"))
		control.add_theme_color_override("font_hover_color",Color.WHITE)
	control.pressed.connect(callback)
	return control

func input(key: String, value: String, x, y, width, limit := 40):
	var field := LineEdit.new()
	place(field,x,y,width,44)
	field.max_length = limit
	field.text = value
	field.add_theme_stylebox_override("normal",Dashboard.style(Color("19383d"),10))
	controls[key] = field
	return field

func choice(key: String, entries: Array, x, y, width) -> OptionButton:
	var field := OptionButton.new()
	place(field,x,y,width,44)
	field.add_theme_stylebox_override("normal",Dashboard.style(Color("19383d"),10))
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
	label("T A B L E T O P     R P G",48,15,GOLD)
	if page == "home":
		label("Campaign",130,64,CREAM)
		label("Library",202,64,CREAM)
		label("Choose a world or write your own.",301,18,MUTED)
		button("New campaign",LEFT,390,436,open.bind("new"),true)
		button("Resume campaign",LEFT,454,436,open.bind("resume"))
		button("Join a host",LEFT,518,436,open.bind("join"))
		button("Quit",LEFT,582,436,get_tree().quit)
		label("Live narration   /   Two models" if live else "Scripted adventure   /   Offline",718,15,MINT)
		return
	warning = label("",643,15,GOLD)
	warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	warning.size.y = 52
	var title = {"new":"New campaign","resume":"Resume campaign","join":"Join a host","loading":"Setting out…"}[which]
	label(title,106,36,CREAM)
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
	var narration := choice("mode",["Scripted","Live models"],LEFT,563,436)
	narration.select(1 if live else 0)
	narration.set_item_disabled(1,not live)
	label("Only the host runs inference." if live else "Use ./play.sh to enable live narration.",610,15)
	if which == "new":
		editor = Composer.new()
		for widget in fields.get_children().slice(settings_start):
			if widget not in [controls.hero,controls.role]:
				editor.settings.append(widget)
		fields.add_child(editor)
		editor.build(controls,live)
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
		if controls.mode.selected == 1 and live:
			options.append("--live")
	open("loading")
	launch.emit(options)

func _unhandled_input(event):
	if event.is_action_pressed("ui_cancel") and page not in ["home","loading"]:
		if page == "new" and editor.party.visible:
			editor.tabs(false)
		else:
			open("home")

func _draw():
	draw_rect(Rect2(0,0,1280,800),Color("10252c"))
	if page == "new":
		draw_rect(Rect2(548,0,732,800),Color("112f35"))
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 774
	for y in 480:
		draw_rect(Rect2(548,y,732,1),Color("17404e").lerp(Color("ffad74"),pow(y/480.0,1.65)))
	for i in 70:
		draw_circle(Vector2(rng.randf_range(550,1280),rng.randf_range(0,267)),rng.randf_range(0.4,1.7),Color("fff3c296"))
	for r in [148,126,102,78]:
		draw_circle(Vector2(1032,310),r,Color("ffdd8e24") if r > 78 else Color("ffdf9f"))
	for i in 3:
		var points := PackedVector2Array([Vector2(548,485)])
		for x in range(548,1300,23):
			var top := 302 + 56*i + 32*sin(x*0.018+i) + 42*sin(x*0.007+i*3) + rng.randf_range(-17,17)
			points.append(Vector2(x,top))
		points.append(Vector2(1290,485))
		draw_colored_polygon(points,[Color("916367"),Color("4b505b"),Color("213e49")][i])
	for y in 320:
		draw_rect(Rect2(548,480+y,732,1),Color("497976").lerp(Color("0b202b"),y/320.0))
	for i in 380:
		var p := Vector2(rng.randf_range(549,1280),rng.randf_range(481,799))
		var glint := absf(p.x-1032) < 75 + (p.y-480)*0.24
		draw_line(p,p+Vector2(rng.randf_range(5,50),0),Color("ffcb896b") if glint else Color("a2e3cb32"),rng.randf_range(1,3))
	for i in 26:
		var x := 557+i*11
		var h := rng.randf_range(35,136)*(1.0-i/33.0)
		draw_colored_polygon([Vector2(x,451-h),Vector2(maxi(548,x-23),484),Vector2(x+24,484)],Color("102c36"))
	for x in [704,760,816,872]:
		draw_rect(Rect2(x,450,9,152),Color("122731"))
		draw_circle(Vector2(x+4,436),30,Color("ffc57220"))
		draw_rect(Rect2(x-4,424,17,26),Color("ffcc79"))
		draw_rect(Rect2(x-7,420,23,5),Color("1d3035"))
	draw_rect(Rect2(548,550,361,20),Color("122731"))
	draw_colored_polygon([Vector2(908,578),Vector2(1149,578),Vector2(1101,607),Vector2(954,607)],Color("112a35"))
	draw_line(Vector2(1028,578),Vector2(1028,412),Color("122731"),5)
	draw_colored_polygon([Vector2(1035,425),Vector2(1035,554),Vector2(1133,554)],Color("de8459"))
	draw_colored_polygon([Vector2(1020,449),Vector2(1019,555),Vector2(946,555)],Color("ffcc83"))
	for i in 80:
		var x := rng.randf_range(548,1280)
		draw_line(Vector2(x,805),Vector2(x+rng.randf_range(-25,25),rng.randf_range(740,810)),Color("0b1c24"),5)
