extends Node2D

signal command(action: String, target: String, tile: int, revision: int)

const Grid = preload("res://engine/grid.gd")
const Dashboard = preload("res://client/dashboard.gd")
const Speech = preload("res://client/speech.gd")
const LABELS = {"keeper":"Keeper", "gate":"Tide gate", "relic":"Pearl"}
const BUTTONS = {"challenge":"Challenge", "potion":"Drink tonic", "equip":"Equip charm", "unequip":"Unequip","short_rest":"Short rest"}
const HELP = {
	"challenge":"Start a turn-based encounter.",
	"explore":"Look for a discovery in this location.",
	"rest":"Recover health and focus.",
	"short_rest":"Spend a hit die to recover health.",
	"ward":"Spend a spell slot to protect your party.",
	"shimmer":"Spend a spell slot to deal guaranteed magic damage.",
	"inspect":"Examine the object at your feet.",
	"light":"Light this object.",
	"dim":"Dim this light.",
	"equip":"Wear the tide charm from your pack.",
	"unequip":"Return your charm to your pack.",
	"potion":"Consume a tonic to restore health.",
	"attack":"Attempt to damage your foe.",
	"guard":"Defend yourself this round.",
	"mend":"Spend focus to heal.",
	"burst":"Cast a burst of magic.",
	"rally":"Spend focus to rally the party.",
	"flee":"Retreat from the encounter."
}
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
var actor := "host"
var audio := Speech.new()
var dashboard := Dashboard.new()
var ops := GridContainer.new()
var op_scroll := ScrollContainer.new()
var nav := HBoxContainer.new()
var world := {}
var party := {}
var combat := {}
var destination := ""
var court := true
var textures := {}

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
	Dashboard.skin(control)

func push_button(parent, title: String, callback, tooltip := ""):
	var control := Button.new()
	control.text = title
	control.clip_text = true
	control.tooltip_text = tooltip if tooltip else title
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.pressed.connect(callback)
	Dashboard.skin(control)
	parent.add_child(control)

func toggle_panel(page: String):
	if dashboard.visible and dashboard.page == page:
		dashboard.hide()
	elif not party.is_empty() and actor in party:
		dashboard.show_page(page,snapshot,actor,audio)

func _ready():
	place(nav,503,47,315,41)
	nav.add_theme_constant_override("separation",9)
	for page in ["Party","Region","Voices"]:
		push_button(nav,page,toggle_panel.bind(page))
	nav.hide()
	place(op_scroll,42,702,776,90)
	op_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	op_scroll.add_child(ops)
	ops.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ops.add_theme_constant_override("h_separation",8)
	ops.add_theme_constant_override("v_separation",7)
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
	add_child(dashboard)
	dashboard.visibility_changed.connect(func(): op_scroll.visible = not dashboard.visible)
	dashboard.requested.connect(send)
	dashboard.walk.connect(walk)

func status(message):
	hint.text = message
	waiting = true
	for control in ops.get_children():
		control.disabled = true
	dashboard.hide()
	for control in nav.get_children():
		control.disabled = true
	quick.disabled = true
	speak.disabled = true
	input.editable = false

func ask():
	input.text = "DM: "
	input.grab_focus()
	input.caret_column = 4

func interact():
	if destination:
		send("/travel "+destination)
	elif not court:
		toggle_panel("Region")
	else:
		send({"gate":"Open the gate", "relic":"Take the pearl"}.get(selected,"Talk to the keeper"))

func send(action):
	if snapshot and not waiting and not action.strip_edges().is_empty():
		if action == input.text:
			input.clear()
		status("Waiting for the table…")
		command.emit(action,"" if action.begins_with("/") else selected,-1,snapshot.turn)

func refresh_actions():
	for child in ops.get_children():
		ops.remove_child(child)
		child.queue_free()
	for op in snapshot.get("actions",[]):
		push_button(ops,BUTTONS.get(op,op.capitalize()),send.bind("/op "+op),HELP.get(op,""))
	if snapshot.get("can_ai",false):
		push_button(ops,"AI turn",send.bind("/ai"),"Ask a companion to act.")
	ops.columns = clampi(ops.get_child_count(),1,6)
	op_scroll.position.y = 702 if ops.get_child_count() > 6 else 719
	op_scroll.size.y = 90 if ops.get_child_count() > 6 else 46
	nav.visible = actor in party
	for control in nav.get_children():
		control.disabled = false
	destination = ""
	for key in world.get("exits",{}):
		if snapshot.at == world.exits[key] and (not court or snapshot.open):
			destination = key
	selected = target_at(snapshot.at)
	quick.text = {"gate":"Open gate", "relic":"Take pearl"}.get(selected,"Talk to keeper") if court else "View routes"
	if destination:
		quick.text = "Travel together"
	waiting = false
	quick.disabled = not combat.is_empty()
	speak.disabled = false
	input.editable = true
	if combat:
		var active = party.get(snapshot.current,{}).get("name","Foe")
		hint.text = "Your turn. Choose an action below the map." if snapshot.current == actor else active + " is acting."
	elif destination:
		hint.text = "Crossing to " + world.destinations[destination] + ". Travel will move everyone."
	elif "inspect" in snapshot.get("actions",[]):
		hint.text = "Select Inspect below the map to examine this object, or describe what you do."
	elif court and not snapshot.open:
		if snapshot.inventory:
			hint.text = "Carry the pearl to the tide gate and open it."
		elif selected == "gate":
			hint.text = "Try to force the gate with a check, or find the pearl for a guaranteed crossing."
		else:
			hint.text = "Free the ferry. Click the pearl to approach it, then take it and visit the gate."
	else:
		hint.text = "Click a crossing to approach. View routes and your journal in Region."

func refresh(data, path, notice):
	snapshot = data
	party = data.get("party",{})
	world = data.get("world",{})
	court = world.get("id","court") == "court"
	combat = data.get("combat",{})
	if tween:
		tween.kill()
	if path.size() > 1 and path.back() == data.at:
		pawn = pos(path.front())
		tween = create_tween()
		for cell in path.slice(1):
			tween.tween_property(self,"pawn",pos(cell),0.105)
	else:
		pawn = pos(data.at)
	refresh_actions()
	if notice:
		hint.text = notice
	if dashboard.visible:
		dashboard.show_page(dashboard.page,snapshot,actor,audio)
	if party:
		audio.update(data)
	journal.clear()
	var speakers := {}
	for m in party.values():
		speakers[m.name] = Color.from_string(m.appearance,SEA).lightened(0.2)
	for line in data.journal:
		for part in line.split("\n"):
			var color = SEA if part.begins_with("Player:") else (GOLD if part.begins_with("Table:") else WHITE)
			journal.push_color(speakers.get(part.get_slice(": ",0),color))
			journal.add_text(part + "\n")
			journal.pop()
		journal.newline()
	queue_redraw()

func pos(cell: int) -> Vector2:
	var p := Grid.point(cell)
	return Vector2(430+(p.x-p.y)*49,207+(p.x+p.y)*25)

func target_at(cell):
	if not court:
		return ""
	for key in LABELS:
		if cell == snapshot.scene[key] and (key != "relic" or (not snapshot.inventory and not snapshot.open)):
			return key
	return ""

func _unhandled_input(event):
	if event.is_action_pressed("ui_cancel"):
		dashboard.hide()
		input.release_focus()
		return
	if not snapshot or waiting or dashboard.visible or combat or not event is InputEventMouse:
		return
	hover = -1
	for i in 64:
		var delta: Vector2 = (event.position-pos(i)).abs()
		if delta.x/49 + delta.y/25 <= 1:
			hover = i
	for key in LABELS if court else []:
		var cell = snapshot.scene[key]
		if target_at(cell) and Rect2(pos(cell)-Vector2(24,59),Vector2(48,59)).has_point(event.position):
			hover = cell
	for id in world.get("exits",{}):
		var cell = world.exits[id]
		if not court and Rect2(pos(cell)-Vector2(18,70),Vector2(36,70)).has_point(event.position):
			hover = cell
	for prop in snapshot.get("props",[]):
		if Rect2(prop_position(prop)-Vector2(17,32),Vector2(34,36)).has_point(event.position):
			hover = prop.at
	queue_redraw()
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and hover >= 0 and hover not in snapshot.scene.rocks:
		walk(hover)

func walk(tile: int):
	selected = target_at(tile)
	status("Walking…")
	command.emit("Walk to " + LABELS.get(selected,"tile " + str(tile)), selected, tile, snapshot.turn)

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

func person(p, coat, member := {}):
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
	match member.get("role","Mage"):
		"Mage":
			draw_colored_polygon([p+Vector2(-10,-34),p+Vector2(-8,-51),p+Vector2(9,-37)],coat)
			draw_line(p+Vector2(-13,-36),p+Vector2(12,-36),coat.lightened(0.25),3)
		"Guardian":
			box(p+Vector2(-10,-43),20,6,Color("bbcdd5"))
			box(p+Vector2(-2,-47),4,10,coat)
			box(p+Vector2(-12,-22),5,10,Color("bbcdd5"))
		"Healer":
			draw_arc(p+Vector2(0,-35),12,PI,TAU,18,WHITE,4)
			draw_circle(p+Vector2(-9,-40),3,GOLD)
			draw_circle(p+Vector2(9,-40),3,GOLD)
	if member.get("equipment",[]):
		draw_circle(p+Vector2(0,-21),4,GOLD)
		draw_circle(p+Vector2(0,-21),2,SEA)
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

func shelf(p: Vector2):
	diamond(p,INK,0.7)
	box(p-Vector2(23,40),46,42,Color("462e27"))
	for y in [18,36]:
		for n in 6:
			var color = [Color("92603b"),Color("737e58"),Color("a23d2e"),Color("447873")][(n+y)%4]
			box(p+Vector2(n*7-20,-y),6,16,color)
			box(p+Vector2(n*7-20,-y+3),6,1,GOLD)
		box(p+Vector2(-24,-y-3),48,3,Color("ac7850"))

func draw_scene():
	var indoors: bool = world.get("interior",false)
	if indoors:
		for i in 8:
			for tile in [i,i*8]:
				var p := pos(tile)
				for y in [53,33,13]:
					diamond(p-Vector2(0,y),Color("55433d"),0.99)
					diamond(p-Vector2(0,y-4),Color("382e2d"),0.99)
		for p in [pos(3),pos(24)]:
			beacon(p-Vector2(0,34))
	else:
		for i in 420:
			var v := Vector2((i*197)%820+20,135+(i*71)%540)
			draw_line(v,v+Vector2(6+i%14,0),Color("21424a"),1)
			if i%5 == 0:
				draw_line(v+Vector2(7,4),v+Vector2(18,4),Color("295050"),1)
		for p in [Vector2(228,252),Vector2(632,252),Vector2(192,558),Vector2(668,558)]:
			beacon(p)
	var palette := ["4b7771","527b72","426d69","507870"]
	match world.get("id","court"):
		"archive": palette = ["905f4b","8d614d","835e4b","996e51"]
		"quay": palette = ["806d54","8c7b5d","84755e","726754"]
		"fen": palette = ["526f4d","658051","49664e","547556"]
	for i in 64:
		var p := pos(i)
		diamond(p+Vector2(0,18),Color("193b40"))
		diamond(p+Vector2(0,6),Color("2c5050"))
		var color := Color(palette[(i*17+i/7)%4])
		diamond(p,SEA if i == hover else color,0.97)
		diamond(p,color.lightened(0.05),0.87)
		for k in 5:
			var speck := p+Vector2(((i+11)*37+k*17)%43-21,((i+3)*11+k*23)%19-9)
			box(speck,3+i%4,2,color.darkened(0.08))
		if indoors or world.get("id")=="quay":
			for n in [1,-1]:
				draw_line(p+Vector2(19*n,-13),p+Vector2(-22*n,11),color.darkened(0.15),1)
		elif i%5 == 1:
			diamond(p+Vector2(-12,5),Color("426e59"),0.27)
			diamond(p+Vector2(-2,9),Color("88a769"),0.13)
			draw_circle(p+Vector2(-10,3),2,GOLD)
		if i == hover or target_at(i):
			diamond(p,color.darkened(0.16),0.86)
		if i in snapshot.scene.rocks:
			if indoors:
				shelf(p)
			else:
				diamond(p,INK,0.65)
				diamond(p-Vector2(0,13),Color("335453"),0.62)
				diamond(p-Vector2(0,21),Color("7a9480"),0.49)
				for x in [-8,0,8]:
					draw_line(p+Vector2(x,-20),p+Vector2(x*1.5,-34+x),Color("a6bc78"),3)

func tag(p: Vector2, text: String, tint: Color):
	var width := minf(165,ThemeDB.fallback_font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x+16)
	var left := clampf(p.x-width/2,15,845-width)
	box(Vector2(left,p.y-17),width,24,INK)
	label(Vector2(left+8,p.y),text,14,tint,width-16)

func texture_for(path: String) -> Texture2D:
	# Only load local art bundled with an installed pack.
	if not path.begins_with("res://content/") or path.simplify_path() != path or not path.ends_with(".svg"):
		return null
	if not textures.has(path):
		if ResourceLoader.exists(path, "Texture2D"):
			textures[path] = ResourceLoader.load(path, "Texture2D")
		elif FileAccess.file_exists(path):
			var image := Image.new()
			if image.load_svg_from_string(FileAccess.get_file_as_string(path)) == OK:
				textures[path] = ImageTexture.create_from_image(image)
	return textures.get(path)

func prop_position(prop) -> Vector2:
	var offset := Vector2(-21,5) if target_at(prop.at) else Vector2.ZERO
	return pos(prop.at)+offset

func draw_props():
	for prop in snapshot.get("props",[]):
		var p := prop_position(prop)
		diamond(p,INK,0.34)
		var texture := texture_for(prop.asset)
		if texture:
			var lit: bool = prop.get("lit",true)
			if lit:
				draw_circle(p-Vector2(0,16),22,Color("ffc97138"))
			draw_texture_rect(texture,Rect2(p-Vector2(13,33),Vector2(26,35)),false,WHITE if lit else Color("7c888b"))
		else:
			box(p-Vector2(12,22),24,21,Color("9a6142"))
			box(p-Vector2(12,13),24,3,GOLD)
			box(p-Vector2(2,22),4,21,GOLD)
		if target_at(prop.at):
			tag(p+Vector2(0,23),prop.label,GOLD)
		else:
			tag(p-Vector2(0,38),prop.label,GOLD)

func draw_crossings():
	if court:
		for key in LABELS:
			var cell = snapshot.scene[key]
			if target_at(cell):
				var p := pos(cell)
				landmark(p,key)
				tag(p-Vector2(0,78 if key == "gate" else 58),LABELS[key],GOLD)
	else:
		for id in world.exits:
			var p := pos(world.exits[id])
			diamond(p,SEA,0.85)
			diamond(p,INK,0.72)
			beacon(p-Vector2(0,8))
			tag(p-Vector2(0,86),world.destinations[id],SEA)

func draw_party():
	if party.is_empty():
		person(pawn+Vector2(19,8),SEA)
		return
	var stacks := {}
	for id in party:
		var cell = party[id].at
		if not stacks.has(cell):
			stacks[cell] = []
		stacks[cell].append(id)
	for cell in stacks:
		var group: Array = stacks[cell]
		for index in group.size():
			var id = group[index]
			var m = party[id]
			var point: Vector2 = pawn if id == actor else pos(cell)
			if group.size() == 1:
				point += Vector2(19,8) if target_at(cell) or cell in world.get("exits",{}).values() else Vector2.ZERO
			else:
				point += Vector2((index-(group.size()-1)*0.5)*25,6+(index%2)*7)
			if id == actor:
				diamond(point,SEA,0.41)
			var coat := Color.from_string(m.appearance,SEA)
			person(point,coat if m.hp > 0 else Color("6a6a6a"),m)
	if combat:
		var p := pos(combat.at)
		diamond(p,Color("352c37"),0.6)
		draw_circle(p-Vector2(0,25),20,Color("983f43"))
		draw_circle(p-Vector2(0,27),16,Color("252a39"))
		for side in [-1,1]:
			draw_line(p+Vector2(3*side,-26),p+Vector2(11*side,-31),GOLD,3)
			draw_line(p+Vector2(11*side,-38),p+Vector2(19*side,-50),Color("bf7464"),5)
		tag(p-Vector2(0,62),combat.name,Color("ffb294"))

func draw_hud():
	box(Vector2(0,632),860,168,Color("11272d"))
	var me = party.get(actor,{})
	if me:
		label(Vector2(42,665),me.name+"    /    "+me.role+"   Lv. "+str(me.level),18,WHITE,324)
		box(Vector2(42,680),100,6,Color("2c5050"))
		box(Vector2(42,680),100.0*me.hp/me.max_hp,6,SEA)
		label(Vector2(154,689),"%d/%d HP    ·    %d/%d focus" % [me.hp,me.max_hp,me.focus,me.max_focus],14,SEA)
	if combat:
		label(Vector2(400,665),"%s   ·   %d/%d HP" % [combat.name,combat.hp,combat.max_hp],18,GOLD,415)
		label(Vector2(400,689),"Round %d    /    %s" % [combat.round,party.get(snapshot.current,{}).get("name","Foe")],15,WHITE,415)
	else:
		var goal := "Pearl in pack" if snapshot.inventory else "Survey %d/4" % world.get("scraps",0)
		label(Vector2(400,665),"Turn %03d    /    %s" % [snapshot.turn,goal],16,GOLD)
		label(Vector2(400,689),"Click to walk    ·    Party for heroes and gear",15,WHITE)

func _draw():
	box(Vector2(860,0),420,800,Color("14272d"))
	box(Vector2(860,0),1,800,Color("385153"))
	label(Vector2(895,52),"CAMPAIGN    /    JOURNAL",14,GOLD)
	label(Vector2(895,86),"At the table",26,WHITE)
	if not snapshot:
		return
	label(Vector2(43,48),"L A N T E R N    R E A C H      /      %02d" % world.get("visits",1),14,GOLD)
	label(Vector2(42,91),snapshot.scene.name,30,WHITE,445)
	draw_scene()
	draw_crossings()
	draw_props()
	draw_party()
	draw_hud()
