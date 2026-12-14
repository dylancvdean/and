extends PanelContainer

# BG3-Style Dialogue Stage (Spotlight M6 Feature).
# Displays speaker identity, disposition/rapport badge, live streamed NPC text,
# Companion Interjection cards, approval shift toasts, 2-3 dynamic tagged angles,
# and an always-ready free-text input bar.

signal angle_chosen(angle: Dictionary)
signal line_submitted(text: String)
signal dialogue_closed()

var header_label := Label.new()
var mood_label := Label.new()
var transcript := RichTextLabel.new()
var interjections_box := VBoxContainer.new()
var approval_toast := Label.new()
var angles_box := VBoxContainer.new()
var input_line := LineEdit.new()
var send_btn := Button.new()
var close_btn := Button.new()

var current_npc_id := ""
var current_angles := []
var streamed_text := ""

func _init():
	visible = false
	var root := VBoxContainer.new()
	add_child(root)
	var top := HBoxContainer.new()
	top.add_child(header_label)
	top.add_child(mood_label)
	close_btn.text = "Leave"
	close_btn.pressed.connect(func():
		visible = false
		dialogue_closed.emit())
	top.add_child(close_btn)
	root.add_child(top)

	transcript.custom_minimum_size = Vector2(520, 120)
	transcript.fit_content = true
	root.add_child(transcript)
	root.add_child(interjections_box)
	root.add_child(approval_toast)
	root.add_child(angles_box)

	var bar := HBoxContainer.new()
	input_line.placeholder_text = "Type anything to say or attempt..."
	input_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input_line.text_submitted.connect(_submit)
	send_btn.text = "Speak"
	send_btn.pressed.connect(func(): _submit(input_line.text))
	bar.add_child(input_line)
	bar.add_child(send_btn)
	root.add_child(bar)

func open_stage(opened: Dictionary) -> void:
	visible = true
	current_npc_id = str(opened.get("npc_id", ""))
	header_label.text = str(opened.get("npc_name", "Speaker"))
	mood_label.text = "[%s · Rapport %+d]" % [str(opened.get("disposition", "neutral")).capitalize(), int(opened.get("rapport", 0))]
	streamed_text = str(opened.get("greeting", ""))
	transcript.text = streamed_text
	approval_toast.text = ""
	_clear_box(interjections_box)
	set_angles(opened.get("angles", []))

func set_angles(angles: Array) -> void:
	current_angles = angles.duplicate(true)
	_clear_box(angles_box)
	for a in current_angles:
		var btn := Button.new()
		btn.text = "%s %s" % [str(a.get("tag", "")), str(a.get("text", ""))]
		btn.pressed.connect(func(): angle_chosen.emit(a))
		angles_box.add_child(btn)

func begin_stream_reply() -> void:
	streamed_text = ""
	transcript.text = ""

func append_stream_chunk(chunk: String) -> void:
	streamed_text += chunk
	transcript.text = streamed_text

func show_interjections(items: Array) -> void:
	_clear_box(interjections_box)
	for item in items:
		var card := Label.new()
		card.text = "%s chimes in: \"%s\"" % [str(item.get("name", "Companion")), str(item.get("line", ""))]
		interjections_box.add_child(card)

func show_approval_shift(companion_name: String, delta: int) -> void:
	approval_toast.text = "%s %s (%+d)" % [companion_name, "approves" if delta > 0 else "disapproves", delta]

func _submit(text: String) -> void:
	var clean := text.strip_edges()
	if clean.is_empty():
		return
	input_line.text = ""
	line_submitted.emit(clean)

static func _clear_box(box: Container) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()
