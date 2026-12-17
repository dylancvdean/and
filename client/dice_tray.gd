extends PanelContainer

# A flat faceted die. The host supplies the result. The animation consumes no RNG.
class Die extends Control:
	var angle := 0.0
	var face := "?"

	func _draw():
		var center := size * 0.5
		var rim := PackedVector2Array()
		var core := PackedVector2Array()
		for i in 6:
			var axis := Vector2.UP.rotated(angle + i * TAU / 6.0)
			rim.append(center + axis * 61)
			if i % 2 == 0:
				core.append(center + axis * 39)
		var line := Color("e1bf78")
		for i in 3:
			var a := core[i]
			var b := core[(i + 1) % 3]
			var tip := rim[2 * i + 1]
			var left := rim[2 * i]
			var right := rim[(2 * i + 2) % 6]
			draw_colored_polygon([left,tip,a],Color("245357"))
			draw_colored_polygon([a,tip,b],Color("327573"))
			draw_colored_polygon([tip,right,b],Color("193e46"))
			draw_polyline([left,tip,right,b,tip,a,left],line,1.5,true)
		draw_colored_polygon(core,Color("122c35"))
		draw_polyline([core[0],core[1],core[2],core[0]],line,1.6,true)
		draw_string(ThemeDB.fallback_font,center + Vector2(-28,9),face,HORIZONTAL_ALIGNMENT_CENTER,56,23,Color("ffebbd"))

signal roll_finished(result: Dictionary)
signal dismissed()

var title_label := Label.new()
var dc_label := Label.new()
var bonus_box := HBoxContainer.new()
var total_label := Label.new()
var verdict_label := Label.new()
var skip_btn := Button.new()
var die_art := Die.new()

var active_roll := {}
var phase := "idle" # idle | ready | rolling | done
var animating := false
var anim_elapsed := 0.0
var anim_duration := 0.85

func _init():
	visible = false
	var root := VBoxContainer.new()
	add_child(root)
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dc_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	total_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	verdict_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(title_label)
	root.add_child(dc_label)

	die_art.custom_minimum_size = Vector2(220,140)
	die_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(die_art)

	root.add_child(bonus_box)
	root.add_child(total_label)
	root.add_child(verdict_label)
	skip_btn.text = "Roll (Space)"
	skip_btn.pressed.connect(on_primary_action)
	root.add_child(skip_btn)

# Starts a dice presentation from an authoritative host check result.
# `spec`: {actor_name, skill, dc, die, alt_die (optional), mode ("normal"|"advantage"|"disadvantage"),
#          bonuses: [{"label": "+3 CHA", "value": 3}, {"label": "+1d4 Guidance", "value": 3}], success: bool}
func present_roll(spec: Dictionary, auto_start := true) -> void:
	active_roll = spec.duplicate(true)
	die_art.angle = 0.0
	die_art.face = "?"
	die_art.queue_redraw()
	anim_elapsed = 0.0
	visible = true
	title_label.text = "%s · %s" % [str(spec.get("actor_name", "Hero")), str(spec.get("skill", "Check")).capitalize()]
	dc_label.text = "Target DC %d" % int(spec.get("dc", 12))
	for child in bonus_box.get_children():
		bonus_box.remove_child(child)
		child.queue_free()
	var bonus_sum := 0
	for b in spec.get("bonuses", []):
		var lbl := Label.new()
		lbl.text = "[%s]" % str(b.get("label", ""))
		bonus_box.add_child(lbl)
		bonus_sum += int(b.get("value", 0))
	var die := int(spec.get("die", 10))
	var mode: String = str(spec.get("mode", "normal"))
	var alt_die := int(spec.get("alt_die", 0))
	var kept := die
	if mode == "advantage" and alt_die > 0:
		kept = maxi(die, alt_die)
	elif mode == "disadvantage" and alt_die > 0:
		kept = mini(die, alt_die)
	active_roll.kept_die = kept
	active_roll.total = kept + bonus_sum
	verdict_label.text = ""
	if auto_start:
		start_roll()
	else:
		phase = "ready"
		animating = false
		total_label.text = "Ready to roll"
		skip_btn.text = "Click to Roll (Space)"

func start_roll() -> void:
	phase = "rolling"
	animating = true
	anim_elapsed = 0.0
	total_label.text = "Rolling..."
	verdict_label.text = ""
	skip_btn.text = "Skip (Space)"

func dismiss() -> void:
	phase = "idle"
	animating = false
	visible = false
	dismissed.emit()

func on_primary_action() -> void:
	match phase:
		"ready":
			start_roll()
		"rolling":
			skip_animation()
		"done":
			dismiss()

func _process(delta: float) -> void:
	if not animating:
		return
	anim_elapsed += delta
	var t := minf(1.0,anim_elapsed / anim_duration)
	die_art.angle = TAU * 2 * (1.0 - (1.0 - t) * (1.0 - t))
	die_art.face = str(1 + (int(t * 16) * 7) % 20)
	die_art.queue_redraw()
	if anim_elapsed >= anim_duration:
		skip_animation()

func skip_animation() -> void:
	if not animating:
		return
	animating = false
	phase = "done"
	var kept := int(active_roll.get("kept_die", 10))
	die_art.angle = 0.0
	die_art.face = str(kept)
	die_art.queue_redraw()
	var total := int(active_roll.get("total", kept))
	var mode: String = str(active_roll.get("mode", "normal"))
	var dice_txt := str(kept)
	if mode != "normal" and int(active_roll.get("alt_die", 0)) > 0:
		dice_txt = "%d / %d (%s)" % [int(active_roll.die), int(active_roll.alt_die), mode]
	total_label.text = "Roll: %s → Total %d" % [dice_txt, total]
	var ok := bool(active_roll.get("success", false))
	if kept == 20:
		verdict_label.text = "CRITICAL SUCCESS!"
		verdict_label.add_theme_color_override("font_color", Color("d8a95a"))
	elif kept == 1:
		verdict_label.text = "CRITICAL FAILURE!"
		verdict_label.add_theme_color_override("font_color", Color("ff7a70"))
	else:
		verdict_label.text = "SUCCESS" if ok else "FAILURE"
		verdict_label.add_theme_color_override("font_color", Color("8de8bc") if ok else Color("ff7a70"))
	skip_btn.text = "Continue (Space)"
	roll_finished.emit(active_roll.duplicate(true))
