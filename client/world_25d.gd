extends Node3D

# Decoupled 2.5D World Renderer (Godot 3D World + Billboarded Sprite Characters).
# Consumes ONLY generic v5 Campaign.snapshot() dictionaries.
# Supports free 360° isometric orbit/zoom/pitch, automatic interior wall cutaway,
# dynamic 3D lighting, elemental surface overlays, and tactical AoE / vision previews.

signal hex_clicked(hex_id: int)
signal actor_clicked(actor_id: String)

const HEX_SIZE = 1.2
const DISPOSITION_COLORS = {
	"allied": Color("5bccbf"),
	"friendly": Color("9ebf72"),
	"neutral": Color("e2c97e"),
	"wary": Color("e28e48"),
	"hostile": Color("d9534f")
}
const SURFACE_COLORS = {
	"fire": Color(1.0, 0.35, 0.08, 0.72),
	"oil": Color(0.12, 0.10, 0.08, 0.78),
	"water": Color(0.18, 0.48, 0.78, 0.65),
	"ice": Color(0.68, 0.90, 1.0, 0.75),
	"acid": Color(0.35, 0.92, 0.22, 0.72),
	"poison_cloud": Color(0.42, 0.72, 0.20, 0.55),
	"web": Color(0.90, 0.90, 0.88, 0.65),
	"darkness": Color(0.04, 0.03, 0.07, 0.85),
	"fog": Color(0.76, 0.80, 0.84, 0.55)
}
const FLOOR_COLORS = {
	"oak": Color("5a3f2b"), "flagstone": Color("555860"), "cobble": Color("656159"),
	"basalt": Color("353238"), "moss": Color("3e5a3b"), "snow": Color("cbd8e2"),
	"timber": Color("6a4c32"), "marble": Color("b8b5ae"), "slate": Color("3f4754"),
	"brick": Color("6d3b32"), "dirt": Color("5b4632"), "sand": Color("bfa87a")
}

var camera_rig := Node3D.new()
var camera := Camera3D.new()
var sun := DirectionalLight3D.new()
var terrain_root := Node3D.new()
var walls_root := Node3D.new()
var props_root := Node3D.new()
var surfaces_root := Node3D.new()
var actors_root := Node3D.new()
var lights_root := Node3D.new()
var overlays_root := Node3D.new()

var orbit_yaw := 0.785398 # 45 deg
var orbit_pitch := -0.785398 # -45 deg isometric tilt
var zoom_dist := 18.0
var pan_target := Vector3.ZERO
var interior_cutaway := true
var grid_width := 12
var grid_height := 10
var actor_nodes := {}
var wall_nodes := {}
var actor_hexes := {}
var hover_ring := MeshInstance3D.new()

func _init():
	add_child(camera_rig)
	camera_rig.add_child(camera)
	add_child(sun)
	sun.rotation_degrees = Vector3(-52, 35, 0)
	sun.shadow_enabled = true
	for group in [terrain_root, walls_root, props_root, surfaces_root, actors_root, lights_root, overlays_root]:
		add_child(group)
	var hm := CylinderMesh.new()
	hm.top_radius = HEX_SIZE * 0.48
	hm.bottom_radius = HEX_SIZE * 0.48
	hm.height = 0.05
	var hmat := StandardMaterial3D.new()
	hmat.albedo_color = Color(0.95, 0.85, 0.45, 0.55)
	hmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hm.material = hmat
	hover_ring.mesh = hm
	hover_ring.visible = false
	add_child(hover_ring)
	_apply_camera()

static func hex_to_world(hex_id: int, width: int, elevation_ft := 0) -> Vector3:
	var col := hex_id % maxi(1, width)
	var row := int(hex_id / maxi(1, width))
	var x := (float(col) + (0.5 if (row & 1) == 1 else 0.0)) * HEX_SIZE
	var z := float(row) * HEX_SIZE * 0.866
	var y := float(elevation_ft) * 0.14
	return Vector3(x, y, z)

func set_orbit(yaw: float, pitch: float, zoom: float) -> void:
	orbit_yaw = fposmod(yaw, TAU)
	orbit_pitch = clampf(pitch, -1.35, -0.35)
	zoom_dist = clampf(zoom, 6.0, 42.0)
	_apply_camera()
	_update_wall_cutaway()

func orbit_delta(dyaw: float, dpitch := 0.0, dzoom := 0.0) -> void:
	set_orbit(orbit_yaw + dyaw, orbit_pitch + dpitch, zoom_dist + dzoom)

func frame_actor(actor_id: String) -> bool:
	if actor_id not in actor_nodes:
		return false
	pan_target = actor_nodes[actor_id].position
	_apply_camera()
	_update_wall_cutaway()
	return true

func pan_camera(screen_delta: Vector2) -> void:
	var right := Vector3(cos(orbit_yaw), 0.0, -sin(orbit_yaw))
	var forward := Vector3(-sin(orbit_yaw), 0.0, -cos(orbit_yaw))
	pan_target += (right * screen_delta.x + forward * screen_delta.y)
	_apply_camera()
	_update_wall_cutaway()

func screen_to_hex(screen_pos: Vector2) -> int:
	if not camera:
		return -1
	var origin := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)
	if absf(dir.y) < 0.0001:
		return -1
	var t := -origin.y / dir.y
	if t <= 0.0:
		return -1
	var hit := origin + dir * t
	var row := roundi(hit.z / (HEX_SIZE * 0.866))
	if row < 0 or row >= grid_height:
		return -1
	var x_off := 0.5 if (row & 1) == 1 else 0.0
	var col := roundi((hit.x / HEX_SIZE) - x_off)
	if col < 0 or col >= grid_width:
		return -1
	return row * grid_width + col

func update_hover(screen_pos: Vector2) -> int:
	var hx := screen_to_hex(screen_pos)
	if hx < 0:
		hover_ring.visible = false
		return -1
	hover_ring.position = hex_to_world(hx, grid_width) + Vector3(0, 0.05, 0)
	hover_ring.visible = true
	return hx

func handle_click(screen_pos: Vector2) -> int:
	var hx := screen_to_hex(screen_pos)
	if hx < 0:
		return -1
	if hx in actor_hexes:
		actor_clicked.emit(str(actor_hexes[hx]))
		return hx
	hex_clicked.emit(hx)
	return hx

func _apply_camera() -> void:
	var offset := Vector3(
		cos(orbit_pitch) * sin(orbit_yaw),
		-sin(orbit_pitch),
		cos(orbit_pitch) * cos(orbit_yaw)
	) * zoom_dist
	camera.look_at_from_position(pan_target + offset, pan_target, Vector3.UP)

func _update_wall_cutaway() -> void:
	if not interior_cutaway:
		for side in wall_nodes:
			wall_nodes[side].visible = true
		return
	var cam_dir := (camera.position - pan_target).normalized()
	for side in wall_nodes:
		var normal: Vector3 = wall_nodes[side].get_meta("normal", Vector3.ZERO)
		# Hide front-facing interior walls between camera and scene center
		wall_nodes[side].visible = normal.dot(cam_dir) < 0.25

func _clear_group(node: Node3D) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()

func _make_sprite_texture(tint: Color) -> ImageTexture:
	var img := Image.create(16, 24, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in range(4, 22):
		for x in range(4, 12):
			img.set_pixel(x, y, tint)
	for y in range(1, 5):
		for x in range(6, 10):
			img.set_pixel(x, y, tint.lightened(0.25))
	return ImageTexture.create_from_image(img)

func render_snapshot(snap: Dictionary) -> void:
	for group in [terrain_root, walls_root, props_root, surfaces_root, actors_root, lights_root, overlays_root]:
		_clear_group(group)
	actor_nodes.clear()
	wall_nodes.clear()
	actor_hexes.clear()

	var site: Dictionary = snap.get("site", {})
	var layout: Dictionary = site.get("layout", {})
	grid_width = int(layout.get("width", 12))
	grid_height = int(layout.get("height", 10))
	var floor_color: Color = FLOOR_COLORS.get(str(layout.get("floor", "flagstone")), FLOOR_COLORS.flagstone)

	# 1. 3D Floor slab + hex markers
	var floor_mesh := BoxMesh.new()
	floor_mesh.size = Vector3(float(grid_width) * HEX_SIZE + 1.0, 0.25, float(grid_height) * HEX_SIZE * 0.866 + 1.0)
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = floor_color
	floor_mesh.material = floor_mat
	var floor_inst := MeshInstance3D.new()
	floor_inst.mesh = floor_mesh
	var center := Vector3(float(grid_width) * HEX_SIZE * 0.5, -0.125, float(grid_height) * HEX_SIZE * 0.433)
	floor_inst.position = center
	terrain_root.add_child(floor_inst)
	pan_target = Vector3(center.x, 0.0, center.z)

	# 2. Interior perimeter walls with automatic cutaway metadata
	if bool(site.get("indoors", false)):
		var wall_h := 2.6
		var span_x := float(grid_width) * HEX_SIZE + 1.0
		var span_z := float(grid_height) * HEX_SIZE * 0.866 + 1.0
		var defs := {
			"north": {"pos": Vector3(center.x, wall_h * 0.5, -0.5), "size": Vector3(span_x, wall_h, 0.35), "normal": Vector3(0, 0, -1)},
			"south": {"pos": Vector3(center.x, wall_h * 0.5, span_z - 0.5), "size": Vector3(span_x, wall_h, 0.35), "normal": Vector3(0, 0, 1)},
			"west":  {"pos": Vector3(-0.5, wall_h * 0.5, center.z), "size": Vector3(0.35, wall_h, span_z), "normal": Vector3(-1, 0, 0)},
			"east":  {"pos": Vector3(span_x - 0.5, wall_h * 0.5, center.z), "size": Vector3(0.35, wall_h, span_z), "normal": Vector3(1, 0, 0)}
		}
		for side in defs:
			var d: Dictionary = defs[side]
			var wm := BoxMesh.new()
			wm.size = d.size
			var wmat := StandardMaterial3D.new()
			wmat.albedo_color = floor_color.darkened(0.25)
			wm.material = wmat
			var wi := MeshInstance3D.new()
			wi.mesh = wm
			wi.position = d.pos
			wi.set_meta("normal", d.normal)
			walls_root.add_child(wi)
			wall_nodes[side] = wi

	# 3. Lighting mood
	var light_mode: String = str(site.get("lighting", "daylight"))
	sun.light_energy = 1.1 if light_mode == "daylight" else (0.45 if light_mode in ["hearth", "torch", "moonlit"] else 0.25)

	# 4. Props + dynamic OmniLight3D for lit props
	for pid in site.get("props", {}):
		var prop: Dictionary = site.props[pid]
		var ppos := hex_to_world(int(prop.get("at", 0)), grid_width)
		var pm := BoxMesh.new()
		pm.size = Vector3(0.75, 0.75, 0.75)
		var pmat := StandardMaterial3D.new()
		pmat.albedo_color = Color("d8a95a") if prop.get("lit", false) else Color("7c6a58")
		pm.material = pmat
		var pi := MeshInstance3D.new()
		pi.mesh = pm
		pi.position = ppos + Vector3(0, 0.375, 0)
		props_root.add_child(pi)
		if bool(prop.get("lit", false)):
			var omni := OmniLight3D.new()
			omni.position = ppos + Vector3(0, 1.4, 0)
			omni.light_color = Color("ffbe78")
			omni.omni_range = 7.0
			omni.light_energy = 2.0
			lights_root.add_child(omni)

	# 5. Elemental surfaces
	for shex in site.get("surfaces", {}):
		var surf: Dictionary = site.surfaces[shex]
		var spos := hex_to_world(int(shex), grid_width)
		var sm := CylinderMesh.new()
		sm.top_radius = HEX_SIZE * 0.48
		sm.bottom_radius = HEX_SIZE * 0.48
		sm.height = 0.06
		var smat := StandardMaterial3D.new()
		smat.albedo_color = SURFACE_COLORS.get(str(surf.get("kind", "water")), Color(0.5, 0.5, 0.5, 0.6))
		smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.material = smat
		var si := MeshInstance3D.new()
		si.mesh = sm
		si.position = spos + Vector3(0, 0.04, 0)
		surfaces_root.add_child(si)

	# 6. Billboarded 2.5D Sprite3D character tokens with disposition rings
	for aid in snap.get("actors", {}):
		var a: Dictionary = snap.actors[aid]
		var apos := hex_to_world(int(a.get("at", 0)), grid_width)
		var holder := Node3D.new()
		holder.position = apos
		var ring_color: Color = DISPOSITION_COLORS.get(str(a.get("disposition", "neutral")), Color.WHITE)
		var sprite := Sprite3D.new()
		sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sprite.pixel_size = 0.075
		sprite.position = Vector3(0, 0.9, 0)
		sprite.texture = _make_sprite_texture(ring_color if a.get("alive", true) else Color("4a4542"))
		holder.add_child(sprite)
		var ring := CylinderMesh.new()
		ring.top_radius = 0.48
		ring.bottom_radius = 0.48
		ring.height = 0.04
		var rmat := StandardMaterial3D.new()
		rmat.albedo_color = ring_color
		ring.material = rmat
		var ri := MeshInstance3D.new()
		ri.mesh = ring
		ri.position = Vector3(0, 0.03, 0)
		holder.add_child(ri)
		actors_root.add_child(holder)
		actor_nodes[aid] = holder
		if a.get("alive", true) and a.get("control") == "npc":
			actor_hexes[int(a.get("at", -1))] = aid

	_apply_camera()
	_update_wall_cutaway()

# Tactical AoE Hex Preview (sphere / cone / line)
func show_aoe_preview(center_hex: int, radius: int, kind := "sphere") -> int:
	_clear_group(overlays_root)
	var cx := center_hex % maxi(1, grid_width)
	var cy := int(center_hex / maxi(1, grid_width))
	var count := 0
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var nx := cx + dx
			var ny := cy + dy
			if nx < 0 or nx >= grid_width or ny < 0 or ny >= grid_height:
				continue
			if kind == "line" and dy != 0:
				continue
			var pos := hex_to_world(ny * grid_width + nx, grid_width)
			var m := CylinderMesh.new()
			m.top_radius = HEX_SIZE * 0.45
			m.bottom_radius = HEX_SIZE * 0.45
			m.height = 0.05
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color(0.95, 0.35, 0.20, 0.45)
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.material = mat
			var inst := MeshInstance3D.new()
			inst.mesh = m
			inst.position = pos + Vector3(0, 0.06, 0)
			overlays_root.add_child(inst)
			count += 1
	return count

func clear_overlays() -> void:
	_clear_group(overlays_root)
