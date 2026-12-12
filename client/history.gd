extends PanelContainer

signal requested(action: String)
signal browse(before: int, query: String)

const Dashboard = preload("res://client/dashboard.gd")
var search := LineEdit.new()
var book := RichTextLabel.new()
var summary := Label.new()
var older := Button.new()
var newer := Button.new()
var branch := HBoxContainer.new()
var slot := LineEdit.new()
var turns := OptionButton.new()
var cursors := [-1]
var query := ""
var next := -1

func button(parent, control: Button, title: String, callback):
	control.text = title
	Dashboard.compact(control)
	control.pressed.connect(callback)
	parent.add_child(control)

func _ready():
	position = Vector2(12,61)
	size = Vector2(898,590)
	add_theme_stylebox_override("panel",Dashboard.style(Color("171e28"),14))
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation",8)
	add_child(layout)
	var bar := HBoxContainer.new()
	layout.add_child(bar)
	var title := Label.new()
	title.text = "Campaign history"
	title.add_theme_font_size_override("font_size",24)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	bar.add_child(title)
	button(bar,Button.new(),"Close  ×",hide)
	var find_bar := HBoxContainer.new()
	layout.add_child(find_bar)
	search.placeholder_text = "Search dialogue, people or outcomes…"
	search.max_length = 80
	search.size_flags_horizontal = SIZE_EXPAND_FILL
	search.clear_button_enabled = true
	search.text_submitted.connect(find)
	find_bar.add_child(search)
	button(find_bar,Button.new(),"Search",func(): find(search.text))
	button(find_bar,Button.new(),"Latest",func(): find(""))
	layout.add_child(summary)
	summary.add_theme_color_override("font_color",Dashboard.GOLD)
	book.size_flags_vertical = SIZE_EXPAND_FILL
	book.add_theme_font_size_override("normal_font_size",16)
	book.add_theme_constant_override("line_separation",4)
	book.selection_enabled = true
	layout.add_child(book)
	var navigation := HBoxContainer.new()
	layout.add_child(navigation)
	button(navigation,newer,"‹  Newer",back)
	button(navigation,older,"Older  ›",forward)
	layout.add_child(branch)
	slot.max_length = 40
	slot.placeholder_text = "New save name"
	slot.size_flags_horizontal = SIZE_EXPAND_FILL
	branch.add_child(slot)
	branch.add_child(turns)
	turns.custom_minimum_size.x = 140
	button(branch,Button.new(),"Continue in new branch",fork)
	hide()

func show_page(data: Dictionary, _id: String):
	branch.visible = data.get("can_fork",false)
	slot.clear()
	show()
	find("")

func fork():
	var name_text := slot.text.strip_edges()
	if not name_text.is_valid_identifier():
		summary.text = "Use letters, digits or underscores. Start with a letter."
		return
	hide()
	var suffix := "" if turns.selected <= 0 else " " + str(turns.get_selected_id())
	requested.emit("/fork " + name_text + suffix)

func find(value: String):
	query = value.strip_edges()
	search.text = query
	cursors = [-1]
	fetch()

func back():
	if cursors.size() > 1:
		cursors.pop_back()
		fetch()

func forward():
	if next > 0:
		cursors.append(next)
		fetch()

func fetch():
	newer.disabled = true
	older.disabled = true
	summary.text = "Reading journal…"
	browse.emit(cursors.back(),query)

func receive(page: Dictionary):
	if not visible or page.query != query or page.before != cursors.back():
		return
	next = page.next
	older.disabled = next == -1
	newer.disabled = cursors.size() <= 1
	book.clear()
	turns.clear()
	turns.add_item("Current turn")
	if page.error:
		summary.text = page.error
		return
	if page.rows.is_empty():
		summary.text = "No matches here. Try older entries." if next > 0 else "No matching entries."
		return
	summary.text = "Turns %d – %d   ·   Newest first" % [page.rows.back().turn,page.rows.front().turn]
	for row in page.rows:
		if row.get("checkpoint",false):
			turns.add_item("Turn %d" % row.turn,row.turn)
		book.push_color(Dashboard.SEA)
		book.add_text("TURN   %03d\n" % row.turn)
		book.pop()
		book.push_color(Dashboard.WHITE)
		book.add_text(row.text + "\n\n")
		book.pop()
	book.scroll_to_line(0)
