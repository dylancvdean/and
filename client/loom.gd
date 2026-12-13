extends PanelContainer

signal requested(action: String)

const Dashboard = preload("res://client/dashboard.gd")
const Models = preload("res://inference/models.gd")
const Content = preload("res://engine/content.gd")
const WHITE = Dashboard.WHITE
const GOLD = Dashboard.GOLD
const SEA = Dashboard.SEA

var snapshot: Dictionary = {}
var tab := "loom"
var branches: Array = []
var body := VBoxContainer.new()
var scroller := ScrollContainer.new()
var heading := Label.new()
var tab_loom := Button.new()
var tab_cfg := Button.new()
var tab_xml := Button.new()
var status_label := Label.new()
var draft_cfg: Dictionary = Models.DEFAULTS.duplicate()

func _ready():
	position = Vector2(12, 61)
	size = Vector2(898, 590)
	var panel_box := Dashboard.style(Dashboard.WALNUT, 16, Color("8d6d43"))
	panel_box.set_border_width_all(2)
	add_theme_stylebox_override("panel", panel_box)
	var layout := VBoxContainer.new()
	add_child(layout)
	layout.add_theme_constant_override("separation", 8)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	layout.add_child(bar)
	bar.add_child(heading)
	heading.add_theme_font_override("font", Dashboard.serif_font())
	heading.add_theme_font_size_override("font_size", 24)
	heading.add_theme_color_override("font_color", GOLD)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_loom.text = "DM Loom"
	Dashboard.compact(tab_loom)
	tab_loom.pressed.connect(func(): switch_tab("loom"))
	bar.add_child(tab_loom)
	tab_cfg.text = "Model Config"
	Dashboard.compact(tab_cfg)
	tab_cfg.pressed.connect(func(): switch_tab("config"))
	bar.add_child(tab_cfg)
	tab_xml.text = "World XML"
	Dashboard.compact(tab_xml)
	tab_xml.pressed.connect(func(): switch_tab("xml"))
	bar.add_child(tab_xml)
	var close_btn := Button.new()
	close_btn.text = "Close  ×"
	Dashboard.compact(close_btn)
	close_btn.pressed.connect(hide)
	bar.add_child(close_btn)
	layout.add_child(HSeparator.new())
	layout.add_child(scroller)
	scroller.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroller.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_theme_constant_override("separation", 10)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroller.add_child(body)
	hide()

func show_page(data: Dictionary):
	snapshot = data
	draft_cfg = Models.sanitize(data.get("model_config", Models.DEFAULTS))
	show()
	rebuild()

func receive(candidates: Array):
	branches = candidates.duplicate()
	tab = "loom"
	show()
	rebuild()

func switch_tab(which: String):
	tab = which
	rebuild()

func _note(text: String, color := WHITE, font_size := 15, parent = body) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_size_override("font_size", font_size)
	parent.add_child(l)
	return l

func _btn(parent, text: String, callback, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	if primary:
		Dashboard.crimson(b)
	else:
		Dashboard.compact(b)
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func rebuild():
	for child in body.get_children():
		body.remove_child(child)
		child.queue_free()
	heading.text = {"loom":"DM Loom","config":"Base Model Coherence & Sampling","xml":"Declarative World-Pack XML"}.get(tab,"DM Loom")
	tab_loom.add_theme_color_override("font_color", GOLD if tab == "loom" else WHITE)
	tab_cfg.add_theme_color_override("font_color", GOLD if tab == "config" else WHITE)
	tab_xml.add_theme_color_override("font_color", GOLD if tab == "xml" else WHITE)
	scroller.scroll_vertical = 0
	if tab == "loom":
		_build_loom()
	elif tab == "config":
		_build_config()
	else:
		_build_xml()

func _build_loom():
	var live: bool = snapshot.get("live_models", false)
	_note("Roll parallel continuations from the Base Model for the latest turn, pick a branch, or edit the prose and DM Notes directly." if live else "Scripted preview mode: roll stylistic branches, hand-edit the latest DM narration, or tune Model Config for your next live session.", SEA, 14)
	var latest: String = snapshot.journal.back() if snapshot.get("journal", []) else ""
	var latest_box := PanelContainer.new()
	latest_box.add_theme_stylebox_override("panel", Dashboard.style(Color("120e0b"), 10, Color("5c462c")))
	body.add_child(latest_box)
	var latest_lbl := _note("LATEST ENTRY\n" + latest, WHITE, 14, latest_box)
	latest_lbl.add_theme_font_override("font", Dashboard.serif_font())
	var edit_box := TextEdit.new()
	edit_box.custom_minimum_size = Vector2(0, 74)
	edit_box.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	edit_box.placeholder_text = "Write or refine the DM narration for this turn…"
	edit_box.add_theme_stylebox_override("normal", Dashboard.style(Color("120e0b"), 8, Color("6e5435")))
	edit_box.add_theme_color_override("font_color", WHITE)
	edit_box.add_theme_font_size_override("font_size", 15)
	var dm_pos := latest.rfind("\nDM: ")
	if dm_pos >= 0:
		edit_box.text = latest.substr(dm_pos + 5)
	var controls := HBoxContainer.new()
	controls.add_theme_constant_override("separation", 10)
	body.add_child(controls)
	_btn(controls, "Weave %d Branches" % int(draft_cfg.loom_branches), func():
		status_label.text = "Weaving branches from the Base Model…"
		requested.emit("/loom")
	, true)
	_btn(controls, "Commit Custom Narration", func():
		var prose := edit_box.text.strip_edges().replace("\n", " ")
		if prose:
			requested.emit("/loom_pick " + prose)
			hide()
	)
	status_label = _note("" if branches else "Click 'Weave Branches' to generate parallel DM continuations.", GOLD, 13)
	if branches:
		_note("ROLLED BRANCHES", GOLD, 13)
		for i in branches.size():
			var text: String = branches[i]
			var card := PanelContainer.new()
			card.add_theme_stylebox_override("panel", Dashboard.style(Color("1f1813"), 10, Color("7d5f39")))
			body.add_child(card)
			var vbox := VBoxContainer.new()
			vbox.add_theme_constant_override("separation", 6)
			card.add_child(vbox)
			var prose_lbl := _note("Branch %d  ·  %s" % [i + 1, text], WHITE, 15, vbox)
			prose_lbl.add_theme_font_override("font", Dashboard.serif_font())
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			vbox.add_child(row)
			_btn(row, "Choose Branch", func():
				requested.emit("/loom_pick " + text)
				hide()
			, true)
			_btn(row, "Load into Editor", func():
				edit_box.text = text
				edit_box.grab_focus()
			)
	_note("INLINE NARRATION EDITOR", GOLD, 13)
	body.add_child(edit_box)
	body.add_child(HSeparator.new())
	_note("LIVE DM NOTES / TONE GUIDE  (Prepended to Base Model completions)", GOLD, 13)
	var guide_box := TextEdit.new()
	guide_box.custom_minimum_size = Vector2(0, 88)
	guide_box.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	guide_box.text = str(snapshot.get("guide", ""))
	guide_box.add_theme_stylebox_override("normal", Dashboard.style(Color("120e0b"), 8, Color("6e5435")))
	guide_box.add_theme_color_override("font_color", WHITE)
	guide_box.add_theme_font_size_override("font_size", 14)
	body.add_child(guide_box)
	_btn(body, "Save Live DM Notes", func():
		var g := guide_box.text.strip_edges().replace("\n", " ")
		if g:
			requested.emit("/guide " + g)
	)

func _slider_row(label_text: String, key: String, min_v: float, max_v: float, step_v: float, fmt: String, help: String):
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	body.add_child(row)
	var name_lbl := _note(label_text, WHITE, 15, row)
	name_lbl.custom_minimum_size.x = 220
	name_lbl.size_flags_horizontal = Control.SIZE_FILL
	name_lbl.tooltip_text = help
	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step_v
	slider.value = float(draft_cfg[key])
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.tooltip_text = help
	row.add_child(slider)
	var val_lbl := Label.new()
	val_lbl.custom_minimum_size.x = 70
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.add_theme_color_override("font_color", GOLD)
	val_lbl.add_theme_font_size_override("font_size", 15)
	val_lbl.text = fmt % slider.value
	row.add_child(val_lbl)
	slider.value_changed.connect(func(v):
		draft_cfg[key] = int(round(v)) if step_v >= 1.0 else v
		val_lbl.text = fmt % v
	)

func _build_config():
	_note("Tune pretrained Base Model sampling and coherence controls. Min-P and Repetition Penalty keep raw base-model completions vivid without looping or drifting. Saved to user://model_config.json and applied immediately.", SEA, 14)
	_note("CURATED PRESETS", GOLD, 13)
	var presets_row := HFlowContainer.new()
	presets_row.add_theme_constant_override("h_separation", 8)
	body.add_child(presets_row)
	for preset_name in Models.PRESETS:
		_btn(presets_row, preset_name, func():
			draft_cfg = Models.PRESETS[preset_name].duplicate()
			rebuild()
		)
	body.add_child(HSeparator.new())
	_slider_row("Base Temperature", "base_temp", 0.0, 1.8, 0.02, "%.2f", "Higher = wilder prose; 0.65–0.80 is the sweet spot for dark-fantasy narration.")
	_slider_row("Min-P (Coherence)", "base_min_p", 0.0, 0.30, 0.01, "%.2f", "Filters improbable tail tokens relative to the top token. 0.05–0.08 dramatically improves base-model coherence.")
	_slider_row("Top-P (Nucleus)", "base_top_p", 0.50, 1.0, 0.01, "%.2f", "Cumulative probability cutoff.")
	_slider_row("Repetition Penalty", "base_rep_penalty", 1.0, 1.50, 0.01, "%.2f", "Penalizes repeated phrases and loops (1.10–1.18 recommended for base models).")
	_slider_row("Repetition Window", "base_rep_window", 16, 512, 16, "%d tok", "Number of recent tokens checked by repetition and presence penalties.")
	_slider_row("Presence Penalty", "base_presence", 0.0, 1.0, 0.05, "%.2f", "Encourages fresh imagery and vocabulary.")
	_slider_row("Base Max Tokens", "base_max_tokens", 64, 400, 16, "%d tok", "Maximum length of each DM completion.")
	_slider_row("Instruct Temperature", "instruct_temp", 0.0, 0.8, 0.02, "%.2f", "Keep low (0.0–0.15) for reliable JSON tool/blueprint extraction.")
	_slider_row("Loom Branches", "loom_branches", 2, 5, 1, "%d", "Number of parallel DM continuations rolled when weaving in the Loom.")
	var guard_toggle := CheckButton.new()
	guard_toggle.text = "Instruct Guardrail Review (reject base-model contradictions of rules/state)"
	guard_toggle.button_pressed = bool(draft_cfg.review_guard)
	guard_toggle.add_theme_color_override("font_color", WHITE)
	guard_toggle.toggled.connect(func(on): draft_cfg.review_guard = on)
	body.add_child(guard_toggle)
	var save_row := HBoxContainer.new()
	save_row.add_theme_constant_override("separation", 10)
	body.add_child(save_row)
	_btn(save_row, "Apply & Save Model Config", func():
		requested.emit("/model_config " + JSON.stringify(draft_cfg))
	, true)
	_btn(save_row, "Reset Defaults", func():
		draft_cfg = Models.DEFAULTS.duplicate()
		rebuild()
	)

func _build_xml():
	_note("Inspect, validate, and export the current area's declarative XML representation (blueprint, obstacles, exits, residents, and entities) for custom content packs.", SEA, 14)
	var xml_box := TextEdit.new()
	xml_box.custom_minimum_size = Vector2(0, 360)
	xml_box.text = Content.export_xml(snapshot)
	xml_box.add_theme_stylebox_override("normal", Dashboard.style(Color("120e0b"), 10, Color("6e5435")))
	xml_box.add_theme_color_override("font_color", WHITE)
	xml_box.add_theme_font_size_override("font_size", 13)
	body.add_child(xml_box)
	var feedback := _note("", GOLD, 14)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	body.add_child(row)
	_btn(row, "Validate XML", func():
		var res := Content.validate_xml_string(xml_box.text)
		feedback.text = ("✓ " if res.ok else "✕ ") + res.summary
		feedback.add_theme_color_override("font_color", SEA if res.ok else Color("ff8c7a"))
	)
	_btn(row, "Export Pack to user://packs/", func():
		var res := Content.validate_xml_string(xml_box.text)
		if not res.ok:
			feedback.text = "✕ Fix XML before exporting: " + res.summary
			feedback.add_theme_color_override("font_color", Color("ff8c7a"))
			return
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://packs"))
		var slug := str(snapshot.get("scene", {}).get("name", "area")).to_lower().replace(" ", "_").replace("'", "")
		var path := "user://packs/" + slug + ".xml"
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file:
			file.store_string(xml_box.text)
			feedback.text = "✓ Exported to " + path + " (" + res.summary + ")"
			feedback.add_theme_color_override("font_color", SEA)
		else:
			feedback.text = "✕ Could not write " + path
			feedback.add_theme_color_override("font_color", Color("ff8c7a"))
	, true)
