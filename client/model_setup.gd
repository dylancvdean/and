extends VBoxContainer

signal selected(id: String, confirmed: bool)
signal closed

const GIB := 1073741824.0
var options := ItemList.new()
var summary := Label.new()
var status := Label.new()
var progress := ProgressBar.new()
var apply := Button.new()
var dialog := ConfirmationDialog.new()
var rows := []
var current := {}
var confirming := ""

func _ready():
	add_theme_constant_override("separation",12)
	var title := Label.new()
	title.text = "Local models"
	title.add_theme_font_size_override("font_size",38)
	add_child(title)
	var subtitle := Label.new()
	subtitle.text = "Choose a narration and rules model pair. Only the table host needs models."
	add_child(subtitle)
	options.custom_minimum_size.y = 230
	options.item_selected.connect(func(_index): describe())
	add_child(options)
	for item in [summary,status]:
		item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		add_child(item)
	summary.custom_minimum_size.y = 88
	status.custom_minimum_size.y = 46
	add_child(progress)
	var actions := HBoxContainer.new()
	add_child(actions)
	var back := Button.new()
	back.text = "Back to Home"
	back.pressed.connect(func(): closed.emit())
	actions.add_child(back)
	apply.pressed.connect(choose)
	actions.add_child(apply)
	add_child(dialog)
	dialog.title = "Preset exceeds available memory"
	dialog.ok_button_text = "Try anyway"
	dialog.confirmed.connect(func(): selected.emit(confirming,true))
	describe()

func configure(data: Dictionary):
	current = data
	var entries: Array = current.get("tiers",[])
	if entries != rows:
		rows = entries
		options.clear()
		var preferred = current.get("tier") if current.get("stage") == "confirmation" else current.get("preference")
		for i in rows.size():
			var row: Dictionary = rows[i]
			var mark := "  ·  Recommended" if row.id == current.get("recommended") else ""
			options.add_item("%s  ·  %s%s" % [row.title,row.fit.capitalize(),mark])
			options.set_item_tooltip(i,"%s + %s" % [row.base,row.rules])
			if row.id == preferred or (not preferred and mark):
				options.select(i)
	describe()

func describe():
	var pending: bool = current.get("stage","") in ["downloading","loading"]
	var indexes := options.get_selected_items()
	apply.disabled = pending or indexes.is_empty()
	apply.text = "Download and activate"
	if not indexes.is_empty():
		var row: Dictionary = rows[indexes[0]]
		var fit: String = "Estimated fit" if row.fit == "fits" else "Warning: " + row.fit
		summary.text = "Narration: %s\nRules: %s\n%.1f GiB total models · %s: %.1f GiB needed / %.1f GiB available" % [
			row.base,row.rules,float(row.download)/GIB,fit,float(row.need)/GIB,float(row.available)/GIB]
		if row.id == current.get("active"):
			apply.text = "Active"
			apply.disabled = true
	else:
		summary.text = "Detecting this machine…"
	status.text = current.get("message","")
	var total = current.get("total")
	progress.visible = pending
	progress.indeterminate = not total
	progress.value = float(current.get("received",0)) * 100.0 / float(total) if total else 0.0

func choose():
	var indexes := options.get_selected_items()
	if apply.disabled or indexes.is_empty():
		return
	var row: Dictionary = rows[indexes[0]]
	if row.fit == "too big":
		confirming = row.id
		dialog.dialog_text = "%.1f GiB estimated; %.1f GiB available. Setup may fail or the system may run out of memory." % [
			float(row.need)/GIB,float(row.available)/GIB]
		dialog.popup_centered()
	else:
		selected.emit(row.id,false)
