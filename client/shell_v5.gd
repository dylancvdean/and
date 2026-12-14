extends Node

# Unified v5 Desktop Runtime Shell.
# Composes the 2.5D Godot 3D World, Tactile 3D Dice Tray, BG3 Dialogue Stage,
# Paper-Doll Inventory/Sheet, 5-Role Preset Editor, Visual Loom Tree, and Neural Audio.

signal action_submitted(text: String)
signal hex_move_requested(hex_id: int)
signal dialogue_requested(npc_id: String)
signal dialogue_spoken(npc_id: String, text: String, angle: Dictionary)
signal grounding_changed(mode: String)
signal preset_changed(preset: Dictionary)
signal secrets_changed(notes: String)
signal rest_requested(kind: String)
signal menu_requested()

const World2DV5 = preload("res://client/world_2d_v5.gd")
const World25D = preload("res://client/world_25d.gd")
const DiceTray = preload("res://client/dice_tray.gd")
const DialogueStage = preload("res://client/dialogue_stage.gd")
const PaperDoll = preload("res://client/paper_doll.gd")
const PresetEditor = preload("res://client/preset_editor.gd")
const LoomTree = preload("res://client/loom_tree.gd")
const NeuralAudio = preload("res://client/neural_audio.gd")

var world_2d := World2DV5.new()
var world_3d := World25D.new()
var use_3d := false
var world: Node = world_2d
var ui_layer := CanvasLayer.new()
var dice_tray := DiceTray.new()
var dialogue_stage := DialogueStage.new()
var paper_doll := PaperDoll.new()
var preset_editor := PresetEditor.new()
var loom_tree := LoomTree.new()
var audio := NeuralAudio.new()

var top_bar := HBoxContainer.new()
var title_label := Label.new()
var clock_label := Label.new()
var status_label := Label.new()
var view_toggle_btn := Button.new()
var journal_box := RichTextLabel.new()
var input_line := LineEdit.new()
var send_btn := Button.new()
var talk_btn := Button.new()

var active_actor_id := ""
var nearest_npc_id := ""
var orbiting := false
var panning := false
var last_snapshot := {}

func _init():
	add_child(world_2d)
	add_child(world_3d)
	world_2d.visible = true
	world_3d.visible = false
	world = world_2d
	add_child(audio)
	add_child(ui_layer)
	for w in [world_2d, world_3d]:
		w.hex_clicked.connect(func(hx: int): hex_move_requested.emit(hx))
		w.actor_clicked.connect(func(aid: String): dialogue_requested.emit(aid))
	_build_ui()

func _build_ui() -> void:
	var root_ctrl := Control.new()
	root_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(root_ctrl)

	# Top HUD bar
	var top_panel := PanelContainer.new()
	top_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_panel.offset_bottom = 44
	top_panel.add_child(top_bar)
	top_bar.add_child(title_label)
	top_bar.add_child(clock_label)
	status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(status_label)

	_add_toggle_btn("Sheet", paper_doll)
	_add_toggle_btn("Presets", preset_editor)
	_add_toggle_btn("Loom", loom_tree)

	view_toggle_btn.text = "View: 2D"
	view_toggle_btn.pressed.connect(toggle_view_mode)
	top_bar.add_child(view_toggle_btn)

	talk_btn.text = "Talk"
	talk_btn.pressed.connect(func():
		if not nearest_npc_id.is_empty():
			dialogue_requested.emit(nearest_npc_id))
	top_bar.add_child(talk_btn)

	var sr_btn := Button.new()
	sr_btn.text = "Short Rest"
	sr_btn.pressed.connect(func(): rest_requested.emit("short"))
	top_bar.add_child(sr_btn)

	var lr_btn := Button.new()
	lr_btn.text = "Long Rest"
	lr_btn.pressed.connect(func(): rest_requested.emit("long"))
	top_bar.add_child(lr_btn)

	var menu_btn := Button.new()
	menu_btn.text = "Menu"
	menu_btn.pressed.connect(func(): menu_requested.emit())
	top_bar.add_child(menu_btn)
	root_ctrl.add_child(top_panel)

	# Right sidebar: DM Journal / Chat & Freeform Action Bar
	var chat_panel := PanelContainer.new()
	chat_panel.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	chat_panel.offset_left = -392
	chat_panel.offset_right = -12
	chat_panel.offset_top = 52
	chat_panel.offset_bottom = -12
	var bvbox := VBoxContainer.new()
	chat_panel.add_child(bvbox)
	var chat_hdr := Label.new()
	chat_hdr.text = "Tabletop Chronicle & DM"
	bvbox.add_child(chat_hdr)
	journal_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	journal_box.scroll_following = true
	bvbox.add_child(journal_box)
	var ibar := HBoxContainer.new()
	input_line.placeholder_text = "Describe any action, stunt, or question..."
	input_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input_line.text_submitted.connect(_on_submit)
	send_btn.text = "Act"
	send_btn.pressed.connect(func(): _on_submit(input_line.text))
	ibar.add_child(input_line)
	ibar.add_child(send_btn)
	bvbox.add_child(ibar)
	root_ctrl.add_child(chat_panel)

	# Dockable drawers (Sheet, Presets, Loom) open beside the right chat sidebar
	for panel in [paper_doll, preset_editor, loom_tree]:
		panel.visible = false
		panel.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
		panel.offset_left = -890
		panel.offset_right = -404
		panel.offset_top = 52
		panel.offset_bottom = -12
		root_ctrl.add_child(panel)

	# Spotlight overlays: Dialogue Stage & 3D Dice Tray
	dialogue_stage.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	dialogue_stage.offset_left = -300
	dialogue_stage.offset_right = 300
	dialogue_stage.offset_top = -340
	dialogue_stage.offset_bottom = -20
	root_ctrl.add_child(dialogue_stage)

	dice_tray.set_anchors_preset(Control.PRESET_CENTER)
	dice_tray.offset_left = -140
	dice_tray.offset_right = 140
	dice_tray.offset_top = -140
	dice_tray.offset_bottom = 140
	root_ctrl.add_child(dice_tray)

	# Wire child signals
	dialogue_stage.angle_chosen.connect(func(angle: Dictionary):
		dialogue_spoken.emit(dialogue_stage.current_npc_id, str(angle.get("text", "")), angle))
	dialogue_stage.line_submitted.connect(func(text: String):
		dialogue_spoken.emit(dialogue_stage.current_npc_id, text, {}))
	preset_editor.grounding_mode_changed.connect(func(m: String): grounding_changed.emit(m))
	preset_editor.preset_updated.connect(func(p: Dictionary): preset_changed.emit(p))
	preset_editor.secrets_updated.connect(func(n: String): secrets_changed.emit(n))

func _add_toggle_btn(label: String, target: Control) -> void:
	var btn := Button.new()
	btn.text = label
	btn.pressed.connect(func():
		var show := not target.visible
		for p in [paper_doll, preset_editor, loom_tree]:
			p.visible = false
		target.visible = show)
	top_bar.add_child(btn)

func _on_submit(text: String) -> void:
	var clean := text.strip_edges()
	if clean.is_empty():
		return
	input_line.text = ""
	action_submitted.emit(clean)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			world.handle_click(event.position)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			if event.shift_pressed:
				panning = event.pressed
			else:
				orbiting = event.pressed
		elif event.button_index == MOUSE_BUTTON_MIDDLE:
			panning = event.pressed
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			world.orbit_delta(0.0, 0.0, -1.5)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			world.orbit_delta(0.0, 0.0, 1.5)
	elif event is InputEventMouseMotion:
		if orbiting:
			world.orbit_delta(-event.relative.x * 0.008, -event.relative.y * 0.005, 0.0)
		elif panning:
			world.pan_camera(Vector2(-event.relative.x, event.relative.y) * 0.03)
		else:
			world.update_hover(event.position)
	elif event is InputEventKey and event.pressed:
		if event.keycode == KEY_SPACE and dice_tray.animating:
			dice_tray.skip_animation()
		elif not (get_viewport().gui_get_focus_owner() is LineEdit or get_viewport().gui_get_focus_owner() is TextEdit):
			match event.keycode:
				KEY_W, KEY_UP: world.pan_camera(Vector2(0.0, 1.2))
				KEY_S, KEY_DOWN: world.pan_camera(Vector2(0.0, -1.2))
				KEY_A, KEY_LEFT: world.pan_camera(Vector2(-1.2, 0.0))
				KEY_D, KEY_RIGHT: world.pan_camera(Vector2(1.2, 0.0))
				KEY_F:
					if not active_actor_id.is_empty():
						world.frame_actor(active_actor_id)

func set_status(text: String) -> void:
	status_label.text = text

func append_stream_chunk(chunk: String) -> void:
	journal_box.text += chunk

func toggle_view_mode() -> void:
	use_3d = not use_3d
	world_2d.visible = not use_3d
	world_3d.visible = use_3d
	world = world_3d if use_3d else world_2d
	view_toggle_btn.text = "View: 3D" if use_3d else "View: 2D"
	if not last_snapshot.is_empty():
		world.render_snapshot(last_snapshot)
		if not active_actor_id.is_empty():
			world.frame_actor(active_actor_id)

func render_snapshot(snap: Dictionary, actor_id: String, preset := {}, secret_notes := "") -> void:
	last_snapshot = snap.duplicate(true)
	active_actor_id = actor_id
	title_label.text = "%s · %s" % [str(snap.get("title", "And RPG")), str(snap.get("site", {}).get("name", ""))]
	var clk: Dictionary = snap.get("clock", {"day": 1, "hour": 9, "minute": 0})
	clock_label.text = "Day %d · %02d:%02d · [%s]" % [int(clk.day), int(clk.hour), int(clk.minute), str(snap.get("grounding_mode", "balanced"))]
	world_2d.render_snapshot(snap)
	world_3d.render_snapshot(snap)
	if not actor_id.is_empty():
		world.frame_actor(actor_id)
		paper_doll.render_actor(snap, actor_id)
	# Find first alive NPC at site for quick Talk button
	nearest_npc_id = ""
	for aid in snap.get("actors", {}):
		var a: Dictionary = snap.actors[aid]
		if a.get("control") == "npc" and a.get("alive", true):
			nearest_npc_id = aid
			break
	talk_btn.disabled = nearest_npc_id.is_empty()
	journal_box.text = "\n\n".join(snap.get("journal", []))
	if not preset.is_empty():
		preset_editor.load_preset(preset, str(snap.get("grounding_mode", "balanced")), secret_notes)
