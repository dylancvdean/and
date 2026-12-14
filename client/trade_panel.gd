extends PanelContainer

# BG3-Style Trade Panel: shows NPC wares (generated lazily on trade intent)
# alongside the active character's pack, with authoritative /buy and /sell actions.

signal buy_requested(npc_id: String, item_id: String)
signal sell_requested(npc_id: String, item_id: String)
signal trade_closed()

const GOLD = Color("d8a95a")
const WHITE = Color("efe4cb")

var header := Label.new()
var purse := Label.new()
var close_btn := Button.new()
var wares_box := VBoxContainer.new()
var pack_box := VBoxContainer.new()
var current_npc_id := ""

func _init():
	visible = false
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	add_child(root)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_theme_color_override("font_color", GOLD)
	purse.add_theme_color_override("font_color", WHITE)
	close_btn.text = "Close"
	close_btn.pressed.connect(func():
		visible = false
		trade_closed.emit())
	top.add_child(header)
	top.add_child(purse)
	top.add_child(close_btn)
	root.add_child(top)

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 14)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(cols)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var lh := Label.new()
	lh.text = "Wares for Sale"
	lh.add_theme_color_override("font_color", GOLD)
	left.add_child(lh)
	var lscroll := ScrollContainer.new()
	lscroll.custom_minimum_size = Vector2(280, 320)
	lscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	wares_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lscroll.add_child(wares_box)
	left.add_child(lscroll)
	cols.add_child(left)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var rh := Label.new()
	rh.text = "Your Pack (Sell 50%)"
	rh.add_theme_color_override("font_color", GOLD)
	right.add_child(rh)
	var rscroll := ScrollContainer.new()
	rscroll.custom_minimum_size = Vector2(280, 320)
	rscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pack_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rscroll.add_child(pack_box)
	right.add_child(rscroll)
	cols.add_child(right)

func render_trade(data: Dictionary) -> void:
	if data.is_empty():
		visible = false
		return
	visible = true
	current_npc_id = str(data.get("npc_id", ""))
	header.text = "Trade  ·  %s (%s)" % [str(data.get("npc_name", "Merchant")), str(data.get("npc_role", "Local")).capitalize()]
	var gold := int(data.get("gold_gp", 0))
	purse.text = "Purse: %d gold crowns" % gold
	_clear(wares_box)
	_clear(pack_box)
	var wares: Array = data.get("wares", [])
	if wares.is_empty():
		var empty := Label.new()
		empty.text = "No wares left."
		wares_box.add_child(empty)
	for w in wares:
		var row := HBoxContainer.new()
		var lbl := Label.new()
		lbl.text = "%s (%.1f lb)" % [str(w.name), float(w.weight)]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var btn := Button.new()
		var price := int(w.price)
		btn.text = "Buy · %d gp" % price
		btn.disabled = gold < price
		var wid: String = str(w.id)
		btn.pressed.connect(func(): buy_requested.emit(current_npc_id, wid))
		row.add_child(lbl)
		row.add_child(btn)
		wares_box.add_child(row)
	var pack: Array = data.get("pack", [])
	if pack.is_empty():
		var pempty := Label.new()
		pempty.text = "Your pack is empty."
		pack_box.add_child(pempty)
	for p in pack:
		var row := HBoxContainer.new()
		var lbl := Label.new()
		lbl.text = "%s (%.1f lb)" % [str(p.name), float(p.weight)]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var btn := Button.new()
		btn.text = "Sell · +%d gp" % int(p.price)
		var pid: String = str(p.id)
		btn.pressed.connect(func(): sell_requested.emit(current_npc_id, pid))
		row.add_child(lbl)
		row.add_child(btn)
		pack_box.add_child(row)

static func _clear(box: Container) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()
