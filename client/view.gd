extends Node2D

signal command(action: String, target: String, tile: int, revision: int)

const Grid = preload("res://engine/grid.gd")
const LABELS = {"keeper":"Keeper", "gate":"Tide gate", "relic":"Pearl"}
const GOLD = Color("ffcf83")
const INK = Color("11272d")
const WHITE = Color("f4efda")
const SEA = Color("8de2cf")
var snapshot := {}
var selected := ""
var hover := -1
var pawn := Vector2.ZERO
var tween: Tween
var journal := RichTextLabel.new()
var input := LineEdit.new()
var hint := Label.new()
var quick := Button.new()
var speak := Button.new()
var waiting := true

func place(control: Control, x, y, w, h, size := 16):
	add_child(control)
	control.position = Vector2(x,y)
	control.size = Vector2(w,h)
	control.add_theme_font_size_override("font_size",size)
	control.add_theme_color_override("font_color",WHITE)

func button(control: Button, title: String, x, w, callback):
	place(control,x,649,w,40,15)
	control.text = title
	control.pressed.connect(callback)
	for mode in ["normal","hover","pressed","disabled","focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color("235052") if mode == "normal" else Color("32716c")
		box.set_corner_radius_all(6)
		control.add_theme_stylebox_override(mode,box)

func _ready():
	place(journal,895,115,351,466)
	journal.add_theme_font_size_override("normal_font_size",17)
	journal.add_theme_color_override("default_color",WHITE)
	journal.add_theme_constant_override("line_separation",6)
	journal.scroll_following = true
	place(hint,895,586,350,57,14)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_color_override("font_color",GOLD)
	button(quick,"Talk to keeper",895,171,interact)
	button(speak,"Ask the DM",1076,170,ask)
	place(input,895,702,351,54)
	input.placeholder_text = "Describe your action…     ↵"
	input.max_length = 500
	input.text_submitted.connect(send)
	var box := StyleBoxFlat.new()
	box.bg_color = Color("091b21")
	box.content_margin_left = 12
	box.set_corner_radius_all(6)
	input.add_theme_stylebox_override("normal",box)

func status(message):
	hint.text = message
	waiting = true
	quick.disabled = true
	speak.disabled = true
	input.editable = false

func ask():
	input.text = "DM: "
	input.grab_focus()
	input.caret_column = 4

func interact():
	send({"gate":"Open the gate", "relic":"Take the pearl"}.get(selected,"Talk to the keeper"))

func send(action):
	if snapshot and not waiting and not action.strip_edges().is_empty():
		input.clear()
		status("Waiting for the table…")
		command.emit(action,selected,-1,snapshot.turn)

func refresh(data, path, notice):
	snapshot = data
	if tween:
		tween.kill()
	if path.size() > 1:
		tween = create_tween()
		for cell in path.slice(1):
			tween.tween_property(self,"pawn",pos(cell),0.105)
	else:
		pawn = pos(data.at)
	if selected == "relic" and data.inventory:
		selected = ""
	quick.text = {"gate":"Open gate", "relic":"Take pearl"}.get(selected,"Talk to keeper")
	waiting = false
	quick.disabled = false
	speak.disabled = false
	input.editable = true
	hint.text = notice if notice else ("The ferry is free. Crossing complete." if data.open else "Release the ferry. Select a landmark or ask the keeper for help.")
	journal.clear()
	for line in data.journal:
		for part in line.split("\n"):
			var color = SEA if part.begins_with("Player:") else (GOLD if part.begins_with("Table:") else WHITE)
			journal.push_color(color)
			journal.add_text(part + "\n")
			journal.pop()
		journal.newline()
	queue_redraw()

func pos(cell: int) -> Vector2:
	var p := Grid.point(cell)
	return Vector2(430+(p.x-p.y)*49,207+(p.x+p.y)*25)

func target_at(cell):
	for key in LABELS:
		if cell == snapshot.scene[key] and (key != "relic" or (not snapshot.inventory and not snapshot.open)):
			return key
	return ""

func _unhandled_input(event):
	if not snapshot or waiting or not event is InputEventMouse:
		return
	hover = -1
	for i in 64:
		var delta: Vector2 = (event.position-pos(i)).abs()
		if delta.x/49 + delta.y/25 <= 1:
			hover = i
	for key in LABELS:
		var cell = snapshot.scene[key]
		if target_at(cell) and Rect2(pos(cell)-Vector2(24,59),Vector2(48,59)).has_point(event.position):
			hover = cell
	queue_redraw()
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and hover >= 0 and hover not in snapshot.scene.rocks:
		selected = target_at(hover)
		status("Walking…")
		command.emit("Walk to " + LABELS.get(selected,"tile " + str(hover)), selected, hover, snapshot.turn)

func _process(_dt):
	if tween and tween.is_running():
		queue_redraw()

func label(p, value, size, color, width := -1):
	draw_string(ThemeDB.fallback_font,p,value,HORIZONTAL_ALIGNMENT_LEFT,width,size,color)

func diamond(p, color, scale_factor := 1.0):
	var points := PackedVector2Array()
	for offset in [Vector2(0,-25), Vector2(49,0), Vector2(0,25), Vector2(-49,0)]:
		points.append(p + offset*scale_factor)
	draw_colored_polygon(points,color)

func box(p, w, h, color):
	draw_rect(Rect2(p,Vector2(w,h)),color)

func person(p, coat):
	diamond(p,Color("172f36a0"),0.35)
	for x in [-7,2]:
		box(p+Vector2(x,-6),6,10,INK)
	draw_colored_polygon([p+Vector2(-14,0),p+Vector2(-6,-32),p+Vector2(6,-32),p+Vector2(14,0)],coat)
	draw_colored_polygon([p+Vector2(-14,0),p+Vector2(-6,-32),p+Vector2(-3,0)],coat.darkened(0.3))
	box(p+Vector2(-9,-14),18,3,Color("624633"))
	box(p+Vector2(-2,-15),5,5,GOLD)
	draw_line(p+Vector2(-8,-24),p+Vector2(8,-20),WHITE,3)
	draw_circle(p+Vector2(0,-33),10,coat.lightened(0.14))
	draw_circle(p+Vector2(2,-32),7,INK)
	draw_colored_polygon([p+Vector2(-10,-34),p+Vector2(-8,-48),p+Vector2(9,-37)],coat)
	for x in [-1,5]:
		draw_circle(p+Vector2(x,-33),1.4,GOLD)
	box(p+Vector2(14,-34),2,35,Color("ad7951"))
	draw_circle(p+Vector2(15,-34),10,Color("ffb64b26"))
	draw_circle(p+Vector2(15,-34),4,GOLD)

func beacon(p):
	for y in [24,16,8]:
		diamond(p+Vector2(0,y),Color("2b4745"),0.39)
		diamond(p+Vector2(0,y-3),Color("56716a"),0.39)
	box(p-Vector2(6,35),12,43,Color("433b33"))
	box(p-Vector2(5,35),4,43,Color("966445"))
	for i in 3:
		box(p-Vector2(7,20-i*4),14,2,Color("d6a666"))
	diamond(p-Vector2(0,32),INK,0.35)
	for r in [48,36,24,15]:
		draw_circle(p-Vector2(0,42),r,Color("ffc0520e"))
	box(p-Vector2(7,51),14,19,GOLD)
	box(p-Vector2(4,50),8,17,WHITE)
	diamond(p-Vector2(0,53),Color("844936"),0.35)
	diamond(p-Vector2(0,57),Color("c48051"),0.24)
	draw_circle(p-Vector2(0,65),3,GOLD)

func landmark(p, key):
	match key:
		"keeper":
			person(p,Color("e28e48"))
		"gate":
			for x in [-25,15]:
				box(p+Vector2(x,-55),11,57,Color("244248"))
				box(p+Vector2(x,-55),4,57,Color("78918a"))
			box(p+Vector2(-30,-62),60,10,Color("b8b798"))
			if not snapshot.open:
				for x in range(-13,16,7):
					box(p+Vector2(x,-52),4,51,Color("693e35"))
			draw_circle(p+Vector2(0,-57),6,SEA if snapshot.open else GOLD)
		"relic":
			diamond(p,INK,0.36)
			for radius in [24,17,10]:
				draw_circle(p+Vector2(0,-19),radius,Color(0.6,1,0.88,0.15))
			draw_circle(p+Vector2(0,-19),7,WHITE)

func _draw():
	box(Vector2(860,0),420,800,Color("14272d"))
	box(Vector2(860,0),1,800,Color("385153"))
	label(Vector2(895,52),"CAMPAIGN    /    JOURNAL",14,GOLD)
	label(Vector2(895,86),"At the table",26,WHITE)
	if not snapshot:
		return
	label(Vector2(43,48),"L A N T E R N    R E A C H      /      0 1",14,GOLD)
	label(Vector2(42,91),snapshot.scene.name,32,WHITE,780)
	for i in 420:
		var v := Vector2((i*197)%820+20,135+(i*71)%540)
		draw_line(v,v+Vector2(6+i%14,0),Color("21424a"),1)
		if i%5 == 0:
			draw_line(v+Vector2(7,4),v+Vector2(18,4),Color("295050"),1)
	for p in [Vector2(228,252),Vector2(632,252),Vector2(192,558),Vector2(668,558)]:
		beacon(p)
	for i in 64:
		var p := pos(i)
		diamond(p+Vector2(0,18),Color("193b40"))
		diamond(p+Vector2(0,6),Color("2c5050"))
		var color = [Color("4b7771"),Color("527b72"),Color("426d69"),Color("507870")][(i*17+i/7)%4]
		diamond(p,SEA if i == hover else color,0.97)
		diamond(p,color.lightened(0.05),0.87)
		for k in 5:
			var speck := p+Vector2(((i+11)*37+k*17)%43-21,((i+3)*11+k*23)%19-9)
			box(speck,3+i%4,2,color.darkened(0.08))
		if i%5 == 1:
			diamond(p+Vector2(-12,5),Color("426e59"),0.27)
			diamond(p+Vector2(-2,9),Color("88a769"),0.13)
			draw_circle(p+Vector2(-10,3),2,GOLD)
		if i == hover or target_at(i):
			diamond(p,color.darkened(0.16),0.86)
		if i in snapshot.scene.rocks:
			diamond(p,INK,0.65)
			diamond(p-Vector2(0,13),Color("335453"),0.62)
			diamond(p-Vector2(0,21),Color("7a9480"),0.49)
			for x in [-8,0,8]:
				draw_line(p+Vector2(x,-20),p+Vector2(x*1.5,-34+x),Color("a6bc78"),3)
	for key in LABELS:
		var cell = snapshot.scene[key]
		if target_at(cell):
			var p := pos(cell)
			landmark(p,key)
			var offset := p-Vector2(35,78 if key == "gate" else 57)
			box(offset-Vector2(5,16),80,23,INK)
			label(offset,LABELS[key],14,GOLD)
	person(pawn+Vector2(19,8),Color("5bccbf"))
	label(Vector2(42,719),"TURN   %03d      /      %s" % [snapshot.turn,"PEARL" if snapshot.inventory else "EMPTY PACK"],15,SEA)
	label(Vector2(42,754),"Click a tile to walk    ·    Click a landmark to approach and select it",16,WHITE)
