extends Control

signal dismissed(meet_patron: bool)

const Dashboard = preload("res://client/dashboard.gd")
const GOLD = Color("d8a95a")
const WHITE = Color("efe4cb")
const MUTED = Color("b5a284")

var serif := Dashboard.serif_font()
var tavern_name := "The Hearth & Tankard"
var campaign_title := ""
var patron_name := ""
var clock := 0.0
var text_box := RichTextLabel.new()
var btn_patron := Button.new()
var btn_depart := Button.new()

func _ready():
	position = Vector2(0, 54)
	size = Vector2(922, 608)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(text_box)
	text_box.position = Vector2(126, 266)
	text_box.size = Vector2(670, 232)
	text_box.add_theme_font_override("normal_font", serif)
	text_box.add_theme_font_size_override("normal_font_size", 17)
	text_box.add_theme_color_override("default_color", WHITE)
	text_box.add_theme_constant_override("line_separation", 4)
	text_box.selection_enabled = true
	add_child(btn_patron)
	btn_patron.position = Vector2(126, 514)
	btn_patron.size = Vector2(324, 46)
	Dashboard.crimson(btn_patron)
	btn_patron.add_theme_font_override("font", serif)
	btn_patron.add_theme_font_size_override("font_size", 17)
	btn_patron.pressed.connect(func():
		hide()
		dismissed.emit(true)
	)
	add_child(btn_depart)
	btn_depart.position = Vector2(472, 514)
	btn_depart.size = Vector2(324, 46)
	Dashboard.skin(btn_depart)
	btn_depart.add_theme_font_override("font", serif)
	btn_depart.add_theme_font_size_override("font_size", 17)
	btn_depart.text = "Step Out Into the Wilds"
	btn_depart.pressed.connect(func():
		hide()
		dismissed.emit(false)
	)
	hide()

func open(snapshot: Dictionary):
	var story: Dictionary = snapshot.get("story", {})
	campaign_title = str(story.get("title", "Lantern Reach"))
	tavern_name = str(story.get("tavern", "The Lantern & Oar"))
	var npcs: Array = snapshot.get("npcs", [])
	patron_name = str(npcs[0].name) if npcs else ""
	btn_patron.text = "Speak With " + patron_name if patron_name else "Hear the Patron Out"
	text_box.clear()
	var entry: String = snapshot.journal[0] if snapshot.get("journal", []) else ""
	var lines := entry.split("\n")
	for i in lines.size():
		var line: String = lines[i]
		if i == 0 and line.begins_with("Chapter I"):
			continue
		if line.begins_with("“"):
			text_box.push_color(GOLD)
			text_box.add_text(line + "\n")
			text_box.pop()
		else:
			text_box.add_text(line + "\n")
	show()
	queue_redraw()

func _process(dt):
	if visible and not DisplayServer.get_name().to_lower().contains("headless"):
		clock += dt
		queue_redraw()

func _draw():
	# Dimmed candlelit backdrop over the map
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.04, 0.03, 0.02, 0.84))
	# Ornate dark-walnut folio card
	var card := Rect2(86, 22, 750, 562)
	draw_rect(card, Color("18120e"))
	draw_rect(card, Color("8a6a3f"), false, 2.0)
	draw_rect(card.grow(-6), Color("4f3b24"), false, 1.0)
	for corner in [card.position + Vector2(10, 10), Vector2(card.end.x - 10, card.position.y + 10), Vector2(card.position.x + 10, card.end.y - 10), card.end - Vector2(10, 10)]:
		draw_circle(corner, 2.5, GOLD)
	# Painted Candlelit Tavern Vignette (top of folio)
	var art := Rect2(126, 42, 670, 152)
	draw_rect(art, Color("130d0a"))
	# Warm hearthfire glow radiating from the fireplace
	var flicker := 0.85 + 0.15 * sin(clock * 7.5)
	var hearth := Vector2(246, 156)
	for r in [165, 120, 82, 48]:
		draw_circle(hearth, r, Color(0.95, 0.52, 0.18, 0.07 * flicker))
	# Timber beams & dark wainscoting
	draw_rect(Rect2(art.position.x, art.position.y, art.size.x, 16), Color("241912"))
	for bx in [186, 366, 546, 726]:
		draw_rect(Rect2(bx, art.position.y, 12, art.size.y), Color("1e1510"))
	# Stone fireplace arch & crackling logs
	draw_rect(Rect2(196, 86, 100, 108), Color("2a2320"))
	draw_rect(Rect2(188, 80, 116, 10), Color("3c322c"))
	draw_rect(Rect2(214, 118, 64, 76), Color("0d0908"))
	# Crackling fire tongues
	draw_colored_polygon(PackedVector2Array([Vector2(226, 186), Vector2(236, 146 - 5 * flicker), Vector2(246, 162), Vector2(256, 138 - 6 * flicker), Vector2(268, 186)]), Color("d45020"))
	draw_colored_polygon(PackedVector2Array([Vector2(234, 186), Vector2(246, 154 - 4 * flicker), Vector2(258, 186)]), Color("f7b854"))
	draw_line(Vector2(222, 186), Vector2(270, 180), Color("3b2416"), 5)
	# Rain-streaked mullioned tavern window on the right
	var win := Rect2(616, 68, 104, 78)
	draw_rect(win, Color("131b26"))
	for i in 10:
		var rx := win.position.x + 8 + (i * 11) % 90
		draw_line(Vector2(rx, win.position.y + 6), Vector2(rx - 4, win.end.y - 6), Color("536c8244"), 1.2)
	draw_rect(win, Color("3c2b1f"), false, 4)
	draw_line(Vector2(win.get_center().x, win.position.y), Vector2(win.get_center().x, win.end.y), Color("3c2b1f"), 3)
	draw_line(Vector2(win.position.x, win.get_center().y), Vector2(win.end.x, win.get_center().y), Color("3c2b1f"), 3)
	# Wrought-iron chandelier with flickering beeswax candles
	var chan := Vector2(462, 86)
	draw_line(Vector2(chan.x, art.position.y), chan, Color("292320"), 3)
	draw_line(chan - Vector2(64, 0), chan + Vector2(64, 0), Color("362e2a"), 4)
	for cx in [-54, -18, 18, 54]:
		draw_rect(Rect2(chan.x + cx - 3, chan.y - 12, 6, 12), Color("e6d7b8"))
		draw_circle(Vector2(chan.x + cx, chan.y - 16), 14 * flicker, Color("ffb3471f"))
		draw_circle(Vector2(chan.x + cx, chan.y - 15), 3, Color("ffe19c"))
	# Scarred oak tavern table with pewter tankards & rolled map
	draw_rect(Rect2(342, 166, 260, 28), Color("302016"))
	draw_line(Vector2(342, 166), Vector2(602, 166), Color("61442c"), 2)
	# Pewter tankards
	for tx in [382, 412, 548]:
		draw_rect(Rect2(tx, 150, 12, 16), Color("707578"))
		draw_rect(Rect2(tx + 12, 153, 4, 9), Color("585d60"), false, 1.5)
	# Parchment & wax seal on table
	draw_rect(Rect2(448, 158, 56, 10), Color("dec99e"))
	draw_circle(Vector2(492, 163), 3.5, Color("8c271e"))
	# Vignette brass frame
	draw_rect(art, Color("7d5f39"), false, 1.5)
	# Chapter Heading & Tavern Banner
	draw_string(serif, Vector2(126, 224), "CHAPTER I   ·   " + tavern_name.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, 670, 13, MUTED)
	draw_string(serif, Vector2(126, 250), campaign_title, HORIZONTAL_ALIGNMENT_CENTER, 670, 26, GOLD)
	draw_line(Vector2(246, 258), Vector2(676, 258), Color("6e5435"), 1.0)
	draw_colored_polygon(PackedVector2Array([Vector2(461, 254), Vector2(465, 258), Vector2(461, 262), Vector2(457, 258)]), GOLD)
