extends Node2D

signal command(action: String, target: String, tile: int, revision: int)
signal browse(before: int, query: String)
signal leave_requested()
signal settled

const Grid = preload("res://game/board.gd")
const Dashboard = preload("res://client/dashboard.gd")
const History = preload("res://client/history.gd")
const Speech = preload("res://client/speech.gd")
const Prologue = preload("res://client/prologue.gd")
const Ambience = preload("res://client/ambience.gd")
const Assets = preload("res://client/assets.gd")
const Props = preload("res://client/props.gd")
const Loom = preload("res://client/loom.gd")
const DiceTray = preload("res://client/dice_tray.gd")
const PaperDoll = preload("res://client/paper_doll.gd")
const DialogueStage = preload("res://client/dialogue_stage.gd")
const LoomTree = preload("res://client/loom_tree.gd")
const World25D = preload("res://client/world_25d.gd")
const TradePanel = preload("res://client/trade_panel.gd")
const SURFACE_COLORS = {
	"fire": Color("ff5a1f88"),
	"oil": Color("2a231c99"),
	"water": Color("3b82c477"),
	"ice": Color("9ce3ff88"),
	"poison": Color("58b84780"),
	"acid": Color("a6e22e80"),
	"web": Color("d9d9d977")
}
const LABELS = {"keeper":"Keeper", "gate":"Tide gate", "relic":"Pearl"}
const HELP = {
	"renew":"Spend a slot to heal the weakest ally for 2d8 + 2.",
	"volley":"Spend focus to deal 2d6 + DEX modifier damage.",
	"draught":"Consume a draught to recover one focus.",
	"challenge":"Start a turn-based encounter.",
	"explore":"Look for a discovery in this location.",
	"rest":"Recover health and focus.",
	"short_rest":"Spend a hit die to recover health.",
	"ward":"Spend a spell slot to protect your party.",
	"shimmer":"Spend a spell slot to deal guaranteed magic damage.",
	"inspect":"Examine the object at your feet.",
	"light":"Light this object.",
	"dim":"Dim this light.",
	"equip":"Wear the charm from your pack.",
	"unequip":"Return your charm to your pack.",
	"potion":"Consume a tonic to restore health.",
	"attack":"Attempt to damage your foe.",
	"advance":"Approach the foe automatically and end your turn.",
	"jump":"Choose a landing hex. Amber requires Athletics; take two level steps first for a running jump.",
	"climb":"Choose an adjacent climbable edge. Climbing costs extra movement.",
	"guard":"Defend yourself this round.",
	"pass":"End your turn without guarding.",
	"mend":"Spend focus to heal.",
	"burst":"Cast a burst of magic.",
	"rally":"Spend focus to rally the party and clear fear.",
	"shove":"Athletics check to knock an adjacent foe prone (melee advantage).",
	"push":"Athletics check to push an adjacent foe one hex away, including off ledges.",
	"disengage":"Slip away safely without provoking opportunity attacks.",
	"stabilize":"Stop an adjacent ally's death saves. Healers also restore 1 HP.",
	"bless":"Spend a spell slot to grant allies +1d4 to attacks and saves.",
	"frostbite":"Spend a spell slot for 2d6 cold damage and chill the foe.",
	"mark":"Spend focus to mark a foe for +1d6 bonus weapon damage.",
	"antitoxin":"Clear Poisoned/Frightened and restore 1d4 HP.",
	"smoke":"Shatter a smoke vial to become Warded and Disengaged.",
	"oil":"Coat arms in whetstone oil (+2 attack damage until long rest).",
	"phial":"Hurl a starlight phial for 2d4 + 2 radiant damage to all foes.",
	"sneak":"Spend focus for a Sneak Attack (+2d6 precision damage; advantage if flanking/prone).",
	"smite":"Spend focus for Divine Smite (2d8 + STR radiant damage and become Blessed).",
	"firebolt":"Spend a spell slot for 2d10 fire damage and ignite the foe (Burning).",
	"entangle":"Spend a spell slot to restrain the foe in briars (speed 0, advantage to hit).",
	"radiance":"Spend a spell slot for 2d6 radiant damage and heal the weakest ally 1d6.",
	"flee":"Retreat from the encounter."
}
const GOLD = Color("d8a95a")
const INK = Color("19130f")
const WHITE = Color("efe4cb")
const SEA = Color("9fb89a")
var snapshot := {}
var selected := ""
var hover := -1
var pawn := Vector2.ZERO
var moving_pawns := {}
var tween: Tween
var mover := ""
var pending := []
var journal := RichTextLabel.new()
var input := LineEdit.new()
var hint := Label.new()
var objective := Label.new()
var quick := Button.new()
var speak := Button.new()
var waiting := true
var actor := "host"
var audio := Speech.new()
var ambience := Ambience.new()
var prologue := Prologue.new()
var prologue_seen := false
var sound_btn: Button
var dashboard := Dashboard.new()
var history := History.new()
var loom := Loom.new()
var dice_tray := DiceTray.new()
var paper_doll := PaperDoll.new()
var dialogue_stage := DialogueStage.new()
var loom_tree := LoomTree.new()
var trade_panel := TradePanel.new()
var view_25d_box: SubViewportContainer
var world_25d
var btn_25d: Button
var stream_preview := ""
var last_dice_entry := ""
const Glyph = preload("res://client/glyph.gd")
const PartyRules = preload("res://game/party.gd")
const PAGES = {KEY_P:"Party",KEY_M:"Region",KEY_J:"History",KEY_K:"Loom",KEY_V:"Voices",KEY_I:"Party"}
var rail := VBoxContainer.new()
var initiative := HBoxContainer.new()
var nearby := VBoxContainer.new()
var tools := HBoxContainer.new()
var submit := Button.new()
var filters := HBoxContainer.new()
var channel := "All"
var show_labels := false
var serif := SystemFont.new()
var ops := GridContainer.new()
var op_scroll := ScrollContainer.new()
var nav := HBoxContainer.new()
var menu := Button.new()
var confirm_leave := ConfirmationDialog.new()
var world := {}
var party := {}
var combat := {}
var foes := {}
var focus := ""
var local_npc := {}
var destination := ""
var court := true
var story := {}
var textures := {}
var reachable := []
var in_range := []
var preview := []
var traversal := ""
var labels := []
var occupied := []
var hits := []
var context := PanelContainer.new()
var primary := ""
var half_width := 42.0
var radius := 36.0
const MAP_CENTER := Vector2(498,365)
const MAP_RECT := Rect2(0,54,922,608)
var centers: Array[Vector2] = []
var terrain := []
var fit_scale := 1.0
var map_scale := 1.0
var pan := Vector2.ZERO
var dragging := false
var right_press_pos := Vector2.ZERO
var right_dragged := false
var zoom_controls := HBoxContainer.new()
var clock := 0.0
var floaters := []
var vfx := []
var seen_set := {}
var lit_set := {}
const VERBS = {"take":"Take pearl","open":"Open gate","salvage":"Take rope","rig":"Rig winch","hear_bell":"Listen","light":"Light lamp","dim":"Dim lamp"}

func place(control: Control, x, y, w, h, size := 16):
	add_child(control)
	control.position = Vector2(x,y)
	control.size = Vector2(w,h)
	control.add_theme_font_size_override("font_size",size)
	control.add_theme_color_override("font_color",WHITE)

func button(control: Button, title: String, x, w, callback):
	place(control,x,695,w,36,14)
	control.text = title
	control.pressed.connect(callback)
	Dashboard.compact(control)

func push_button(parent, title: String, callback, tooltip := ""):
	var control := Button.new()
	control.text = title
	control.clip_text = true
	control.tooltip_text = tooltip if tooltip else title
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.pressed.connect(callback)
	Dashboard.compact(control)
	parent.add_child(control)

func contextual(item: Dictionary, op: String) -> String:
	if item.id.begins_with("site_") or story:
		return op.capitalize()
	if item.id == "gate" and op == "open":
		return "Use pearl" if snapshot.inventory else "Force gate"
	return VERBS.get(op,op.capitalize())

func choose(action: String, cell: int):
	context.hide()
	if action:
		send(action)
	else:
		walk(cell)

func npc_at(cell: int) -> Dictionary:
	for npc in snapshot.get("npcs", []):
		if int(npc.get("at", -1)) == cell:
			return npc
	return {}

func active_npc() -> Dictionary:
	var here := npc_at(snapshot.get("at", -1))
	return here if not here.is_empty() else local_npc

func pick(cell: int) -> bool:
	context.hide()
	var group := VBoxContainer.new()
	for item in snapshot.get("interactions",[]):
		if item.at != cell:
			continue
		var heading := Label.new()
		heading.text = item.label
		heading.clip_text = true
		heading.add_theme_color_override("font_color",GOLD)
		group.add_child(heading)
		for op in item.ops:
			push_button(group,contextual(item,op),choose.bind("/use %s %s" % [item.id,op],cell))
	if cell == snapshot.get("at",-1) and destination:
		push_button(group,"Travel together",choose.bind("/travel "+destination,cell))
	var npc := npc_at(cell)
	if not npc.is_empty():
		var npc_head := Label.new()
		npc_head.text = npc.name + " · " + npc.role.capitalize()
		npc_head.clip_text = true
		npc_head.add_theme_color_override("font_color",GOLD)
		group.add_child(npc_head)
		if cell == snapshot.get("at",-1):
			push_button(group,"Greet",choose.bind("/talk "+npc.id,cell))
			push_button(group,"Trade",choose.bind("/trade "+npc.id,cell))
			push_button(group,"Dialogue Stage",func():
				context.hide()
				open_dialogue_stage(npc))
			push_button(group,"Ask their story",choose.bind("Who are you and what do you want?",cell))
			push_button(group,"Ask for rumors & leads",choose.bind("What rumors or clues have you heard nearby?",cell))
			push_button(group,"Pledge your aid",choose.bind("We swear to help—thank you for trusting us.",cell))
		elif can_walk(cell):
			push_button(group,"Walk to " + npc.name,choose.bind("",cell))
	for pid in party:
		if pid == actor:
			continue
		var m: Dictionary = party[pid]
		if m.get("site", world.get("id", "")) == world.get("id", "") and int(m.get("at", -1)) == cell:
			var phead := Label.new()
			phead.text = "%s · %s" % [m.name, m.role]
			phead.clip_text = true
			phead.add_theme_color_override("font_color",SEA)
			group.add_child(phead)
			var comp_info: Dictionary = snapshot.get("companions", {}).get(pid, {})
			var cchoices: Dictionary = comp_info.get("choices", {})
			if cchoices.is_empty():
				push_button(group,"Talk to " + m.name,choose.bind("/companion %s check_in" % pid, cell))
			else:
				for ck in cchoices:
					push_button(group,str(cchoices[ck]),choose.bind("/companion %s %s" % [pid, ck], cell))
			if pid in snapshot.get("switchable", []):
				push_button(group,"Control " + m.name,choose.bind("/switch " + pid, cell))
	if not group.get_child_count():
		group.free()
		return false
	if can_walk(cell):
		push_button(group,"Walk here",choose.bind("",cell))
	for child in context.get_children():
		context.remove_child(child)
		child.queue_free()
	context.add_child(group)
	context.show()
	context.reset_size()
	var point := pos(cell)
	context.position = Vector2(clampf(point.x+34 if point.x < 615 else point.x-220,78,730),clampf(point.y-60,60,maxf(60,656-context.size.y)))
	return true

func toggle_panel(page: String):
	context.hide()
	cancel_preview()
	if page == "Gear":
		dashboard.hide()
		history.hide()
		loom.hide()
		loom_tree.hide()
		paper_doll.visible = not paper_doll.visible
		if paper_doll.visible and snapshot.has("v5_snap"):
			ambience.play_page()
			paper_doll.render_actor(snapshot.v5_snap, actor)
		return
	if page == "Tree":
		dashboard.hide()
		history.hide()
		loom.hide()
		paper_doll.hide()
		loom_tree.visible = not loom_tree.visible
		if loom_tree.visible and snapshot.has("v5_snap"):
			ambience.play_page()
			loom_tree.render_tree(snapshot.v5_snap.get("loom_tree", {}))
		return
	paper_doll.hide()
	loom_tree.hide()
	if page == "Loom":
		dashboard.hide()
		history.hide()
		if loom.visible:
			loom.hide()
		elif snapshot.get("can_loom", false):
			ambience.play_page()
			loom.show_page(snapshot)
		return
	loom.hide()
	if page == "History":
		dashboard.hide()
		if history.visible:
			history.hide()
		else:
			ambience.play_page()
			history.show_page(snapshot,actor)
		return
	history.hide()
	if dashboard.visible and dashboard.page == page:
		dashboard.hide()
	elif not party.is_empty() and actor in party:
		ambience.play_page()
		dashboard.show_page(page,snapshot,actor,audio)

func _ready():
	context.hide()
	context.custom_minimum_size.x = 184
	context.add_theme_stylebox_override("panel",Dashboard.style(INK,10))
	add_child(context)
	place(menu,843,10,67,34)
	menu.text = "Menu"
	menu.disabled = waiting
	Dashboard.compact(menu)
	menu.pressed.connect(leave)
	confirm_leave.title = "Return to menu?"
	confirm_leave.dialog_text = "Leaving this game will disconnect the other players.\nYour last completed turn is saved."
	confirm_leave.ok_button_text = "Leave game"
	confirm_leave.confirmed.connect(func():
		if not waiting:
			leave_requested.emit()
	)
	add_child(confirm_leave)
	place(nav,248,10,434,34)
	nav.add_theme_constant_override("separation",4)
	for page in ["Party","Gear","Region","History","Loom","Tree","Voices"]:
		var hk = PAGES.find_key(page)
		var tip: String = page + ("  [" + OS.get_keycode_string(hk) + "]" if hk != null else "")
		push_button(nav,page,toggle_panel.bind(page),tip)
	nav.hide()
	place(zoom_controls,688,10,148,34)
	zoom_controls.add_theme_constant_override("separation",4)
	push_button(zoom_controls,"−",zoom_at.bind(0.75,MAP_CENTER),"Zoom out")
	push_button(zoom_controls,"Fit",fit_map,"Show the full map")
	push_button(zoom_controls,"+",zoom_at.bind(1.333,MAP_CENTER),"Zoom in")
	btn_25d = Button.new()
	btn_25d.text = "2.5D"
	btn_25d.tooltip_text = "Toggle optional 2.5D isometric viewport"
	Dashboard.compact(btn_25d)
	btn_25d.pressed.connect(toggle_25d)
	zoom_controls.add_child(btn_25d)
	sound_btn = Button.new()
	sound_btn.text = "♪"
	sound_btn.tooltip_text = "Toggle ambient sound & SFX"
	Dashboard.compact(sound_btn)
	sound_btn.pressed.connect(func():
		var on := ambience.toggle()
		sound_btn.text = "♪" if on else "✕"
		sound_btn.add_theme_color_override("font_color",GOLD if on else Color("756758"))
	)
	zoom_controls.add_child(sound_btn)
	zoom_controls.hide()
	serif.font_names = PackedStringArray(["Palatino","Georgia","Baskerville","Times New Roman","Liberation Serif"])
	place(rail,9,75,62,0)
	place(initiative,95,62,800,32)
	initiative.alignment = BoxContainer.ALIGNMENT_CENTER
	initiative.mouse_filter = Control.MOUSE_FILTER_IGNORE
	place(op_scroll,227,706,478,90)
	op_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	op_scroll.add_child(ops)
	ops.add_theme_constant_override("h_separation",2)
	place(nearby,0,706,0,72)
	nearby.add_theme_constant_override("separation",1)
	place(tools,714,706,200,72)
	tools.add_theme_constant_override("separation",2)
	place(objective,230,663,679,27,14)
	objective.clip_text = true
	objective.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	objective.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	place(filters,939,56,325,30)
	for tab in ["All","Story","Table"]:
		push_button(filters,tab,filter_log.bind(tab))
	place(journal,939,98,325,514)
	journal.add_theme_font_override("normal_font",serif)
	journal.add_theme_font_override("bold_font",serif)
	journal.add_theme_font_size_override("normal_font_size",16)
	journal.add_theme_font_size_override("bold_font_size",16)
	journal.add_theme_color_override("default_color",WHITE)
	journal.add_theme_constant_override("line_separation",4)
	journal.selection_enabled = true
	place(hint,939,627,325,64,14)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_color_override("font_color",GOLD)
	button(quick,"Talk to keeper",939,177,interact)
	quick.tooltip_text = "Context action  [E]"
	button(speak,"Ask the DM",1122,142,ask)
	place(input,939,741,278,44)
	button(submit,"➜",1221,43,func(): send(input.text))
	Dashboard.crimson(submit)
	submit.position.y = 741
	submit.size.y = 44
	submit.tooltip_text = "Submit  [Enter]"
	input.placeholder_text = "Declare your deed…"
	input.max_length = 500
	input.text_submitted.connect(send)
	var box := Dashboard.style(Color("0e0b09"),10,Color("6e5435"))
	box.content_margin_left = 12
	input.add_theme_stylebox_override("normal",box)
	add_child(ambience)
	add_child(dashboard)
	add_child(history)
	add_child(loom)
	dice_tray.position = Vector2(320, 200)
	dice_tray.size = Vector2(280, 290)
	dice_tray.z_index = 60
	dice_tray.add_theme_stylebox_override("panel", Dashboard.style(INK, 12, GOLD))
	add_child(dice_tray)
	paper_doll.visible = false
	paper_doll.position = Vector2(180, 90)
	paper_doll.size = Vector2(560, 480)
	paper_doll.z_index = 45
	paper_doll.add_theme_stylebox_override("panel", Dashboard.style(INK, 12, GOLD))
	paper_doll.equip_requested.connect(func(_aid: String, item_id: String, slot: String):
		send("/equip %s%s" % [item_id, " " + slot if slot else ""]))
	paper_doll.autopilot_toggled.connect(func(aid: String, on: bool):
		send("/autopilot %s %s" % [aid, "on" if on else "off"]))
	add_child(paper_doll)
	dialogue_stage.visible = false
	dialogue_stage.position = Vector2(150, 340)
	dialogue_stage.size = Vector2(620, 310)
	dialogue_stage.z_index = 50
	dialogue_stage.add_theme_stylebox_override("panel", Dashboard.style(INK, 12, GOLD))
	dialogue_stage.angle_chosen.connect(func(angle: Dictionary):
		var nid := dialogue_stage.current_npc_id
		var sk := str(angle.get("skill", ""))
		var dc := int(angle.get("dc", 12))
		var txt := str(angle.get("text", "Tell me more."))
		dialogue_stage.visible = false
		if not sk.is_empty():
			send("/dialogue_check %s %s %d %s" % [nid, sk, dc, txt])
		else:
			send(txt))
	dialogue_stage.line_submitted.connect(func(txt: String):
		dialogue_stage.visible = false
		send(txt))
	add_child(dialogue_stage)
	loom_tree.visible = false
	loom_tree.position = Vector2(220, 120)
	loom_tree.size = Vector2(460, 360)
	loom_tree.z_index = 45
	loom_tree.add_theme_stylebox_override("panel", Dashboard.style(INK, 12, GOLD))
	add_child(loom_tree)
	trade_panel.visible = false
	trade_panel.position = Vector2(140, 120)
	trade_panel.size = Vector2(640, 440)
	trade_panel.z_index = 55
	trade_panel.add_theme_stylebox_override("panel", Dashboard.style(INK, 12, GOLD))
	trade_panel.buy_requested.connect(func(nid: String, iid: String):
		send("/buy %s %s" % [nid, iid]))
	trade_panel.sell_requested.connect(func(nid: String, iid: String):
		send("/sell %s %s" % [nid, iid]))
	trade_panel.trade_closed.connect(func():
		send("/trade_close"))
	add_child(trade_panel)
	add_child(prologue)
	prologue.dismissed.connect(func(meet_patron: bool):
		ambience.play_page()
		if meet_patron and local_npc and not waiting:
			if local_npc.at == snapshot.at:
				send("/talk " + local_npc.id)
			else:
				walk(local_npc.at)
	)
	for panel in [dashboard,history,loom,prologue]:
		panel.visibility_changed.connect(func():
			var open := dashboard.visible or history.visible or loom.visible or prologue.visible
			for group in [ops,tools,nearby,rail,initiative]:
				for control in group.get_children():
					control.disabled = open or waiting
		)
	history.requested.connect(send)
	history.browse.connect(browse.emit)
	loom.requested.connect(send)
	dashboard.requested.connect(send)
	dashboard.walk.connect(walk)

func leave():
	if waiting:
		return
	if snapshot.get("hosting",false):
		confirm_leave.popup_centered()
	else:
		leave_requested.emit()

func status(message, keep_loom := false):
	cancel_preview()
	dragging = false
	for button_control in zoom_controls.get_children():
		button_control.disabled = true
	hint.text = message
	waiting = true
	menu.disabled = true
	confirm_leave.hide()
	context.hide()
	submit.disabled = true
	for group in [ops,tools,rail,initiative,nearby]:
		for control in group.get_children():
			control.disabled = true
	dashboard.hide()
	history.hide()
	if not keep_loom:
		loom.hide()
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
	if primary:
		send(primary)
	elif combat:
		for foe in foes.values():
			if foe.id != focus:
				change_target(foe)
				break
	elif not active_npc().is_empty() and int(active_npc().at) == snapshot.at:
		send("/talk " + active_npc().id)
	elif destination:
		send("/travel "+destination)
	elif local_npc and not selected:
		walk(local_npc.at)
	elif not court:
		toggle_panel("Region")
	else:
		send({"gate":"Open the gate", "relic":"Take the pearl"}.get(selected,"Talk to the keeper"))

func send(action):
	context.hide()
	if snapshot and not waiting and not action.strip_edges().is_empty():
		if action == input.text:
			input.clear()
			input.release_focus()
		var keep_loom: bool = loom.visible and (action in ["/loom","/loom_history"] or action.begins_with("/guide ") or action.begins_with("/model_config "))
		status("Weaving branches…" if action == "/loom" else "Waiting for the table…", keep_loom)
		command.emit(action,"" if action.begins_with("/") else selected,-1,snapshot.get("revision",snapshot.turn))

func select_traversal(op: String):
	traversal = "" if traversal == op else op
	cancel_preview()
	hint.text = HELP[op] if traversal else "Choose an action."

func traversal_tiles() -> Array:
	if traversal == "jump":
		return snapshot.get("jumps",{}).keys()
	return snapshot.get("climbs",[]) if traversal == "climb" else []

func center_on(cell: int):
	var scale_to := maxf(map_scale,1.1)
	set_camera(scale_to,-centers[cell]*scale_to)

func toggle_labels():
	show_labels = not show_labels
	tools.get_child(1).active = show_labels
	tools.get_child(1).queue_redraw()
	queue_redraw()

func glyph_button(parent, id: String, title: String, key: String, help: String, callback):
	var tile := Glyph.new()
	tile.glyph = id
	tile.caption = title
	tile.hotkey = key
	tile.tooltip_text = "%s  [%s]\n%s" % [title,key,help]
	tile.custom_minimum_size = Vector2(65,72)
	tile.pressed.connect(callback)
	parent.add_child(tile)
	return tile

func refresh_roster():
	for id in party:
		var m = party[id]
		var tile := Glyph.new()
		tile.member = m
		tile.active = id == (snapshot.current if combat else actor)
		var switchable: bool = snapshot.get("can_switch",false) and id != actor and id in snapshot.switchable
		var site: String = m.get("site",world.id)
		tile.tooltip_text = "%s  ·  %s %d%s\n%s • Hex %d\n%s" % [m.name,m.role,m.level,"  ·  AI" if m.ai else "",snapshot.get("sites",{}).get(site,site),m.at,"Take control  [Tab]" if switchable else ("Center camera" if site == world.id else "At another site")]
		tile.custom_minimum_size = Vector2(62,80)
		if switchable:
			tile.pressed.connect(send.bind("/switch " + id))
		elif site == world.id:
			tile.pressed.connect(center_on.bind(m.at))
		rail.add_child(tile)
	initiative.visible = not combat.is_empty()
	if not combat:
		return
	var roster := party.duplicate()
	for foe in foes.values():
		roster[foe.get("id",focus)] = foe
	var order: Array = combat.get("order",[]).duplicate()
	for id in roster:
		if id not in order and id not in party:
			order.append(id)
	for id in order:
		if id not in roster:
			continue
		var unit = roster[id]
		var chip := Button.new()
		Dashboard.compact(chip)
		chip.clip_text = true
		chip.custom_minimum_size.x = minf(155,785.0/order.size()-4)
		chip.text = ("▶ " if id == snapshot.current else "") + unit.name + "  " + str(unit.hp)
		chip.tooltip_text = "%s  ·  %d/%d HP" % [unit.name,unit.hp,unit.max_hp]
		chip.add_theme_color_override("font_color",GOLD if id == snapshot.current else (SEA if id in party else Color("ffa397")))
		if id == focus:
			chip.get_theme_stylebox("normal").border_color = GOLD
		if id in party or id == focus or actor != snapshot.current:
			chip.pressed.connect(center_on.bind(unit.at))
		else:
			chip.pressed.connect(change_target.bind(unit))
		initiative.add_child(chip)

func locate(cell: int):
	if not MAP_RECT.grow(-65).has_point(pos(cell)):
		fit_map()
	hover = cell
	preview = path_to(cell)
	pick(cell)
	queue_redraw()

func refresh_nearby(count: int):
	nearby.position.x = 231 + count*68
	nearby.size.x = maxf(0,701-nearby.position.x)
	if count > 4:
		return
	var steps := Grid.distances(snapshot.scene,snapshot.at)
	var items: Array = []
	if combat:
		items = foes.values()
	else:
		for item in snapshot.get("interactions",[]):
			if item.at in steps and item.ops:
				items.append(item)
		items.sort_custom(func(a,b): return steps[a.at] < steps[b.at])
	for item in items.slice(0,3):
		var entry := Button.new()
		Dashboard.compact(entry)
		entry.clip_text = true
		entry.alignment = HORIZONTAL_ALIGNMENT_LEFT
		entry.add_theme_font_size_override("font_size",13)
		for mode in ["normal","hover","pressed","focus","disabled"]:
			var frame := entry.get_theme_stylebox(mode)
			frame.content_margin_top = 1
			frame.content_margin_bottom = 1
		if combat:
			entry.text = "%d/%d   %s" % [item.hp,item.max_hp,item.name]
			entry.add_theme_color_override("font_color",GOLD if item.get("id",focus) == focus else WHITE)
			if item.get("id",focus) == focus or snapshot.current != actor:
				entry.pressed.connect(center_on.bind(item.at))
			else:
				entry.pressed.connect(change_target.bind(item))
		else:
			entry.text = "%02d   ·   %s" % [steps[item.at],item.label]
			entry.pressed.connect(locate.bind(item.at))
		entry.tooltip_text = entry.text
		nearby.add_child(entry)

func _present_dice_from_log(entry: String) -> void:
	var rx := RegEx.new()
	rx.compile("d20 \\((\\d+)\\) \\+ (\\-?\\d+) vs (DC|AC) (\\d+)")
	var m := rx.search(entry)
	if not m:
		return
	var die := int(m.get_string(1))
	var mod := int(m.get_string(2))
	var target_val := int(m.get_string(4))
	var skill := "Check"
	var sk_rx := RegEx.new()
	sk_rx.compile("\\(([A-Za-z ]+) · d20")
	var sk_m := sk_rx.search(entry)
	if sk_m:
		skill = sk_m.get_string(1).strip_edges()
	else:
		var paren_rx := RegEx.new()
		paren_rx.compile("\\(([A-Za-z ]+)\\) d20")
		var pm := paren_rx.search(entry)
		if pm:
			skill = pm.get_string(1).strip_edges()
	var mode := "advantage" if "(advantage)" in entry else ("disadvantage" if "(disadvantage)" in entry else "normal")
	var ok := (die == 20) or (die != 1 and (die + mod) >= target_val)
	if "Critical Failure" in entry or "misses " in entry or "— Failure" in entry:
		ok = false
	elif "Critical Success" in entry or "Critical Hit" in entry or "hits " in entry or "— Success" in entry:
		ok = true
	var actor_name := str(party.get(actor, {}).get("name", "Hero"))
	dice_tray.present_roll({
		"actor_name": actor_name,
		"skill": skill,
		"dc": target_val,
		"die": die,
		"mode": mode,
		"bonuses": [{"label": "%+d Mod" % mod, "value": mod}],
		"success": ok
	}, false)

func refresh_actions():
	for group in [ops,tools,rail,initiative,nearby]:
		for child in group.get_children():
			group.remove_child(child)
			child.queue_free()
	submit.disabled = false
	refresh_roster()
	var actions: Array = snapshot.get("actions",[]).duplicate()
	actions = actions.filter(func(op): return op not in snapshot.get("party_orders",{}))
	if snapshot.get("can_ai",false):
		actions.append("ai")
	ops.columns = maxi(1,actions.size())
	op_scroll.scroll_horizontal = 0
	for op in actions:
		var index := ops.get_child_count()
		var key := str((index+1)%10) if index < 10 else ""
		var caption: String = {"short_rest":"Short rest","potion":"Tonic","ai":"AI turn","smoke":"Smoke vial","oil":"Weapon oil","phial":"Star phial"}.get(op,op.capitalize())
		var callback := select_traversal.bind(op) if op in ["jump","climb"] else send.bind("/ai" if op == "ai" else "/op "+op)
		var tile = glyph_button(ops,op,caption,key,HELP.get(op,PartyRules.SPELLS.get(op,"Ask a companion to act." if op == "ai" else caption)),callback)
		tile.custom_minimum_size.x = clampf(floorf(480.0/actions.size())-2,58,66)
	var multi_party := party.size() > 1 and combat.is_empty()
	var tool_w := 48.0 if multi_party else 65.0
	var b_center = glyph_button(tools,"center","Center","F","Zoom to your hero.",center_on.bind(snapshot.at))
	var b_labels = glyph_button(tools,"labels","Labels","X","Toggle landmark labels.",toggle_labels)
	b_labels.active = show_labels
	if multi_party:
		var b_link = glyph_button(tools,"link","Regroup","G","Call eligible members back to your position.",send.bind("/regroup"))
		b_link.custom_minimum_size.x = tool_w
	var b_pack = glyph_button(tools,"pack","Pack","I","Party and inventory.",toggle_panel.bind("Party"))
	for tb in [b_center,b_labels,b_pack]:
		tb.custom_minimum_size.x = tool_w
	refresh_nearby(actions.size())
	nav.visible = actor in party
	zoom_controls.show()
	for button_control in zoom_controls.get_children():
		button_control.disabled = false
	objective.visible = combat.is_empty()
	objective.text = snapshot.get("survey",{}).get("objective","Click to walk    ·    Party for heroes and gear")
	objective.tooltip_text = objective.text
	for control in nav.get_children():
		control.disabled = false
	destination = ""
	for key in world.get("exits",{}):
		if snapshot.at == world.exits[key] and (not court or snapshot.open):
			destination = key
	selected = target_at(snapshot.at)
	quick.text = {"gate":"Open gate", "relic":"Take pearl"}.get(selected,"Talk to keeper") if court else "View routes"
	var focus_npc := active_npc()
	if not focus_npc.is_empty():
		if int(focus_npc.at) == snapshot.at:
			quick.text = "Talk to " + focus_npc.name if focus_npc.name.length() <= 11 else "Talk"
		elif not selected:
			quick.text = "Meet " + focus_npc.name if focus_npc.name.length() <= 11 else "Approach local"
	if destination:
		quick.text = "Travel together"
	primary = ""
	for item in snapshot.get("interactions",[]):
		if item.at == snapshot.at and not destination and item.ops:
			var op: String = item.ops[0]
			if op == "inspect" and item.ops.size() > 1:
				op = item.ops[1]
			primary = "/use %s %s" % [item.id,op]
			quick.text = contextual(item,op)
			break
	waiting = false
	menu.disabled = false
	quick.disabled = not combat.is_empty()
	speak.disabled = false
	input.editable = true
	input.placeholder_text = "Describe your action…"
	if combat:
		var active = party.get(snapshot.current,{}).get("name","Foe")
		if snapshot.current != actor:
			hint.text = active + " is acting."
			quick.text = "Round %d" % combat.round
		else:
			quick.text = "Movement   %d" % combat.get("remaining",0)
			if foes.size() > 1:
				quick.disabled = false
				quick.text = "Switch target"
				hint.text = "Click a foe to target it. Teal tiles allow movement. Gold edges mark attack range."
			elif reachable.is_empty():
				hint.text = "Choose an action below the map to finish your turn."
			else:
				hint.text = "Move on teal tiles, then choose an action. Gold edges mark attack range." if in_range else "Move on teal tiles or advance toward the foe to close the distance."
	elif primary and not selected in ["gate","relic"]:
		hint.text = "Click the object for all actions. You can also describe what you want to do."
	elif not focus_npc.is_empty() and snapshot.at == int(focus_npc.at):
		var bond := "Rapport %+d" % focus_npc.rapport if focus_npc.met else "First meeting"
		hint.text = "%s   ·   %s\n%s" % [focus_npc.name,focus_npc.role.capitalize(),bond]
		input.placeholder_text = "Speak or describe an action…"
	elif destination:
		hint.text = "Crossing to " + world.destinations[destination] + ". Travel will move everyone."
	elif "inspect" in snapshot.get("actions",[]):
		hint.text = "Select Inspect below the map to examine this object, or describe what you do."
	elif court and not snapshot.open:
		if snapshot.scene.get("shore") == "carried":
			hint.text = "Take the rope to the eastern tide winch, or rig it from Party."
		elif snapshot.inventory:
			hint.text = "Carry the pearl to the tide gate and open it."
		elif selected == "gate":
			hint.text = "Try to force the gate with a check, or find the pearl for a guaranteed crossing."
		else:
			hint.text = "Click the pearl to take it, or search the wreck for another way to free the ferry." if snapshot.scene.has("shore") else "Click the pearl to take it, then fit it into the tide gate."
	else:
		hint.text = "Click a crossing to approach. View routes and your journal in Region."

# Present a committed turn in two phases. All public effects, including
# narration, belong to the arrival snapshot. Never delay the authority.
func refresh(data: Dictionary, path: Array, notice: String):
	if tween:
		pending.append([data,path,notice])
		return
	context.hide()
	var moving: String = data.get("mover",actor)
	var site: String = world.get("id","")
	var tracks: Array = data.get("motions",[]).duplicate()
	if path.size() > 1:
		tracks.push_front({"id":moving,"site":data.get("motion_site",site),"path":path,
			"jumps":[0] if data.get("motion","") == "jump" else []})
	tracks = tracks.filter(func(track):
		return track.site == site and track.id in party \
			and party[track.id].get("site",site) == site and track.path.front() == party[track.id].at)
	if tracks:
		mover = tracks[0].id
		if tracks.any(func(track): return track.path.any(func(cell): return not MAP_RECT.grow(-30).has_point(pos(cell)))):
			fit_map()
		var jumping: bool = not tracks[0].jumps.is_empty()
		status(("Jumping…" if jumping else "Walking…") if mover == actor else party[mover].name + " is moving…")
		pawn = pos(tracks[0].path.front())
		tween = create_tween()
		for track in tracks:
			var route: Array = track.path
			var id: String = track.id
			moving_pawns[id] = pos(route.front())
			var elapsed := 0.0 if id == mover else 0.08
			for i in range(route.size()-1):
				var jump: bool = i in track.jumps
				var length := 0.32 if jump else 0.105
				tween.parallel().tween_method(move_pawn.bind(id,pos(route[i]),pos(route[i+1]),jump),0.0,1.0,length).set_delay(elapsed)
				if id == mover:
					tween.parallel().tween_callback(ambience.play_step).set_delay(elapsed)
				elapsed += length
		# Hold the contact frame before replacing the object under the pawn.
		tween.chain().tween_interval(0.12)
		tween.finished.connect(arrive.bind(data,notice))
		return
	present(data,notice)

func move_pawn(progress: float, id: String, start: Vector2, end: Vector2, jump: bool):
	var point := jump_arc(start,end,progress,26.0) if jump else start.lerp(end,progress)
	moving_pawns[id] = point
	if id == mover:
		pawn = point

func arrive(data: Dictionary, notice: String):
	tween = null
	mover = ""
	moving_pawns.clear()
	present(data,notice)
	while pending and not tween:
		var update: Array = pending.pop_front()
		refresh(update[0],update[1],update[2])
	if not tween:
		settled.emit()

func spawn_floater(cell: int, text: String, color: Color):
	if cell >= 0 and cell < centers.size():
		floaters.append({"cell":cell, "text":text, "color":color, "age":0.0})

func spawn_vfx(kind: String, from_cell: int, to_cell: int, color: Color):
	if to_cell >= 0 and to_cell < centers.size():
		vfx.append({"kind":kind, "from":from_cell, "to":to_cell, "color":color, "age":0.0})

func present(data: Dictionary, notice: String):
	var old_question: Dictionary = snapshot.get("clarification",{})
	var question: Dictionary = data.get("clarification",{})
	var reopen_question := waiting and not question.is_empty()
	var prev_party := party.duplicate(true)
	var prev_foes := foes.duplicate(true)
	var changed: bool = world.get("id","") != data.get("world",{}).get("id","") or centers.size() != Grid.count(data.scene) or snapshot.get("scene",{}).get("shape") != data.scene.get("shape")
	snapshot = data
	traversal = ""
	party = data.get("party",{})
	world = data.get("world",{})
	story = data.get("story",{})
	seen_set.clear()
	lit_set.clear()
	for cell in world.get("seen",[]):
		seen_set[int(cell)] = true
	for cell in world.get("lit",[]):
		lit_set[int(cell)] = true
	court = story.is_empty() and world.get("id","court") == "court"
	if changed:
		floaters.clear()
		vfx.clear()
		prepare_map()
	combat = data.get("combat",{})
	foes.clear()
	focus = data.get("focus","@foe")
	if combat:
		for foe in data.get("foes",[combat]):
			if foe.hp > 0:
				foes[foe.at] = foe
	if not changed and not prev_party.is_empty():
		for id in party:
			if id in prev_party and party[id].get("site",world.id) == world.id:
				var delta := int(party[id].hp) - int(prev_party[id].hp)
				if delta < 0:
					spawn_floater(int(party[id].at), str(delta), Color("ff7a7a"))
					spawn_vfx("slash", int(party[id].at), int(party[id].at), Color("ff6e5e"))
				elif delta > 0:
					spawn_floater(int(party[id].at), "+%d HP" % delta, Color("7ee8b2"))
					spawn_vfx("halo", int(party[id].at), int(party[id].at), GOLD)
		var latest: String = data.journal.back() if data.get("journal",[]) else ""
		var was_crit := "critically hits" in latest or "Critical Success" in latest
		var was_fumble := "critically misses" in latest or "Critical Failure" in latest
		if was_crit:
			ambience.play_hit(true)
			if "Critical Success" in latest and actor in party:
				spawn_floater(int(party[actor].at), "NAT 20!", GOLD)
				spawn_vfx("halo", int(party[actor].at), int(party[actor].at), GOLD)
		elif was_fumble:
			ambience.play_fumble()
			if actor in party:
				spawn_floater(int(party[actor].at), "FUMBLE!" if "critically misses" in latest else "NAT 1!", Color("ff5e5e"))
		elif "hits " in latest:
			ambience.play_hit(false)
		elif "blessing" in latest or "starlight" in latest or "Frostbite" in latest or "Sunburst" in latest or "renews" in latest or "weaves a ward" in latest or "whetstone oil" in latest:
			ambience.play_spell()
		elif "d20 (" in latest:
			ambience.play_dice()
		if DisplayServer.get_name() != "headless" and "d20 (" in latest and latest != last_dice_entry:
			last_dice_entry = latest
			_present_dice_from_log(latest)
		for prev_cell in prev_foes:
			var pf: Dictionary = prev_foes[prev_cell]
			var matched := false
			var src_cell := int(party.get(actor, {}).get("at", prev_cell))
			var vfx_kind := "beam" if ("starlight" in latest or "Frostbite" in latest or "Sunburst" in latest or "volley" in latest) else "slash"
			var vfx_color := Color("8bd3ff") if "Frostbite" in latest else (Color("e0b8ff") if "starlight" in latest else (GOLD if was_crit else Color("ff9e75")))
			for cell in foes:
				if foes[cell].get("id") == pf.get("id"):
					matched = true
					var fdelta := int(foes[cell].hp) - int(pf.hp)
					if fdelta < 0:
						spawn_floater(int(cell), "%d CRIT!" % fdelta if was_crit else str(fdelta), GOLD if was_crit else Color("ff9e75"))
						spawn_vfx(vfx_kind, src_cell, int(cell), vfx_color)
			if not matched:
				spawn_floater(int(prev_cell), "DEFEATED!", GOLD)
				spawn_vfx(vfx_kind, src_cell, int(prev_cell), GOLD)
	var people = data.get("npcs",[])
	local_npc = people.front() if people else {}
	stream_preview = ""
	if paper_doll.visible and data.has("v5_snap"):
		paper_doll.render_actor(data.v5_snap, actor)
	if loom_tree.visible and data.has("v5_snap"):
		loom_tree.render_tree(data.v5_snap.get("loom_tree", {}))
	if view_25d_box and view_25d_box.visible and world_25d and data.has("v5_snap"):
		world_25d.render_snapshot(data.v5_snap)
	var trade_info: Dictionary = data.get("v5_snap", {}).get("trade", {})
	if not trade_info.is_empty():
		trade_panel.render_trade(trade_info)
	elif trade_panel.visible:
		trade_panel.visible = false
	reachable = data.get("reachable",[]) if data.get("current","") == actor else []
	in_range.clear()
	for cell in reachable:
		var gap := PartyRules.range_to(snapshot.scene,cell,combat.at)
		if gap > 0 and gap <= data.get("attack_range",1):
			in_range.append(cell)
	cancel_preview()
	pawn = pos(data.at)
	refresh_actions()
	if notice:
		hint.text = notice
	if question and (question != old_question or reopen_question):
		history.hide()
		loom.hide()
		dashboard.show_page("Clarification",snapshot,actor,audio)
	elif dashboard.visible and dashboard.page == "Clarification":
		if question.is_empty():
			dashboard.hide()
	elif dashboard.visible:
		dashboard.show_page(dashboard.page,snapshot,actor,audio)
	if history.visible:
		history.show_page(snapshot,actor)
	if loom.visible:
		loom.show_page(snapshot)
	if party:
		audio.update(data)
	if not prologue_seen and question.is_empty() and data.turn == 0 and not DisplayServer.get_name().to_lower().contains("headless"):
		prologue_seen = true
		prologue.open(data)
	filter_log(channel)
	queue_redraw()

func filter_log(tab: String):
	channel = tab
	for control in filters.get_children():
		control.add_theme_color_override("font_color",GOLD if control.text == tab else Color("a3b0bc"))
	var data := snapshot
	if not data:
		return
	var people = data.get("npcs",[])
	journal.scroll_following = data.turn > 0
	journal.clear()
	var speakers := {}
	for m in party.values():
		speakers[m.name] = Color.from_string(m.appearance,SEA).lightened(0.2)
	for npc in people:
		speakers[npc.name] = Color.from_string(npc.appearance,GOLD).lightened(0.25)
	for line in data.journal:
		var raw_parts: PackedStringArray = str(line).split("\n")
		if tab != "Table" and raw_parts.size() == 2 and ": Walk to tile " in raw_parts[0] and raw_parts[1].begins_with("Table: Walk to tile "):
			continue
		for part in raw_parts:
			if tab != "All" and part.begins_with("Table:") != (tab == "Table"):
				continue
			var is_table: bool = part.begins_with("Table:")
			var color = SEA if part.begins_with("Player:") else (GOLD if is_table else WHITE)
			var prefix: String = part.get_slice(": ",0)
			if ": " in part:
				var body_text: String = part.substr(prefix.length() + 2)
				var speaker_color: Color = speakers.get(prefix, color)
				journal.push_bold()
				journal.push_color(speaker_color)
				journal.add_text(prefix + ": ")
				journal.pop()
				journal.pop()
				var body_color: Color = Color("e8d2a2") if is_table else WHITE
				if "critically hits" in body_text or "Critical Success" in body_text or "Natural 20" in body_text or "Rule of Cool" in body_text:
					body_color = GOLD
				elif "recovers" in body_text or "restores" in body_text or "renews" in body_text or "blessing" in body_text:
					body_color = Color("8de8bc")
				elif "critically misses" in body_text or "Critical Failure" in body_text or "Natural 1" in body_text or "Opportunity attack" in body_text or "Poisoned" in body_text or "Frightened" in body_text or "Knocked prone" in body_text:
					body_color = Color("ffa094")
				journal.push_color(body_color)
				journal.add_text(body_text + "\n")
				journal.pop()
			else:
				journal.push_color(color)
				journal.add_text(part + "\n")
				journal.pop()
		if tab == "All":
			journal.newline()
	if data.turn == 0:
		journal.scroll_to_line(0)
	queue_redraw()

func prepare_map():
	var count := Grid.count(snapshot.scene)
	half_width = 32.0 if count > Grid.CORE else 43.0
	radius = 31.0 if count > Grid.CORE else 36.0
	centers.clear()
	terrain = range(count)
	var bounds := Rect2()
	for i in terrain:
		var point := Grid.point(i,snapshot.scene)
		var center := Vector2((point.x+(point.y&1)*0.5)*half_width*2,point.y*radius*1.5-height_offset(i))
		centers.append(center)
		bounds = bounds.expand(center)
	terrain.sort_custom(func(a,b): return centers[a].y + height_offset(a) < centers[b].y + height_offset(b))
	for i in terrain:
		centers[i] -= bounds.get_center()
	fit_scale = minf(1.0,minf(822.0/(bounds.size.x+2*half_width),542.0/(bounds.size.y+2*radius)))
	set_camera(fit_scale,Vector2.ZERO)

func pos(cell: int) -> Vector2:
	return project(centers[cell])

func height_offset(cell: int) -> float:
	return Grid.elevation(snapshot.scene,cell)*2.4

func jump_arc(a: Vector2, b: Vector2, t: float, height: float) -> Vector2:
	return a.lerp(b,t)-Vector2(0,4.0*height*t*(1.0-t))

func map_pos(cell: int) -> Vector2:
	return centers[cell]

func project(point: Vector2) -> Vector2:
	return MAP_CENTER+pan+point*map_scale

func set_camera(factor: float, offset: Vector2):
	context.hide()
	cancel_preview()
	hits.clear()
	map_scale = factor
	var limit := MAP_RECT.size * (map_scale / fit_scale - 1.0) * 0.5
	pan = offset.clamp(-limit,limit)
	if not centers.is_empty():
		pawn = pos(snapshot.at)

func fit_map():
	if not tween:
		set_camera(fit_scale,Vector2.ZERO)

func zoom_at(factor: float, anchor: Vector2):
	if waiting or dashboard.visible or history.visible or loom.visible or prologue.visible:
		return
	var next := clampf(map_scale*factor,fit_scale,1.65)
	var mouse := anchor - MAP_CENTER
	set_camera(next,mouse-(mouse-pan)*next/map_scale)

func hex(p: Vector2, tint: Color, scale_factor := 1.0, rim := Color.TRANSPARENT):
	var poly := PackedVector2Array()
	for offset in [Vector2(0,-1),Vector2(1,-0.5),Vector2(1,0.5),Vector2(0,1),Vector2(-1,0.5),Vector2(-1,-0.5)]:
		poly.append(p+offset*Vector2(half_width,radius)*scale_factor)
	draw_colored_polygon(poly,tint)
	if rim.a > 0.0:
		poly.append(poly[0])
		draw_polyline(poly,rim,1.0,true)

func target_at(cell):
	if not court:
		return ""
	for key in LABELS:
		if cell == snapshot.scene[key] and (key != "relic" or (not snapshot.inventory and not snapshot.open)):
			return key
	return ""

func cancel_preview():
	hover = -1
	preview = []
	queue_redraw()

func hit_cell(mouse: Vector2) -> int:
	var here := (mouse-MAP_CENTER-pan)/map_scale
	# Leave the center of every reachable tile clickable under floating labels.
	for cell in terrain:
		var offset := (here-centers[cell]).abs()
		if offset.x/half_width + offset.y/radius < (0.42 if combat else 0.18):
			return cell
	for hit in hits:
		if hit.rect.has_point(mouse) and (not combat or hit.cell in foes):
			return hit.cell
	for index in range(terrain.size()-1,-1,-1):
		var i: int = terrain[index]
		var delta := (here-centers[i]).abs()
		if delta.x <= half_width and delta.y/radius + delta.x/(2*half_width) <= 1:
			return i
	return -1

func can_walk(cell: int) -> bool:
	if cell < 0 or cell in snapshot.scene.rocks or cell == snapshot.at:
		return false
	return not Grid.path(snapshot.scene,snapshot.at,cell).is_empty() if combat.is_empty() else cell in reachable

func path_to(cell: int) -> Array:
	if traversal:
		return [snapshot.at,cell] if cell in traversal_tiles() else []
	if not can_walk(cell):
		return []
	return Grid.path(snapshot.scene,snapshot.at,cell,foes.keys())

func change_target(foe: Dictionary):
	if actor == snapshot.current and foe.get("id",focus) != focus:
		send("/target " + foe.id)

func _unhandled_input(event):
	if event.is_action_pressed("ui_cancel"):
		if traversal:
			select_traversal(traversal)
			return
		if prologue.visible:
			prologue.hide()
			ambience.play_page()
			return
		if is_instance_valid(dice_tray) and dice_tray.visible:
			dice_tray.dismiss()
			return
		context.hide()
		dashboard.hide()
		history.hide()
		loom.hide()
		paper_doll.hide()
		dialogue_stage.hide()
		loom_tree.hide()
		if trade_panel.visible:
			trade_panel.hide()
			send("/trade_close")
		input.release_focus()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE and is_instance_valid(dice_tray) and dice_tray.visible:
		dice_tray.on_primary_action()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and snapshot and not waiting:
		var editor := get_viewport().gui_get_focus_owner()
		if editor is LineEdit or editor is TextEdit or event.get_modifiers_mask() or confirm_leave.visible:
			return
		var key = event.keycode
		if key in PAGES:
			toggle_panel(PAGES[key])
		elif not dashboard.visible and not history.visible and not loom.visible and not context.visible:
			if key >= KEY_0 and key <= KEY_9:
				var index: int = 9 if key == KEY_0 else key-KEY_1
				if index < ops.get_child_count():
					ops.get_child(index).pressed.emit()
			elif key == KEY_E and not quick.disabled:
				interact()
			elif key == KEY_F:
				center_on(snapshot.at)
			elif key == KEY_X:
				toggle_labels()
			elif key == KEY_G and combat.is_empty() and party.size() > 1:
				send("/regroup")
			elif key == KEY_TAB and snapshot.get("can_switch",false):
				var ids: Array = snapshot.switchable
				var pos_idx := ids.find(actor)
				for step in range(1, ids.size()):
					var nxt: String = ids[(pos_idx + step) % ids.size()]
					if party[nxt].hp > 0:
						send("/switch " + nxt)
						break
			elif key == KEY_ENTER:
				input.grab_focus()
		return
	if not snapshot or waiting or dashboard.visible or history.visible or loom.visible or prologue.visible:
		return
	if event is InputEventMagnifyGesture and MAP_RECT.has_point(event.position):
		zoom_at(event.factor,event.position)
		return
	if event is InputEventPanGesture and MAP_RECT.has_point(event.position):
		set_camera(map_scale,pan-event.delta*24)
		return
	if not event is InputEventMouse:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_MIDDLE:
		dragging = event.pressed and MAP_RECT.has_point(event.position)
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		if event.pressed and MAP_RECT.has_point(event.position):
			dragging = true
			right_press_pos = event.position
			right_dragged = false
		else:
			var was_drag := right_dragged
			dragging = false
			right_dragged = false
			if not was_drag and MAP_RECT.has_point(event.position) and not combat:
				var rcell := hit_cell(event.position)
				if rcell >= 0:
					pick(rcell)
		return
	if event is InputEventMouseMotion and dragging:
		dragging = bool(event.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE))
		if dragging:
			if (event.button_mask & MOUSE_BUTTON_MASK_RIGHT) and event.position.distance_to(right_press_pos) > 6.0:
				right_dragged = true
			if not (event.button_mask & MOUSE_BUTTON_MASK_RIGHT) or right_dragged:
				set_camera(map_scale,pan+event.relative)
			return
	if not MAP_RECT.has_point(event.position):
		cancel_preview()
		return
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		zoom_at(1.20 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0/1.20,event.position)
		return
	var cell := hit_cell(event.position)
	if hover != cell:
		hover = cell
		preview = path_to(cell)
		queue_redraw()
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if is_instance_valid(dice_tray) and dice_tray.visible:
			dice_tray.on_primary_action()
			return
		context.hide()
		if traversal:
			if hover in traversal_tiles():
				var op := traversal
				var tile := hover
				traversal = ""
				status("Resolving %s…" % op)
				command.emit("/"+op,"",tile,snapshot.get("revision",snapshot.turn))
			return
		if hover in foes:
			change_target(foes[hover])
		elif not preview.is_empty():
			walk(hover)

func walk(tile: int):
	if waiting or not can_walk(tile):
		return
	selected = target_at(tile)
	status("Walking…")
	command.emit("Walk to " + LABELS.get(selected,"tile " + str(tile)), selected, tile, snapshot.get("revision",snapshot.turn))

func _process(dt):
	if hover >= 0 and get_local_mouse_position().x >= 922:
		cancel_preview()
	var alive := false
	if floaters.size() > 0:
		var kept := []
		for f in floaters:
			f.age += dt
			if f.age < 1.35:
				kept.append(f)
		floaters = kept
		alive = true
	if vfx.size() > 0:
		var kept_vfx := []
		for e in vfx:
			e.age += dt
			if e.age < 0.45:
				kept_vfx.append(e)
		vfx = kept_vfx
		alive = true
	if snapshot and visible and not DisplayServer.get_name().to_lower().contains("headless"):
		clock += dt
		alive = true
	if alive or (tween and tween.is_running()):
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
		"Ranger":
			draw_colored_polygon([p+Vector2(-11,-33),p+Vector2(-3,-50),p+Vector2(11,-36)],coat.darkened(0.2))
			draw_line(p+Vector2(-9,-36),p+Vector2(9,-40),GOLD,2)
		"Healer":
			draw_arc(p+Vector2(0,-35),12,PI,TAU,18,WHITE,4)
			draw_circle(p+Vector2(-9,-40),3,GOLD)
			draw_circle(p+Vector2(9,-40),3,GOLD)
		"Rogue":
			draw_colored_polygon([p+Vector2(-12,-32),p+Vector2(0,-50),p+Vector2(12,-32)],coat.darkened(0.35))
			draw_line(p+Vector2(-8,-28),p+Vector2(8,-28),Color("292126"),4)
		"Paladin":
			box(p+Vector2(-10,-43),20,6,Color("d9c7a0"))
			draw_line(p+Vector2(-10,-43),p+Vector2(-16,-51),GOLD,2.5)
			draw_line(p+Vector2(10,-43),p+Vector2(16,-51),GOLD,2.5)
			box(p+Vector2(-2,-48),4,10,GOLD)
	if member.get("equipment",[]):
		draw_circle(p+Vector2(0,-21),4,GOLD)
		draw_circle(p+Vector2(0,-21),2,SEA)
	for x in [-1,5]:
		draw_circle(p+Vector2(x,-33),1.4,GOLD)
	match member.get("role","Local"):
		"Guardian":
			# Iron heater shield on left + longsword on right
			draw_colored_polygon(PackedVector2Array([p+Vector2(-19,-26),p+Vector2(-7,-26),p+Vector2(-8,-10),p+Vector2(-13,-4),p+Vector2(-18,-10)]),Color("6f7a80"))
			draw_line(p+Vector2(-13,-24),p+Vector2(-13,-7),GOLD,2)
			draw_line(p+Vector2(-17,-18),p+Vector2(-9,-18),GOLD,2)
			draw_line(p+Vector2(14,-10),p+Vector2(18,-44),Color("cdd6db"),2.6)
			draw_line(p+Vector2(10,-15),p+Vector2(19,-14),GOLD,2.5)
		"Ranger":
			# Curved longbow + quiver arrow fletching
			draw_arc(p+Vector2(13,-20),16,-1.1,1.1,14,Color("8d5e37"),2.5,true)
			draw_line(p+Vector2(19,-34),p+Vector2(19,-6),Color("d4c4a2"),1.1)
			draw_line(p+Vector2(-12,-28),p+Vector2(-16,-40),Color("a8442a"),2.0)
		"Mage":
			# Gnarled arcane staff with glowing rune crystal
			draw_line(p+Vector2(14,0),p+Vector2(16,-42),Color("69452c"),2.8)
			draw_circle(p+Vector2(16,-45),11,Color("a88bf528"))
			draw_colored_polygon(PackedVector2Array([p+Vector2(16,-51),p+Vector2(20,-45),p+Vector2(16,-39),p+Vector2(12,-45)]),Color("d9c4ff"))
		"Healer":
			# Gilded sunburst mace / holy lantern
			draw_line(p+Vector2(14,-2),p+Vector2(15,-36),Color("7a5a35"),2.5)
			draw_circle(p+Vector2(15,-39),11,Color("ffcf7028"))
			draw_circle(p+Vector2(15,-39),5,GOLD)
			draw_circle(p+Vector2(15,-39),2.5,WHITE)
		"Rogue":
			# Twin curved daggers
			draw_line(p+Vector2(11,-12),p+Vector2(21,-28),Color("cdd6db"),2.2)
			draw_line(p+Vector2(-11,-12),p+Vector2(-21,-24),Color("cdd6db"),2.2)
		"Paladin":
			# Radiant kite shield + warhammer
			draw_colored_polygon(PackedVector2Array([p+Vector2(-19,-26),p+Vector2(-7,-26),p+Vector2(-8,-8),p+Vector2(-13,-2),p+Vector2(-18,-8)]),Color("d9c7a0"))
			draw_circle(p+Vector2(-13,-16),3.2,GOLD)
			draw_line(p+Vector2(14,-4),p+Vector2(17,-40),Color("7a5a35"),2.6)
			box(p+Vector2(11,-45),13,7,Color("cdd6db"))
			draw_circle(p+Vector2(17,-42),9,Color("ffdf8024"))
		_:
			box(p+Vector2(14,-34),2,35,Color("8c623d"))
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

func reed_bed(p: Vector2, seed_value: int):
	for blade in 9:
		var start := p+Vector2(blade*4-16,3-(blade*7)%9)
		var end := start+Vector2((blade-4)*2,-19-(blade*11+seed_value)%29)
		var tint := Color("abb968") if blade%2 else Color("6a9859")
		draw_colored_polygon([start-Vector2(2,0),end,start+Vector2(2,0)],tint)
		if blade%3 == 0:
			draw_line(end,end+Vector2(0,8),Color("d6a769"),4)

func cargo(p: Vector2):
	diamond(p,Color("252f32"),0.68)
	for side in [-1,1]:
		var offset := Vector2(23*side,-12)
		var up := Vector2(0,-25)
		var wood := Color("b37746") if side == -1 else Color("875035")
		draw_colored_polygon([p,p+offset,p+offset+up,p+up],wood)
		draw_line(p+up,p+offset,wood.darkened(0.35),3)
		draw_line(p,p+up+offset,wood.darkened(0.35),3)
		draw_line(p+up,p+up+offset,wood.lightened(0.35),3)
	diamond(p+Vector2(0,-37),Color("d69962"),0.48)
	draw_line(p+Vector2(-11,-43),p+Vector2(11,-31),Color("94623d"),3)

func site_edges(site: String):
	if site == "court" and snapshot.scene.has("shore"):
		harbor()
	elif site == "fen":
		for i in 10:
			reed_bed(Vector2(34 if i%2 else 821,193+i*41),i)
	else:
		for p in [Vector2(42,246),Vector2(811,246),Vector2(42,550),Vector2(811,550)]:
			beacon(p)

func harbor():
	# A ferry waits north of the gate, then leaves a trail of foam.
	for i in 48:
		var x := 70+(i*171)%734
		var y := 170+(i*57)%440
		if (x<165 and y>445) or (x>677 and y<227) or (x<208 and y<208):
			reed_bed(Vector2(x,y),i)
	var boat := Vector2(769,156) if snapshot.open else Vector2(667,156)
	occupied.append(Rect2(boat-Vector2(64,48),Vector2(128,60)))
	for i in 18:
		draw_line(boat+Vector2(-68+i*7,15+i%5*4),boat+Vector2(-54+i*7,15+i%5*4),Color("66918a"),1.5)
	draw_colored_polygon([boat+Vector2(-61,-9),boat+Vector2(64,-9),boat+Vector2(41,10),boat+Vector2(-42,10)],Color("965538"))
	draw_line(boat+Vector2(-62,-9),boat+Vector2(63,-9),GOLD,3)
	box(boat-Vector2(34,32),62,22,Color("593b34"))
	for x in [-27,-9,9]:
		box(boat+Vector2(x,-27),12,11,Color("ffc782"))
	draw_colored_polygon([boat+Vector2(-43,-32),boat+Vector2(-24,-48),boat+Vector2(15,-48),boat+Vector2(39,-32)],Color("cd6e45"))
	for p in [Vector2(814,375),Vector2(82,553)]:
		beacon(p)
	for i in 15:
		var p := Vector2(65+i*10,178-abs(sin(i*1.8))*34)
		draw_colored_polygon([p+Vector2(-21,30),p+Vector2(1,-26),p+Vector2(25,30)],Color("295959") if i%2 else Color("387263"))

func tavern_table(p: Vector2, seed_val: int):
	diamond(p,Color("160f0b"),0.66)
	if seed_val % 3 == 0:
		# Iron-banded oak ale barrel
		box(p+Vector2(-13,-26),26,26,Color("5e3b24"))
		box(p+Vector2(-10,-26),8,26,Color("7a4f31"))
		for y in [-21,-9]:
			box(p+Vector2(-14,y),28,3,Color("3c3633"))
		diamond(p-Vector2(0,26),Color("805536"),0.32)
	else:
		# Scarred oak tavern table with flickering candle & pewter tankard
		box(p+Vector2(-17,-14),6,16,Color("382316"))
		box(p+Vector2(11,-14),6,16,Color("382316"))
		diamond(p-Vector2(0,16),Color("6b452b"),0.58)
		diamond(p-Vector2(0,19),Color("855838"),0.54)
		# Pewter tankard
		box(p+Vector2(-9,-28),7,10,Color("7a8084"))
		# Flickering beeswax candle
		box(p+Vector2(6,-28),4,10,Color("ede0c2"))
		draw_circle(p+Vector2(8,-31),13,Color("ffa84222"))
		draw_circle(p+Vector2(8,-31),3,GOLD)

func draw_scene():
	var bp: Dictionary = world.get("blueprint",{})
	var indoors: bool = bp.get("indoors", world.get("interior",false))
	var is_tavern: bool = bp.get("archetype","") == "tavern" or world.get("tavern",false)
	var site: String = world.get("id","court")
	var biome: String = story.get("biome","")
	var backdrop := Assets.backdrop_color(bp, biome) if bp else Color({"grove":"18211b","frost":"142434","ember":"2e1613"}.get(biome,"162122"))
	if indoors and bp:
		for y in 128:
			var room := Color("0b0807").lerp(backdrop,sin(PI*y/128.0))
			box(Vector2(0,54+y*5),922,5,room)
		var glow_tint := Color("d97a2b0d") if bp.get("lighting","") in ["hearth","torch"] else (Color("e04f2410") if bp.get("lighting","") == "ember" else Color("6e8fc40c"))
		draw_circle(Vector2(461,340),300,glow_tint)
	elif not indoors or story:
		for y in 128:
			var sea := Color("0a0b0d").lerp(backdrop,sin(PI*y/128.0))
			box(Vector2(0,54+y*5),922,5,sea)
		for i in 360:
			var v := Vector2((i*197)%880+20,65+(i*71)%586)
			draw_line(v,v+Vector2(6+i%14,0),backdrop.lightened(0.06),1)
			if i%6 == 0:
				draw_line(v+Vector2(7,4),v+Vector2(18,4),backdrop.lightened(0.11),1)
		if not story:
			site_edges(site)
	draw_set_transform(MAP_CENTER+pan,0,Vector2.ONE*map_scale)
	if indoors and bp:
		Assets.draw_walls(self, snapshot.scene, terrain, centers, bp, half_width, radius, clock)
	elif indoors and centers.size()==Grid.CORE:
		for i in 8:
			for tile in [i,i*8]:
				var p := map_pos(tile)
				for y in [53,33,13]:
					diamond(p-Vector2(0,y),Color("55433d"),0.99)
					diamond(p-Vector2(0,y-4),Color("382e2d"),0.99)
		for p in [map_pos(3),map_pos(24)]:
			beacon(p-Vector2(0,34))
	var palette: Array = Assets.floor_palette(bp) if bp else ["4d5d56","536259","45544e","57655b"]
	if not bp:
		match site:
			"archive": palette = ["6e4f3e","684c3d","604538","755643"]
			"quay": palette = ["695844","73624b","6c5b48","5e503f"]
			"fen": palette = ["49593e","556343","41513b","4c5c43"]
		match biome:
			"grove": palette = ["4e5e41","576545","475741","5d6b48"]
			"frost": palette = ["4a6476","536e80","5e7989","435b6d"]
			"ember": palette = ["613c33","6b4439","58352e","734b3d"]
		if is_tavern:
			palette = ["5c402c","664731","523827","6c4c34"]
	var targets := traversal_tiles()
	for i in terrain:
		var p := map_pos(i)
		if not MAP_RECT.grow(95).has_point(project(p)):
			continue
		if not seen_set.is_empty() and i not in seen_set:
			hex(p, Color("0d0a09"), 0.99, Color("1c1612"))
			continue
		var color := Color(palette[(i*17+i/7)%4])
		draw_terrain_faces(i,p,color)
		hex(p+Vector2(0,12),color.darkened(0.54))
		hex(p+Vector2(0,5),color.darkened(0.29))
		var coordinate := Grid.point(i,snapshot.scene)
		var bank: bool = i >= Grid.CORE and not story
		var pier := bank and coordinate.x >= 8 and site in ["court","quay"]
		if bank:
			color = Color("956f50") if pier else Color(["597b51","62835a","658856","748d56"][i%4])
		elif court and (coordinate.x == 3 or coordinate.y == 4):
			color = Color("918569")
		if court and i in snapshot.scene.rocks and snapshot.scene.has("shore"):
			hex(p,Color("234d52"),0.99)
			hex(p,Color("266369"),0.84)
			for k in 5:
				var ripple := p + Vector2((k*17+i)%24-16,k*6-12)
				draw_line(ripple,ripple+Vector2(10,0),Color("63968b"),1)
			continue
		hex(p,color,0.97,Color(color.darkened(0.45),0.55))
		hex(p,color.lightened(0.05),0.87)
		for k in 5:
			var speck := p+Vector2(((i+11)*37+k*17)%43-21,((i+3)*11+k*23)%19-9)
			box(speck,3+i%4,2,color.darkened(0.08))
		if bp and not (court and snapshot.scene.has("shore")):
			Assets.draw_floor_detail(self, p, color, bp, i)
		elif is_tavern:
			for shift in [-1,1]:
				var offset := Vector2(12*shift,6*shift)
				draw_line(p+offset+Vector2(-22,11),p+offset+Vector2(22,-11),color.darkened(0.28),1.6)
		elif biome in ["frost","ember"] and i%4 == 0:
			var accent := Color("d6ebfa") if biome=="frost" else Color("ff9c55")
			draw_polyline([p+Vector2(-20,3),p+Vector2(-8,-3),p+Vector2(-2,5),p+Vector2(12,0)],accent,1.6)
		elif biome in ["frost","ember"]:
			pass
		elif site=="quay" and not story or pier:
			for shift in [-1,1]:
				var offset := Vector2(12*shift,6*shift)
				draw_line(p+offset+Vector2(-22,11),p+offset+Vector2(22,-11),color.darkened(0.25),2)
				draw_circle(p+offset+Vector2(16,-8),1.8,Color("4c3c2d"))
		elif indoors:
			for n in [1,-1]:
				draw_line(p+Vector2(19*n,-13),p+Vector2(-22*n,11),color.darkened(0.15),1)
		elif i%5 == 1 or bank:
			for sprig in 3 if bank else 1:
				var root := p+Vector2((i*7+sprig*13)%31-15,((i+sprig)*11)%20-6)
				for blade in range(-2,3):
					var tip := root+Vector2(blade*3,-5-((i+blade+sprig)*7)%9)
					draw_line(root,tip,Color("365b48") if blade%2 else Color("92ac61"),2)
					if (i+blade+sprig)%4 == 0:
						draw_circle(tip,2,GOLD if i%2 else Color("ffab83"))
		if target_at(i):
			hex(p,color.darkened(0.16),0.86)
		if i in targets:
			var risky: bool = traversal == "jump" and snapshot.jumps[i].dc > 0
			hex(p,Color("e8ab53") if risky else Color("87d0e4"),0.94)
			hex(p,Color("594833") if risky else Color("345f70"),0.80)
		elif i in reachable and not traversal:
			hex(p,Color("ffc454") if i in in_range else SEA,0.93)
			hex(p,Color("326963"),0.8 if i in in_range else 0.86)
			hex(p,Color("458e7d"),0.75)
		if preview and i == hover:
			hex(p,Color("ffc454") if i in in_range else WHITE,0.98)
			hex(p,Color("225456"),0.78)
		if not seen_set.is_empty() and i not in lit_set:
			hex(p, Color(0.05, 0.04, 0.03, 0.44), 0.98)
	for i in snapshot.scene.rocks:
		var p := map_pos(i)
		if not MAP_RECT.grow(95).has_point(project(p)):
			continue
		if not seen_set.is_empty() and i not in seen_set:
			continue
		if bp and not (court and snapshot.scene.has("shore")):
			Assets.draw_furniture(self, p, bp, i)
		elif is_tavern:
			tavern_table(p,i)
		elif biome in ["ember","frost"]:
			hex(p,backdrop,0.95)
			diamond(p,Color("814639") if biome=="ember" else Color("53849a"),0.47)
			diamond(p-Vector2(0,7),Color("f88950") if biome=="ember" else Color("a2dae6"),0.42)
		elif biome=="grove":
			hex(p,Color("315440"),0.96)
			reed_bed(p,i)
		elif indoors:
			shelf(p)
		elif site=="quay":
			cargo(p)
		elif court and snapshot.scene.has("shore"):
			for pad in 3:
				var center := p+Vector2((i*5+pad*13)%30-16,(pad*11+i)%20-11)
				diamond(center,Color("86a85e"),0.15)
				if pad == 1:
					draw_circle(center-Vector2(0,2),3,Color("f5aba9"))
			for blade in 5:
				draw_line(p+Vector2(blade*3-15,10),p+Vector2(blade*5-19,-4-(blade*i)%11),Color("9ab964"),2)
		elif site=="fen":
			diamond(p,Color("29574a"),0.77)
			reed_bed(p,i)
		else:
			diamond(p,INK,0.65)
			diamond(p-Vector2(0,13),Color("335453"),0.62)
			diamond(p-Vector2(0,21),Color("7a9480"),0.49)
			for x in [-8,0,8]:
				draw_line(p+Vector2(x,-20),p+Vector2(x*1.5,-34+x),Color("a6bc78"),3)

func draw_terrain_faces(tile: int, p: Vector2, color: Color):
	if height_offset(tile) <= 0:
		return
	var scene: Dictionary = snapshot.scene
	var corners := [Vector2(0,-1),Vector2(1,-0.5),Vector2(1,0.5),Vector2(0,1),Vector2(-1,0.5),Vector2(-1,-0.5)]
	var size := Vector2(half_width,radius)
	var base := p+Vector2(0,height_offset(tile))
	for j in range(1,5):
		var left: Vector2 = corners[j]*size
		var right: Vector2 = corners[(j+1)%6]*size
		var neighbor := -1
		var across := left+right
		for n in Grid.neighbors(scene,tile):
			var at := map_pos(n)+Vector2(0,height_offset(n))
			if (at-base).distance_to(across) < 0.1:
				neighbor = n
				break
		var drop := height_offset(tile)-(height_offset(neighbor) if neighbor >= 0 else 0.0)
		if drop <= 0:
			continue
		var down := Vector2(0,drop)
		var feature := Grid.edge_kind(scene,tile,neighbor)
		draw_colored_polygon([p+left,p+right,p+right+down,p+left+down],color.darkened(0.5))
		if feature in ["climb","stairs"]:
			for y in range(3,ceili(drop),4):
				draw_line(p+left+Vector2(0,y),p+right+Vector2(0,y),SEA if feature == "climb" else GOLD,1.0)

func draw_path():
	if context.visible or preview.size() < 2:
		return
	if combat.is_empty() and snapshot.get("linked",true) and party.size() > 1 and actor in party:
		var lead_pt := map_pos(int(party[actor].at))
		for id in snapshot.get("followers",[]):
			var ally_pt := map_pos(int(party[id].at))
			draw_line(ally_pt, lead_pt, Color(GOLD, 0.25), 1.4, true)
	var points := PackedVector2Array()
	if traversal == "jump":
		for i in range(17):
			points.append(jump_arc(map_pos(preview.front()),map_pos(preview.back()),i/16.0,26.0))
	else:
		for cell in preview:
			points.append(map_pos(cell))
	draw_polyline(points,Color("153335"),6,true)
	draw_polyline(points,WHITE,2,true)
	for point in points:
		draw_circle(point,5,INK)
		draw_circle(point,3,SEA)
	var end := map_pos(preview.back())
	if hover in in_range:
		draw_circle(end,15,GOLD)
	draw_circle(end,12,INK)
	var steps := str(snapshot.jumps[hover].cost if traversal == "jump" else Grid.path_cost(snapshot.scene,preview))
	var fall := Grid.fall_dice(snapshot.scene,preview.front(),preview.back(),true) if traversal == "jump" else 0
	if traversal != "jump":
		for i in range(1,preview.size()):
			fall += Grid.fall_dice(snapshot.scene,preview[i-1],preview[i])
	if fall:
		label(end+Vector2(-24,24),"%dd6 fall" % fall,12,Color("ff7a7a"))
	label(end+Vector2(-4*steps.length(),5),steps,14,WHITE)
	if combat and snapshot.get("current","") == actor:
		var oa := PartyRules.path_opportunities(snapshot, actor, preview)
		for threat in oa:
			var fp := map_pos(int(threat.at))
			draw_line(fp, map_pos(int(snapshot.at)), Color("ff6b6b"), 3.0, true)
			draw_circle(fp, 24, Color("ff6b6b33"))
		var tags := []
		if oa.size() > 0:
			tags.append(["OPPORTUNITY ATTACK!", Color("ff7a7a")])
		if PartyRules.flanking(snapshot, actor, hover):
			tags.append(["FLANKING · ADV", GOLD])
		var cover := Grid.cover(snapshot.scene,combat.at,hover)
		if cover > 0:
			tags.append(["COVER +%d AC" % cover, SEA])
		var ty := -34.0
		for tag in tags:
			var tw: float = ThemeDB.fallback_font.get_string_size(tag[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 12
			var rect := Rect2(end + Vector2(-tw * 0.5, ty), Vector2(tw, 20))
			draw_rect(rect, Color("0f151ee6"))
			draw_rect(rect, tag[1], false, 1.2)
			label(rect.position + Vector2(6, 14), tag[0], 12, tag[1])
			ty -= 23.0

func marker(cell: int, base: Vector2, text: String, tint: Color, height: int, width: int = 38, minor := false):
	var screen := project(base)
	if not MAP_RECT.grow(10).has_point(screen):
		return
	var bounds := Rect2(screen - Vector2(width * 0.5,height)*map_scale,Vector2(width,height+5)*map_scale)
	occupied.append(bounds)
	hits.append({"rect":bounds,"cell":cell})
	if minor and not show_labels and cell != hover and cell != snapshot.at:
		return
	if combat.is_empty() or (cell in foes and text.begins_with(foes[cell].name)):
		labels.append({"cell":cell,"anchor":screen-Vector2(0,height)*map_scale,"text":text,"tint":tint})

func free_label(anchor: Vector2, width: float) -> Rect2:
	var point := Vector2(clampf(anchor.x-width/2,78,915-width),clampf(anchor.y-31,60,629))
	var original := Rect2(point,Vector2(width,24))
	for level in 12:
		for side in [0,-1,1]:
			var offset := Vector2(side*(width*0.5+26),level*28)
			for direction in [-1,1]:
				offset.y = absf(offset.y)*direction
				var candidate := Rect2(point+offset,original.size)
				if not Rect2(76,58,842,600).encloses(candidate):
					continue
				if not occupied.any(func(rect): return candidate.grow(3).intersects(rect)):
					return candidate
	return original

func draw_labels():
	for mark in labels:
		var text: String = mark.text
		if mark.cell in foes:
			var foe = foes[mark.cell]
			text += "   %d/%d" % [foe.hp,foe.max_hp]
		var font: Font = ThemeDB.fallback_font
		var width := font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x+16
		if width > 176:
			while text.length() > 1 and font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x > 142:
				text = text.left(-1)
			text += "…"
			width = 176
		var rect := free_label(mark.anchor,width)
		occupied.append(rect)
		hits.push_front({"rect":rect,"cell":mark.cell})
		var tint: Color = WHITE if mark.cell == hover else mark.tint
		var end: Vector2 = mark.anchor.clamp(rect.position,rect.end)
		draw_line(mark.anchor,end,tint.darkened(0.25),1.5,true)
		draw_rect(rect,Color("17120eed"))
		draw_rect(rect,tint.darkened(0.35),false,1.0)
		label(rect.position+Vector2(8,17),text,14,tint,width-12)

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
	return map_pos(prop.at)+offset

func courier(p: Vector2, prop: Dictionary):
	match prop.id:
		"courier_court":
			if prop.label == "Neri":
				person(p,Color("ad95e1"),{"role":"Healer"})
			else:
				box(p-Vector2(3,50),6,51,Color("944930"))
				box(p-Vector2(15,44),30,4,GOLD)
				draw_colored_polygon([p+Vector2(-15,-40),p+Vector2(15,-40),p+Vector2(15,-14),p+Vector2(0,-20),p+Vector2(-15,-14)],Color("c76349"))
				draw_circle(p-Vector2(0,31),6,GOLD)
		"courier_archive":
			cargo(p+Vector2(0,7))
			diamond(p-Vector2(0,32),WHITE,0.43)
			draw_line(p+Vector2(-8,-36),p+Vector2(8,-28),Color("9d6b54"),3)
		_:
			var hull := PackedVector2Array([p+Vector2(-28,-3),p+Vector2(-5,5),p+Vector2(29,-12),p+Vector2(8,-20)])
			draw_colored_polygon(hull,Color("7a4638"))
			draw_polyline(hull,GOLD,2)
			box(p-Vector2(2,43),3,35,Color("95624c"))
			draw_colored_polygon([p+Vector2(2,-41),p+Vector2(20,-22),p+Vector2(2,-16)],WHITE)
	if prop.lit:
		draw_circle(p-Vector2(0,32),22,Color("ffe19566"))

func site_art(prop: Dictionary, p: Vector2):
	var used: bool = prop.lit
	var biome: String = story.get("biome","grove")
	var accent := Color({"grove":"f9c965","ember":"ffc28b","frost":"b4ffff"}.get(biome,"ffcf83"))
	var ink := Color("162931")
	diamond(p,ink,0.53)
	if not Props.draw_prop(self, str(prop.get("kind", "")), p, used, accent, biome, clock):
		cargo(p)
	if not used:
		draw_circle(p+Vector2(19,-29),6,ink)
		draw_circle(p+Vector2(19,-29),4,accent)
	marker(prop.at,p,prop.label,accent,48,40,true)

func draw_props():
	for prop in snapshot.get("props",[]):
		if not seen_set.is_empty() and int(prop.at) not in seen_set:
			continue
		var p := prop_position(prop)
		if not MAP_RECT.grow(100).has_point(project(p)):
			continue
		if prop.id.begins_with("site_"):
			site_art(prop,p)
			continue
		if story and (prop.id in ["wreck","winch"] or prop.id.begins_with("courier_")):
			continue
		diamond(p,INK,0.34)
		if prop.id == "wreck":
			draw_colored_polygon([p+Vector2(-26,-13),p+Vector2(27,-20),p+Vector2(13,4),p+Vector2(-18,6)],Color("794634"))
			for x in [-17,-6,6,17]:
				draw_line(p+Vector2(x,0),p+Vector2(x-5,-22+x%7),Color("da9760"),4)
			if snapshot.scene.shore == "wreck":
				for y in 4:
					draw_arc(p+Vector2(0,-20-y*2),11,0,TAU,20,GOLD,2)
			marker(prop.at,p,prop.label,GOLD,36,48)
			continue
		if prop.id == "winch":
			for x in [-14,10]:
				box(p+Vector2(x,-27),6,32,Color("533d33"))
			box(p-Vector2(17,23),36,13,Color("ba8052"))
			draw_circle(p+Vector2(13,-17),12,INK)
			draw_arc(p+Vector2(13,-17),10,0,TAU,20,GOLD,3)
			draw_line(p+Vector2(5,-9),p+Vector2(24,-28),GOLD,3)
			if snapshot.scene.shore == "rigged":
				for x in 5:
					box(p+Vector2(-10+x*3,-24),2,16,GOLD)
			marker(prop.at,p,prop.label,GOLD,32,46)
			continue
		if prop.id.begins_with("courier_"):
			courier(p,prop)
			marker(prop.at,p,prop.label,GOLD,50)
			continue
		var texture := texture_for(prop.asset)
		if texture:
			var lit: bool = prop.get("lit",true)
			if lit:
				draw_circle(p-Vector2(0,16),22,Color("ffc97138"))
			draw_texture_rect(texture,Rect2(p-Vector2(13,33),Vector2(26,35)),false,WHITE if lit else Color("7c888b"))
		elif not Props.draw_prop(self, str(prop.get("asset", "")), p, not bool(prop.get("lit", true)), GOLD, str(story.get("biome", "grove")), clock):
			box(p-Vector2(12,22),24,21,Color("9a6142"))
			box(p-Vector2(12,13),24,3,GOLD)
			box(p-Vector2(2,22),4,21,GOLD)
		marker(prop.at,p,prop.label,GOLD,34,26)

func draw_crossings():
	if court:
		for key in LABELS:
			if key == "keeper" and local_npc:
				continue
			var cell = snapshot.scene[key]
			if target_at(cell):
				var p := map_pos(cell)
				landmark(p,key)
				marker(cell,p,LABELS[key],GOLD,63 if key=="gate" else 49)
	else:
		var bp: Dictionary = world.get("blueprint",{})
		var indoors: bool = bp.get("indoors", world.get("interior",false))
		for id in world.exits:
			var p := map_pos(world.exits[id])
			if indoors:
				Assets.draw_doorway(self, p, bp)
				marker(world.exits[id],p,world.destinations[id],GOLD,68)
			else:
				diamond(p,SEA,0.85)
				diamond(p,INK,0.72)
				beacon(p-Vector2(0,8))
				marker(world.exits[id],p,world.destinations[id],SEA,76)

func draw_people():
	for npc in snapshot.get("npcs",[]):
		# Keep bystanders out of the tactical layer.
		if combat:
			continue
		var p := map_pos(npc.at)
		var coat := Color.from_string(npc.appearance,GOLD)
		if party.values().any(func(member): return member.get("site",world.id) == world.id and member.at == npc.at):
			p += Vector2(-7,-6)
		person(p,coat,{"role":"Local"})
		match npc.id:
			"keeper":
				draw_colored_polygon([p+Vector2(-10,-38),p+Vector2(0,-50),p+Vector2(10,-38)],coat.lightened(0.2))
				box(p+Vector2(-11,-40),22,3,GOLD)
			"pilot":
				diamond(p-Vector2(0,39),Color("dbc18a"),0.31)
				diamond(p-Vector2(0,42),Color("ac7c47"),0.22)
			"archivist":
				for x in [-1,5]:
					draw_arc(p+Vector2(x,-33),3,0,TAU,12,WHITE,1.3)
				box(p+Vector2(-14,-20),12,16,Color("573939"))
				box(p+Vector2(-12,-19),9,2,GOLD)
			"tender":
				draw_arc(p+Vector2(0,-33),10,PI,TAU,15,Color("80af69"),4)
				for x in [-7,0,7]:
					draw_circle(p+Vector2(x,-42+abs(x)*0.5),3,Color("ffb9bf"))
		marker(npc.at,p,npc.name,GOLD,51)

func draw_foe_sprite(p: Vector2, foe: Dictionary):
	var low := str(foe.get("name","")).to_lower()
	if foe.get("id","") == "@echo" or "wisp" in low or "shade" in low or "wraith" in low or "imp" in low or "sprite" in low or "moth" in low:
		# Spectral tattered wraith / shade
		var glow := Color("9a68c3") if foe.get("id","") == "@echo" else Color("63998f")
		draw_circle(p-Vector2(0,26),22,Color(glow,0.16))
		draw_colored_polygon(PackedVector2Array([p+Vector2(-18,-4),p+Vector2(-13,-34),p+Vector2(0,-48),p+Vector2(13,-34),p+Vector2(18,-4),p+Vector2(8,-12),p+Vector2(0,-2),p+Vector2(-8,-12)]),Color("251f33"))
		draw_colored_polygon(PackedVector2Array([p+Vector2(-9,-30),p+Vector2(0,-42),p+Vector2(9,-30),p+Vector2(0,-22)]),Color("130e1c"))
		for side in [-1,1]:
			draw_circle(p+Vector2(side*4,-31),2.3,GOLD if foe.get("id","") != "@echo" else Color("e0b8ff"))
	elif "warg" in low or "hound" in low or "worg" in low or "wolf" in low or "fox" in low or "lynx" in low or "stalker" in low or "prowler" in low:
		# Crouched dark quadruped beast with jagged mane
		draw_colored_polygon(PackedVector2Array([p+Vector2(-22,-4),p+Vector2(-18,-22),p+Vector2(-4,-28),p+Vector2(14,-24),p+Vector2(24,-14),p+Vector2(18,-4),p+Vector2(8,-10),p+Vector2(-10,-10)]),Color("2b1f1c"))
		draw_colored_polygon(PackedVector2Array([p+Vector2(-14,-22),p+Vector2(-6,-35),p+Vector2(2,-25),p+Vector2(10,-33),p+Vector2(14,-20)]),Color("422c26"))
		draw_colored_polygon(PackedVector2Array([p+Vector2(12,-24),p+Vector2(24,-28),p+Vector2(27,-17),p+Vector2(16,-14)]),Color("382622"))
		draw_circle(p+Vector2(20,-22),2.2,Color("ff8c42"))
	elif "eel" in low or "basilisk" in low or "wyrm" in low or "adder" in low or "viper" in low or "scorpion" in low:
		# Coiled dark serpent / wyrm with spiked crest
		draw_arc(p+Vector2(0,-12),16,0.2,PI*1.6,18,Color("25382c"),9.0,true)
		draw_arc(p+Vector2(2,-26),12,PI*0.7,TAU*0.95,16,Color("344f3d"),7.0,true)
		draw_colored_polygon(PackedVector2Array([p+Vector2(6,-38),p+Vector2(21,-33),p+Vector2(13,-24)]),Color("456950"))
		draw_circle(p+Vector2(14,-33),2.2,Color("d9f99d"))
	else:
		# Armored undead knight / rune golem / sentinel with horned helm & blade
		draw_colored_polygon(PackedVector2Array([p+Vector2(-16,0),p+Vector2(-12,-34),p+Vector2(12,-34),p+Vector2(16,0)]),Color("262126"))
		draw_colored_polygon(PackedVector2Array([p+Vector2(-10,-34),p+Vector2(0,-48),p+Vector2(10,-34)]),Color("3b343d"))
		for side in [-1,1]:
			draw_line(p+Vector2(side*9,-40),p+Vector2(side*17,-52),Color("8c6b48"),3.0)
		draw_line(p+Vector2(-5,-37),p+Vector2(5,-37),Color("ff7442"),2.4)
		draw_line(p+Vector2(16,-8),p+Vector2(22,-50),Color("b3bcc2"),3.0)
		draw_line(p+Vector2(11,-16),p+Vector2(23,-14),GOLD,2.5)

func draw_party():
	if party.is_empty():
		person(map_pos(snapshot.at)+Vector2(19,8),SEA)
		return
	var stacks := {}
	for id in party:
		if party[id].get("site",world.id) != world.id:
			continue
		var cell = party[id].at
		if not stacks.has(cell):
			stacks[cell] = []
		stacks[cell].append(id)
	for cell in stacks:
		var group: Array = stacks[cell]
		for index in group.size():
			var id = group[index]
			var m = party[id]
			var point := map_pos(cell)
			if id in moving_pawns:
				point = (moving_pawns[id]-MAP_CENTER-pan)/map_scale
			elif group.size() == 1:
				var shared = target_at(cell) or not npc_at(cell).is_empty() or cell in world.get("exits",{}).values() or snapshot.get("props",[]).any(func(item): return item.at==cell)
				point += Vector2(19,8) if shared else Vector2.ZERO
			else:
				point += Vector2((index-(group.size()-1)*0.5)*25,6+(index%2)*7)
			if id == actor:
				diamond(point,SEA,0.66 if map_scale < 0.7 else 0.41)
				if map_scale < 0.7:
					var tip := point-Vector2(0,54)
					var side := Vector2(8,10)/map_scale
					draw_colored_polygon([tip,tip-side,tip+Vector2(side.x,-side.y)],INK)
					draw_colored_polygon([tip-Vector2(0,2)/map_scale,tip-side*0.87,tip+Vector2(side.x,-side.y)*0.87],SEA)
					occupied.append(Rect2(project(tip)-Vector2(8,10),Vector2(16,10)))
			var coat := Color.from_string(m.appearance,SEA)
			person(point,coat if m.hp > 0 else Color("6a6a6a"),m)
			if combat and m.hp <= 0:
				var ds: Dictionary = combat.get("death_saves",{}).get(id,{"s":0,"f":0})
				if "Fallen" in m.get("conditions",[]):
					draw_rect(Rect2(point+Vector2(-24,4),Vector2(48,14)),Color("16110ee6"))
					label(point+Vector2(-20,15),"FALLEN",10,Color("ff6b6b"))
				elif "Stabilized" in m.get("conditions",[]):
					draw_rect(Rect2(point+Vector2(-24,4),Vector2(48,14)),Color("16110ee6"))
					label(point+Vector2(-20,15),"STABLE",10,SEA)
				else:
					draw_rect(Rect2(point+Vector2(-22,5),Vector2(44,12)),Color("16110ee6"))
					for pip in 3:
						draw_circle(point+Vector2(-16+pip*6,11),2.3,Color("6ee7b7") if pip < int(ds.s) else Color("3c332c"))
						draw_circle(point+Vector2(4+pip*6,11),2.3,Color("ff6b6b") if pip < int(ds.f) else Color("3c332c"))
			occupied.append(Rect2(project(point-Vector2(14,50)),Vector2(30,54)*map_scale))
	for foe in foes.values():
		var p := map_pos(foe.at)
		var fid: String = foe.get("id",focus)
		var active: bool = fid == focus
		var bloodied := PartyRules.foe_bloodied(snapshot, fid)
		var tint := GOLD if active else Color("ffb294")
		if bloodied:
			draw_arc(p-Vector2(0,18), 26.0 + sin(clock * 4.5) * 2.0, 0, TAU, 24, Color("ff5c5c99"), 2.0, true)
		diamond(p,WHITE if foe.at == hover else tint,0.8 if active else 0.65)
		diamond(p,Color("261d1e"),0.62 if active else 0.57)
		draw_foe_sprite(p,foe)
		if active:
			for side in [-1,1]:
				draw_colored_polygon([p+Vector2(side*22,-20),p+Vector2(side*30,-25),p+Vector2(side*30,-15)],GOLD)
		var intent := PartyRules.foe_intent(snapshot, fid)
		var label_text: String = foe.name + (" · " + intent.title if (active or foe.at == hover) and intent else "")
		marker(foe.at,p,label_text,tint,51,42)

const PANEL := Color("16110e")
const LINE := Color("84653d")

func meter(y: int, title: String, value: int, capacity: int, tint: Color):
	box(Vector2(14,y),195,17,tint.darkened(0.78))
	box(Vector2(14,y),195.0*value/maxi(1,capacity),17,tint)
	draw_rect(Rect2(14,y,195,17),Color("634c30"),false,1.0)
	draw_string(ThemeDB.fallback_font,Vector2(14,y+13),"%s   %d / %d" % [title,value,capacity],HORIZONTAL_ALIGNMENT_CENTER,195,12,WHITE)

func draw_hud():
	box(Vector2(0,662),922,138,PANEL)
	box(Vector2(0,662),922,28,Color("211a14"))
	box(Vector2(0,662),922,1,LINE)
	box(Vector2(0,690),922,1,LINE)
	box(Vector2(218,663),1,127,LINE)
	var me = party.get(actor,{})
	if me:
		draw_string(serif,Vector2(14,712),me.name,HORIZONTAL_ALIGNMENT_LEFT,144,19,WHITE)
		label(Vector2(165,711),"Lv. "+str(me.level),13,GOLD)
		label(Vector2(14,731),"%s    ·    AC %d    ·    %d XP" % [me.role,PartyRules.armor(me),me.xp],13,GOLD,195)
		meter(739,"HP",me.hp,me.max_hp,Color("8f2d2b"))
		meter(761,"Focus",me.focus,me.max_focus,Color("3b5d5e"))
		var resources := "Hit dice  %d" % me.get("hit_dice",0)
		if me.get("max_slots",0):
			resources += "    ·    Slots  " + PartyRules.slot_summary(me)
		var conds: Array = me.get("conditions",[])
		if conds:
			resources += "  ·  " + ", ".join(conds)
		label(Vector2(14,794),resources,12,SEA,200)
	label(Vector2(228,702),"ACTIONS",10,GOLD)
	if nearby.get_child_count():
		var x := nearby.position.x
		if x > 281:
			box(Vector2(281,698),x-286,1,LINE)
		label(Vector2(maxf(285,x),702),"TARGETS   /   HP" if combat else "NEARBY   /   STEPS",10,GOLD)
	else:
		box(Vector2(281,698),420,1,LINE)
	label(Vector2(715,702),"FIELD TOOLS",10,GOLD)
	box(Vector2(787,698),125,1,LINE)
	if combat:
		label(Vector2(14,682),"ROUND  %02d     ·     %d moves left" % [combat.round,combat.get("remaining",0)],14,GOLD,200)
		var trait_name := PartyRules.foe_trait(snapshot, focus)
		var foe_conds := PartyRules.foe_effects(snapshot, focus)
		var foe_line := "%s" % combat.name
		if trait_name:
			foe_line += " · " + trait_name
		foe_line += "   %d/%d HP" % [combat.hp,combat.max_hp]
		if foe_conds:
			foe_line += "  [" + ", ".join(foe_conds) + "]"
		label(Vector2(230,682),foe_line,14,WHITE,340)
		var intent := PartyRules.foe_intent(snapshot, focus)
		var distance: int = snapshot.get("distance",0)
		var reach: int = snapshot.get("attack_range",1)
		var right_line := "%d steps · Range %d" % [distance,reach]
		if intent:
			right_line = "Next: %s (%s)" % [intent.title, intent.detail]
		label(Vector2(555,682),right_line,13,Color("ffa397") if intent.get("bloodied",false) else (SEA if distance <= reach else GOLD),360)
	else:
		var goal := "Pearl in pack" if snapshot.inventory else "Survey %d/4" % world.get("scraps",0)
		if story:
			goal = "%d landmarks" % snapshot.get("props",[]).size()
		elif snapshot.scene.get("shore") == "carried":
			goal += "   ·   Rope"
		label(Vector2(14,682),goal,14,GOLD)

func draw_atmosphere():
	var bp: Dictionary = world.get("blueprint",{})
	var amb: String = bp.get("ambient","")
	var biome: String = story.get("biome","")
	var falling := amb == "snow" or (amb == "" and biome == "frost")
	var mote_color := Color("ffd98a")
	match amb:
		"sparks": mote_color = Color("ffb85c")
		"dust": mote_color = Color("e2cca0")
		"mist": mote_color = Color("9ab8b3")
		"embers": mote_color = Color("ff8642")
		"snow": mote_color = Color("dff4ff")
		"fireflies": mote_color = Color("d8e882")
		_:
			if biome == "frost":
				mote_color = Color("dff4ff")
			elif biome == "ember":
				mote_color = Color("ff934f")
	for i in 26:
		var seed_f := float(i) * 1.73
		var speed := 14.0 if falling else (18.0 if amb == "embers" else 8.0)
		var x := fmod(35.0 + float((i * 193) % 850) + sin(clock * 0.7 + seed_f) * 22.0 + (clock * 9.0 if falling else 0.0), 895.0)
		var y_raw := float((i * 89) % 560) + (clock * speed if falling else -clock * speed)
		var y := 66.0 + fposmod(y_raw, 575.0)
		var pulse := 0.35 + 0.45 * absf(sin(clock * 1.4 + seed_f))
		var r := 2.4 if falling else (2.0 if i % 3 == 0 else 1.4)
		draw_circle(Vector2(x, y), r * 2.4, Color(mote_color, pulse * 0.14))
		draw_circle(Vector2(x, y), r, Color(mote_color, pulse * 0.68))

func draw_vfx():
	for e in vfx:
		var t: float = e.age / 0.45
		var alpha := clampf(1.0 - t, 0.0, 1.0)
		var dst := pos(e.to) - Vector2(0, 22)
		var col := Color(e.color, alpha)
		match e.kind:
			"beam":
				if e.from >= 0 and e.from < centers.size():
					var src := pos(e.from) - Vector2(0, 24)
					draw_line(src, dst, Color(e.color, alpha * 0.45), 6.0 * (1.0 - t * 0.5), true)
					draw_line(src, dst, Color(WHITE, alpha * 0.9), 2.0, true)
				draw_arc(dst, 10.0 + t * 26.0, 0, TAU, 24, col, 2.2, true)
			"halo":
				draw_arc(dst + Vector2(0, 14 - t * 24.0), 12.0 + t * 18.0, 0, TAU, 24, col, 2.0, true)
			_:
				var span := 18.0 + t * 14.0
				draw_line(dst + Vector2(-span, -span * 0.7), dst + Vector2(span, span * 0.7), col, 3.2, true)
				draw_line(dst + Vector2(-span * 0.6, -span * 0.4), dst + Vector2(span * 0.6, span * 0.4), Color(WHITE, alpha), 1.5, true)
				draw_arc(dst, 8.0 + t * 20.0, 0, TAU, 18, Color(e.color, alpha * 0.5), 1.5, true)

func draw_enemy_card():
	if combat.is_empty() or hover not in foes:
		return
	var foe: Dictionary = foes[hover]
	var fid: String = foe.get("id", focus)
	var stats := PartyRules._foe(snapshot, fid)
	var intent := PartyRules.foe_intent(snapshot, fid)
	var effects := PartyRules.foe_effects(snapshot, fid)
	var card := Rect2(666, 102, 244, 108)
	draw_rect(card, Color("17120ef0"))
	draw_rect(card, GOLD if fid == focus else Color("85663e"), false, 1.5)
	draw_rect(card.grow(-4), Color("453421"), false, 1.0)
	var title_line := "%s  ·  %s" % [foe.name, stats.get("trait","Foe")]
	draw_string(serif, card.position + Vector2(12, 24), title_line, HORIZONTAL_ALIGNMENT_LEFT, 220, 15, GOLD if not intent.get("bloodied",false) else Color("ff8c7a"))
	var stat_line := "HP %d/%d  ·  AC %d  ·  Rng %d  ·  Spd %d" % [foe.hp, foe.max_hp, int(stats.ac) + PartyRules._adjust(snapshot), int(stats.get("range",1)), int(stats.get("speed",4))]
	label(card.position + Vector2(12, 46), stat_line, 12, WHITE, 222)
	var eff_line := "Effects: " + (", ".join(effects) if effects else "None") + ("  ·  BLOODIED" if intent.get("bloodied",false) else "")
	label(card.position + Vector2(12, 66), eff_line, 12, Color("ffa094") if intent.get("bloodied",false) else SEA, 222)
	if intent:
		label(card.position + Vector2(12, 86), "Next: " + intent.title, 12, GOLD, 222)
		label(card.position + Vector2(12, 101), intent.detail, 11, Color("c4b49a"), 222)

func draw_floaters():
	for f in floaters:
		var p := pos(f.cell) + Vector2(0, -48.0 - f.age * 36.0)
		var alpha := clampf(1.0 - maxf(0.0, (f.age - 0.55) / 0.8), 0.0, 1.0)
		var tw: float = ThemeDB.fallback_font.get_string_size(f.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		label(p + Vector2(-tw * 0.5 + 1, 1), f.text, 15, Color(0, 0, 0, alpha * 0.8))
		label(p + Vector2(-tw * 0.5, 0), f.text, 15, Color(f.color, alpha))

func _draw():
	if snapshot:
		labels.clear()
		occupied.clear()
		hits.clear()
		if combat:
			occupied.append(initiative.get_rect())
		draw_scene()
		draw_crossings()
		draw_surfaces()
		draw_props()
		draw_path()
		draw_people()
		draw_party()
		draw_set_transform(Vector2.ZERO)
		draw_atmosphere()
		draw_vfx()
		draw_labels()
		draw_enemy_card()
		draw_floaters()
		draw_hud()
	# Subtle dark vignette framing the battlemap like a candlelit tabletop
	for i in 5:
		var a := 0.22 - i * 0.04
		var pad := i * 9
		draw_rect(Rect2(0,54+pad,922,9),Color(0.04,0.03,0.02,a))
		draw_rect(Rect2(0,653-pad,922,9),Color(0.04,0.03,0.02,a))
		draw_rect(Rect2(pad,54,9,608),Color(0.04,0.03,0.02,a))
		draw_rect(Rect2(913-pad,54,9,608),Color(0.04,0.03,0.02,a))
	box(Vector2.ZERO,922,54,PANEL)
	box(Vector2(0,53),922,1,LINE)
	box(Vector2(922,0),358,800,Color("18130f"))
	box(Vector2(922,0),1,800,LINE)
	box(Vector2(926,0),1,800,Color("4a3824"))
	draw_string(serif,Vector2(939,36),"Chronicle",HORIZONTAL_ALIGNMENT_LEFT,198,26,GOLD)
	for y in [46,620]:
		box(Vector2(939,y),325,1,LINE)
		diamond(Vector2(1101,y),GOLD,0.12)
	if not snapshot:
		return
	label(Vector2(1184,32),"TURN  %03d" % snapshot.turn,13,GOLD)
	var phase: Dictionary = world.get("phase",{})
	if phase:
		label(Vector2(1078,32),str(phase.get("label","")).to_upper(),11,Color.from_string(phase.get("tint","ffcf83"),GOLD))
	label(Vector2(15,17),story.title.to_upper() if story else "L A N T E R N    R E A C H",11,GOLD,294)
	var title: String = snapshot.scene.name
	var font_size := 22
	while font_size > 15 and serif.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x > 292:
		font_size -= 1
	draw_string(serif,Vector2(14,42),title,HORIZONTAL_ALIGNMENT_LEFT,294,font_size,WHITE)

func draw_surfaces():
	var surfaces: Dictionary = snapshot.get("v5_snap", {}).get("surfaces", {})
	if surfaces.is_empty():
		return
	for hex_key in surfaces:
		var cell := int(hex_key)
		if cell < 0 or cell >= centers.size():
			continue
		var surf = surfaces[hex_key]
		var kind: String = str(surf.get("kind", surf) if surf is Dictionary else surf)
		var col: Color = SURFACE_COLORS.get(kind, Color("ff880066"))
		diamond(map_pos(cell), col, 0.78)

func open_dialogue_stage(npc: Dictionary):
	var disp := "friendly" if int(npc.get("rapport", 0)) > 0 else ("hostile" if int(npc.get("rapport", 0)) < 0 else "neutral")
	var opened := {
		"npc_id": str(npc.get("id", "")),
		"npc_name": "%s · %s" % [str(npc.get("name", "Local")), str(npc.get("role", "")).capitalize()],
		"disposition": disp,
		"rapport": int(npc.get("rapport", 0)),
		"greeting": "%s looks up as you approach." % str(npc.get("name", "They")),
		"angles": [
			{"tag": "[Persuasion DC 13]", "skill": "persuasion", "dc": 13, "text": "Appeal to their better nature and ask for their help."},
			{"tag": "[Insight DC 12]", "skill": "insight", "dc": 12, "text": "Study their posture and ask what they are holding back."},
			{"tag": "[Intimidation DC 14]", "skill": "intimidation", "dc": 14, "text": "Press hard for the truth before things turn ugly."},
			{"tag": "[Open]", "skill": "", "dc": 0, "text": "What rumors or dangers have you heard nearby?"}
		]
	}
	dialogue_stage.open_stage(opened)

func toggle_25d():
	if DisplayServer.get_name() == "headless":
		return
	if not view_25d_box:
		view_25d_box = SubViewportContainer.new()
		view_25d_box.stretch = true
		view_25d_box.position = Vector2(0, 54)
		view_25d_box.size = Vector2(922, 608)
		view_25d_box.z_index = 20
		var vp := SubViewport.new()
		vp.size = Vector2i(922, 608)
		vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
		world_25d = World25D.new()
		vp.add_child(world_25d)
		view_25d_box.add_child(vp)
		view_25d_box.visible = false
		add_child(view_25d_box)
	view_25d_box.visible = not view_25d_box.visible
	btn_25d.add_theme_color_override("font_color", GOLD if view_25d_box.visible else WHITE)
	if view_25d_box.visible and snapshot.has("v5_snap"):
		world_25d.render_snapshot(snapshot.v5_snap)

func append_stream_chunk(chunk: String):
	if chunk.is_empty():
		return
	stream_preview += chunk
	if dialogue_stage.visible:
		dialogue_stage.append_stream_chunk(chunk)
	else:
		hint.text = stream_preview.right(140)
