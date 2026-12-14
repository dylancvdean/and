extends PanelContainer

# Tactile 3D Dice Tray Overlay (Spotlight M6 Feature).
# Renders an animated 3D d20 inside a SubViewport, stacks ability/proficiency/
# Guidance/Bless/Rule-of-Cool bonuses onto the roll, supports Advantage/Disadvantage
# dual-die presentation, and snaps immediately on Click or Space (`skip_animation`).

signal roll_finished(result: Dictionary)
signal dismissed()

var title_label := Label.new()
var dc_label := Label.new()
var bonus_box := HBoxContainer.new()
var total_label := Label.new()
var verdict_label := Label.new()
var skip_btn := Button.new()
var viewport := SubViewport.new()
var die_mesh := MeshInstance3D.new()
var die_cam := Camera3D.new()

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

	var vp_container := SubViewportContainer.new()
	vp_container.custom_minimum_size = Vector2(220, 140)
	viewport.size = Vector2i(220, 140)
	viewport.transparent_bg = true
	var die_world := Node3D.new()
	var sphere := SphereMesh.new()
	sphere.radial_segments = 5
	sphere.rings = 3
	sphere.radius = 0.75
	sphere.height = 1.5
	die_mesh.mesh = sphere
	die_world.add_child(die_mesh)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-40, 30, 0)
	die_world.add_child(light)
	die_cam.position = Vector3(0, 0, 2.8)
	die_world.add_child(die_cam)
	viewport.add_child(die_world)
	vp_container.add_child(viewport)
	root.add_child(vp_container)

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
	die_mesh.rotate_y(delta * 9.0)
	die_mesh.rotate_x(delta * 6.5)
	if anim_elapsed >= anim_duration:
		skip_animation()

func skip_animation() -> void:
	if not animating:
		return
	animating = false
	phase = "done"
	var kept := int(active_roll.get("kept_die", 10))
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
