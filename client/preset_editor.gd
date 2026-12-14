extends PanelContainer

# Campaign Preset Editor, Grounding-Mode Selector & Optional DM Secrets Drawer.
# Exposes all 5 model roles with inline user documentation, custom preset
# editing, runtime grounding-mode switching, and hidden-by-default DM Secrets.

signal preset_updated(preset: Dictionary)
signal grounding_mode_changed(mode: String)
signal secrets_updated(notes: String)

const Campaign = preload("res://game/campaign.gd")
const Presets = preload("res://game/presets.gd")

var preset_picker := OptionButton.new()
var mode_picker := OptionButton.new()
var role_editors := {}
var peek_toggle := CheckButton.new()
var secrets_box := TextEdit.new()

var active_preset := {}
var active_mode := "balanced"

func _init():
	var root := VBoxContainer.new()
	add_child(root)

	var top := HBoxContainer.new()
	for p in Presets.list_builtin():
		preset_picker.add_item(str(p.name))
		preset_picker.set_item_metadata(preset_picker.item_count - 1, str(p.id))
	preset_picker.item_selected.connect(_on_preset_selected)
	top.add_child(preset_picker)

	for m in Campaign.GROUNDING_MODES:
		mode_picker.add_item("Grounding: " + m)
	mode_picker.item_selected.connect(func(idx: int):
		active_mode = Campaign.GROUNDING_MODES[idx]
		grounding_mode_changed.emit(active_mode))
	top.add_child(mode_picker)
	root.add_child(top)

	for role in Campaign.PRESET_ROLES:
		var doc: Dictionary = Presets.ROLE_DOCS[role]
		var lbl := Label.new()
		lbl.text = "%s — %s" % [doc.title, doc.summary]
		root.add_child(lbl)
		var ed := TextEdit.new()
		ed.custom_minimum_size = Vector2(460, 56)
		ed.text_changed.connect(func():
			if Presets.update_role(active_preset, role, ed.text):
				preset_updated.emit(active_preset.duplicate(true)))
		root.add_child(ed)
		role_editors[role] = ed

	# Optional Peek / Edit DM Secrets drawer (hidden by default so solo players aren't spoiled)
	peek_toggle.text = "Peek / Edit DM Secrets (Spoilers)"
	peek_toggle.button_pressed = false
	peek_toggle.toggled.connect(func(on: bool): secrets_box.visible = on)
	root.add_child(peek_toggle)

	secrets_box.visible = false
	secrets_box.custom_minimum_size = Vector2(460, 80)
	secrets_box.text_changed.connect(func(): secrets_updated.emit(secrets_box.text))
	root.add_child(secrets_box)

	load_preset(Presets.get_builtin("dark_fantasy"), "balanced")

func load_preset(preset: Dictionary, grounding_mode := "balanced", secret_notes := "") -> void:
	active_preset = preset.duplicate(true)
	active_mode = grounding_mode if grounding_mode in Campaign.GROUNDING_MODES else "balanced"
	var midx := Campaign.GROUNDING_MODES.find(active_mode)
	if midx >= 0:
		mode_picker.select(midx)
	for role in Campaign.PRESET_ROLES:
		role_editors[role].text = str(active_preset.get("roles", {}).get(role, ""))
	secrets_box.text = secret_notes
	peek_toggle.button_pressed = false
	secrets_box.visible = false

func _on_preset_selected(idx: int) -> void:
	var pid: String = str(preset_picker.get_item_metadata(idx))
	var chosen := Presets.get_builtin(pid)
	if not chosen.is_empty():
		load_preset(chosen, active_mode, secrets_box.text)
		preset_updated.emit(active_preset.duplicate(true))
