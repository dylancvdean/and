extends Control

# v5 Launch / Home Menu.
# Integrates New Campaign (12 SRD classes, 9 species, 8 backgrounds, 5-role Preset Editor,
# Grounding Mode), Resume v5 Saves, Local Models (launcher control), and Host/Join.

signal launch_campaign(config: Dictionary)

const Classes = preload("res://rules/srd_classes.gd")
const Presets = preload("res://game/presets.gd")
const PresetEditor = preload("res://client/preset_editor.gd")
const ModelSetup = preload("res://client/model_setup.gd")

var live := false
var model_status := {}
var model_request: HTTPRequest
var model_pending := false
var offer_setup := true

var bg := ColorRect.new()
var stack := Control.new()
var pages := {}
var status_lbl := Label.new()
var model_panel := ModelSetup.new()
var preset_editor := PresetEditor.new()
var save_list := ItemList.new()
var save_slots := []

# New campaign fields
var title_edit := LineEdit.new()
var slot_edit := LineEdit.new()
var hero_edit := LineEdit.new()
var class_picker := OptionButton.new()
var species_picker := OptionButton.new()
var bg_picker := OptionButton.new()
var host_chk := CheckBox.new()

# Join fields
var join_ip := LineEdit.new()
var join_port := LineEdit.new()
var join_invite := LineEdit.new()

func _ready():
	bg.color = Color(0.06, 0.07, 0.09, 1.0)
	add_child(bg)
	add_child(stack)

	_build_home()
	_build_new_campaign()
	_build_resume()
	_build_models()
	_build_join()
	open_page("home")
	_sync_viewport_size()
	if get_viewport() and not get_viewport().size_changed.is_connected(_sync_viewport_size):
		get_viewport().size_changed.connect(_sync_viewport_size)

	if OS.has_environment("AND_MODEL_CONTROL"):
		model_request = HTTPRequest.new()
		model_request.timeout = 3
		model_request.body_size_limit = 128 * 1024
		add_child(model_request)
		model_request.request_completed.connect(_on_model_response)
		var poll := Timer.new()
		poll.wait_time = 0.6
		poll.timeout.connect(_fetch_models)
		add_child(poll)
		poll.start()
		_fetch_models()

func _sync_viewport_size() -> void:
	var vp := get_viewport()
	var rect := vp.get_visible_rect().size if vp else Vector2(1280, 800)
	size = rect if rect.x >= 320.0 and rect.y >= 240.0 else Vector2(1280, 800)
	bg.position = Vector2.ZERO
	bg.size = size
	stack.position = Vector2.ZERO
	stack.size = size
	for k in pages:
		var scroll: ScrollContainer = pages[k]
		scroll.position = Vector2(64, 48)
		scroll.size = Vector2(maxf(320.0, size.x - 128.0), maxf(240.0, size.y - 88.0))

func _make_page(id: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	stack.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 14)
	scroll.add_child(box)
	pages[id] = scroll
	return box

func open_page(id: String) -> void:
	for k in pages:
		pages[k].visible = (k == id)
	if id == "resume":
		_refresh_saves()

func _build_home() -> void:
	var box := _make_page("home")
	var heading := Label.new()
	heading.text = "And RPG"
	heading.add_theme_font_size_override("font_size", 46)
	box.add_child(heading)

	var sub := Label.new()
	sub.text = "Open-Ended 5e Tabletop RPG · 2.5D World · Dual-Model AI DM"
	box.add_child(sub)

	status_lbl.text = "Living Dungeon Master · Ready" if live else "Offline / Local Models — open Local Models or launch with ./play.sh"
	box.add_child(status_lbl)

	var btns := VBoxContainer.new()
	btns.custom_minimum_size.x = 320
	btns.add_theme_constant_override("separation", 10)
	box.add_child(btns)

	for entry in [
		["New Campaign", "new"],
		["Resume Campaign", "resume"],
		["Local Models", "models"],
		["Join Multiplayer Table", "join"]
	]:
		var b := Button.new()
		b.text = entry[0]
		b.custom_minimum_size = Vector2(300, 44)
		var target: String = entry[1]
		b.pressed.connect(func(): open_page(target))
		btns.add_child(b)

func _build_new_campaign() -> void:
	var box := _make_page("new")
	var h := Label.new()
	h.text = "New Campaign"
	h.add_theme_font_size_override("font_size", 32)
	box.add_child(h)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 8)
	box.add_child(grid)

	title_edit.text = "The Ash & Iron Frontier"
	title_edit.custom_minimum_size.x = 340
	slot_edit.text = "campaign_1"
	hero_edit.text = "Rowan"

	for cid in Classes.CLASSES:
		class_picker.add_item(str(Classes.CLASSES[cid].name))
		class_picker.set_item_metadata(class_picker.item_count - 1, cid)
	for sid in Classes.SPECIES:
		species_picker.add_item(str(Classes.SPECIES[sid].name))
		species_picker.set_item_metadata(species_picker.item_count - 1, sid)
	for bid in Classes.BACKGROUNDS:
		bg_picker.add_item(str(Classes.BACKGROUNDS[bid].name))
		bg_picker.set_item_metadata(bg_picker.item_count - 1, bid)

	for pair in [
		["Campaign Title", title_edit],
		["Save Slot", slot_edit],
		["Hero Name", hero_edit],
		["Class (SRD 5e)", class_picker],
		["Species", species_picker],
		["Background", bg_picker]
	]:
		var l := Label.new()
		l.text = pair[0]
		grid.add_child(l)
		grid.add_child(pair[1])

	host_chk.text = "Host Encrypted Multiplayer Table (DTLS)"
	box.add_child(host_chk)

	box.add_child(preset_editor)

	var bar := HBoxContainer.new()
	var back := Button.new()
	back.text = "Back"
	back.pressed.connect(func(): open_page("home"))
	var start := Button.new()
	start.text = "Begin Campaign"
	start.pressed.connect(_emit_new_campaign)
	bar.add_child(back)
	bar.add_child(start)
	box.add_child(bar)

func _emit_new_campaign() -> void:
	var slot := slot_edit.text.strip_edges()
	if not slot.is_valid_identifier():
		slot = "v5_campaign"
	launch_campaign.emit({
		"mode": "new",
		"slot": slot,
		"title": title_edit.text.strip_edges() if not title_edit.text.strip_edges().is_empty() else "Untitled Frontier",
		"hero": hero_edit.text.strip_edges() if not hero_edit.text.strip_edges().is_empty() else "Rowan",
		"class_id": str(class_picker.get_item_metadata(class_picker.selected)),
		"species_id": str(species_picker.get_item_metadata(species_picker.selected)),
		"background_id": str(bg_picker.get_item_metadata(bg_picker.selected)),
		"preset": preset_editor.active_preset.duplicate(true),
		"grounding_mode": preset_editor.active_mode,
		"host": host_chk.button_pressed,
		"live": live
	})

func _build_resume() -> void:
	var box := _make_page("resume")
	var h := Label.new()
	h.text = "Resume Campaign"
	h.add_theme_font_size_override("font_size", 32)
	box.add_child(h)
	save_list.custom_minimum_size = Vector2(560, 260)
	box.add_child(save_list)
	var bar := HBoxContainer.new()
	var back := Button.new()
	back.text = "Back"
	back.pressed.connect(func(): open_page("home"))
	var resume_btn := Button.new()
	resume_btn.text = "Resume Selected"
	resume_btn.pressed.connect(func():
		var sel := save_list.get_selected_items()
		if not sel.is_empty():
			launch_campaign.emit({"mode": "resume", "slot": save_slots[sel[0]], "live": live}))
	bar.add_child(back)
	bar.add_child(resume_btn)
	box.add_child(bar)

func _refresh_saves() -> void:
	save_list.clear()
	save_slots.clear()
	var dir := DirAccess.open("user://")
	if not dir:
		return
	dir.list_dir_begin()
	var fname := dir.get_next()
	while not fname.is_empty():
		if fname.ends_with(".v5.json"):
			var slot := fname.trim_suffix(".v5.json")
			save_slots.append(slot)
			save_list.add_item(slot)
		fname = dir.get_next()
	dir.list_dir_end()

func _build_models() -> void:
	var box := _make_page("models")
	model_panel.selected.connect(func(tier: String, confirmed: bool): _fetch_models(tier, confirmed))
	model_panel.closed.connect(func(): open_page("home"))
	box.add_child(model_panel)

func _build_join() -> void:
	var box := _make_page("join")
	var h := Label.new()
	h.text = "Join Multiplayer Table"
	h.add_theme_font_size_override("font_size", 32)
	box.add_child(h)
	join_ip.text = "127.0.0.1"
	join_port.text = "7134"
	join_invite.placeholder_text = "Optional invite code (e.g. ABCD-1234)"
	for pair in [["Host Address", join_ip], ["UDP Port", join_port], ["Invite Code", join_invite]]:
		var l := Label.new()
		l.text = pair[0]
		box.add_child(l)
		box.add_child(pair[1])
	var bar := HBoxContainer.new()
	var back := Button.new()
	back.text = "Back"
	back.pressed.connect(func(): open_page("home"))
	var join_btn := Button.new()
	join_btn.text = "Join Table"
	join_btn.pressed.connect(func():
		launch_campaign.emit({
			"mode": "join",
			"host_ip": join_ip.text.strip_edges(),
			"port": int(join_port.text),
			"invite": join_invite.text.strip_edges()
		}))
	bar.add_child(back)
	bar.add_child(join_btn)
	box.add_child(bar)

func _fetch_models(tier := "", confirmed := false) -> void:
	if not model_request:
		return
	if model_pending:
		if not tier.is_empty():
			model_request.cancel_request()
		else:
			return
	var headers := PackedStringArray(["Authorization: " + OS.get_environment("AND_MODEL_TOKEN"), "Content-Type: application/json"])
	model_pending = model_request.request(
		OS.get_environment("AND_MODEL_CONTROL"),
		headers,
		HTTPClient.METHOD_POST if not tier.is_empty() else HTTPClient.METHOD_GET,
		JSON.stringify({"tier": tier, "confirm": confirmed}) if not tier.is_empty() else ""
	) == OK

func _on_model_response(result: int, code: int, _headers: PackedStringArray, bytes: PackedByteArray) -> void:
	model_pending = false
	var data = JSON.parse_string(bytes.get_string_from_utf8())
	if result != HTTPRequest.RESULT_SUCCESS or not data is Dictionary or code not in [200, 202]:
		return
	model_status = data
	var ready: bool = not str(data.get("active", "")).is_empty() and data.get("stage") not in ["downloading", "loading"]
	live = ready
	status_lbl.text = "Living Dungeon Master · Active (%s)" % str(data.get("active", "")) if ready else str(data.get("message", "Open Local Models to configure"))
	OS.set_environment("AND_LOOM_BRANCHES", str(data.get("loom", 0)))
	model_panel.configure(data)
	if offer_setup and pages.home.visible:
		offer_setup = false
		var has_model: bool = ready or bool(data.get("has_cached_model", false)) or not str(data.get("preference", "")).is_empty() or str(data.get("stage", "")) in ["downloading", "loading", "ready"]
		if not has_model:
			open_page("models")
