extends Node2D

# High-Fidelity 2D Isometric v5 World Renderer (Default View).
# Reuses the modular floor materials (`client/assets.gd`) and 55 dark-fantasy
# prop sprites (`client/props.gd`), driven purely by generic v5 snapshots.

signal hex_clicked(hex_id: int)
signal actor_clicked(actor_id: String)

const Assets = preload("res://client/assets.gd")
const Props = preload("res://client/props.gd")

const TILE_W = 49.0
const TILE_H = 25.0
const DISPOSITION_COLORS = {
	"allied": Color("5bccbf"),
	"friendly": Color("9ebf72"),
	"neutral": Color("e2c97e"),
	"wary": Color("e28e48"),
	"hostile": Color("d9534f")
}
const SURFACE_COLORS = {
	"fire": Color(1.0, 0.40, 0.12, 0.58),
	"oil": Color(0.10, 0.08, 0.06, 0.72),
	"water": Color(0.20, 0.52, 0.80, 0.55),
	"ice": Color(0.68, 0.90, 1.0, 0.65),
	"acid": Color(0.35, 0.92, 0.22, 0.58),
	"poison_cloud": Color(0.42, 0.72, 0.20, 0.45),
	"web": Color(0.92, 0.92, 0.88, 0.52),
	"darkness": Color(0.03, 0.02, 0.06, 0.78),
	"fog": Color(0.76, 0.80, 0.84, 0.45)
}
const PROP_MAP = {
	"hearth": "hearth",
	"chest": "cache",
	"brazier": "fire",
	"corpse": "fallen",
	"dropped_item": "cache",
	"light_orb": "shrine",
	"orrery": "orrery"
}

var snap := {}
var bp := {"indoors": true, "floor": "oak", "lighting": "hearth"}
var grid_width := 12
var grid_height := 10
var pan := Vector2.ZERO
var zoom := 0.92
var hover_hex := -1
var aoe_hexes := []
var actor_hexes := {}
var clock := 0.0

func _process(delta: float) -> void:
	if not visible:
		return
	clock += delta
	queue_redraw()

func _viewport_center() -> Vector2:
	var vp := get_viewport()
	var sz := vp.get_visible_rect().size if vp else Vector2(1280, 800)
	if sz.x < 320.0:
		sz = Vector2(1280, 800)
	# Bias map center slightly left to account for the right chat sidebar
	return Vector2((sz.x - 390.0) * 0.5, sz.y * 0.5 + 16.0)

func hex_to_local(hex_id: int) -> Vector2:
	var col := hex_id % maxi(1, grid_width)
	var row := int(hex_id / maxi(1, grid_width))
	var cx := float(col) - float(grid_width - 1) * 0.5
	var cy := float(row) - float(grid_height - 1) * 0.5
	return Vector2((cx - cy) * TILE_W, (cx + cy) * TILE_H)

func hex_to_screen(hex_id: int) -> Vector2:
	return _viewport_center() + (hex_to_local(hex_id) - pan) * zoom

func screen_to_hex(screen_pos: Vector2) -> int:
	var best := -1
	var best_d := 48.0 * zoom
	for hx in grid_width * grid_height:
		var p := hex_to_screen(hx)
		var d := p.distance_to(screen_pos)
		if d < best_d:
			best_d = d
			best = hx
	return best

func update_hover(screen_pos: Vector2) -> int:
	hover_hex = screen_to_hex(screen_pos)
	queue_redraw()
	return hover_hex

func handle_click(screen_pos: Vector2) -> int:
	var hx := screen_to_hex(screen_pos)
	if hx < 0:
		return -1
	if hx in actor_hexes:
		actor_clicked.emit(str(actor_hexes[hx]))
		return hx
	hex_clicked.emit(hx)
	return hx

func frame_actor(actor_id: String) -> bool:
	var a: Dictionary = snap.get("actors", {}).get(actor_id, {})
	if a.is_empty():
		return false
	pan = hex_to_local(int(a.get("at", 0)))
	queue_redraw()
	return true

func pan_camera(delta_vec: Vector2) -> void:
	pan += Vector2(delta_vec.x * 28.0, -delta_vec.y * 28.0) / maxf(0.35, zoom)
	queue_redraw()

func orbit_delta(_dyaw: float, _dpitch := 0.0, dzoom := 0.0) -> void:
	if not is_zero_approx(dzoom):
		zoom = clampf(zoom - dzoom * 0.06, 0.45, 2.2)
		queue_redraw()

func show_aoe_preview(center_hex: int, radius: int, kind := "sphere") -> int:
	aoe_hexes.clear()
	var cx := center_hex % maxi(1, grid_width)
	var cy := int(center_hex / maxi(1, grid_width))
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var nx := cx + dx
			var ny := cy + dy
			if nx < 0 or nx >= grid_width or ny < 0 or ny >= grid_height:
				continue
			if kind == "line" and dy != 0:
				continue
			aoe_hexes.append(ny * grid_width + nx)
	queue_redraw()
	return aoe_hexes.size()

func clear_overlays() -> void:
	aoe_hexes.clear()
	queue_redraw()

func render_snapshot(new_snap: Dictionary) -> void:
	snap = new_snap.duplicate(true)
	var site: Dictionary = snap.get("site", {})
	var layout: Dictionary = site.get("layout", {})
	grid_width = int(layout.get("width", 12))
	grid_height = int(layout.get("height", 10))
	bp = {
		"indoors": bool(site.get("indoors", false)),
		"floor": str(layout.get("floor", "oak" if site.get("indoors", false) else "moss")),
		"lighting": str(site.get("lighting", "hearth" if site.get("indoors", false) else "daylight"))
	}
	actor_hexes.clear()
	for aid in snap.get("actors", {}):
		var a: Dictionary = snap.actors[aid]
		if a.get("alive", true) and a.get("control") == "npc":
			actor_hexes[int(a.get("at", -1))] = aid
	queue_redraw()

func _draw() -> void:
	var vp := get_viewport()
	var sz := vp.get_visible_rect().size if vp else Vector2(1280, 800)
	if sz.x < 320.0:
		sz = Vector2(1280, 800)
	var site: Dictionary = snap.get("site", {})
	var biome: String = str(site.get("biome", "grove"))
	draw_rect(Rect2(Vector2.ZERO, sz), Assets.backdrop_color(bp, biome))

	var palette := Assets.floor_palette(bp)
	var center := _viewport_center()
	draw_set_transform(center - pan * zoom, 0.0, Vector2(zoom, zoom))

	# 1. Isometric floor tiles with depth bevel & material detail
	for row in grid_height:
		for col in grid_width:
			var hx := row * grid_width + col
			var p := hex_to_local(hx)
			var base_col := Color(palette[(col * 3 + row * 5) % palette.size()])
			# Subtle 3D thickness slab along south edges
			if row == grid_height - 1 or col == grid_width - 1:
				Assets._diamond(self, p + Vector2(0, 7), base_col.darkened(0.45), 1.0)
			Assets._diamond(self, p, base_col, 1.0)
			Assets.draw_floor_detail(self, p, base_col, bp, hx)
			var outline := PackedVector2Array([
				p + Vector2(0, -TILE_H), p + Vector2(TILE_W, 0),
				p + Vector2(0, TILE_H), p + Vector2(-TILE_W, 0), p + Vector2(0, -TILE_H)
			])
			draw_polyline(outline, base_col.darkened(0.32), 1.0)

	# 2. Elemental surfaces
	for shex in site.get("surfaces", {}):
		var surf: Dictionary = site.surfaces[shex]
		var col: Color = SURFACE_COLORS.get(str(surf.get("kind", "water")), Color(0.5, 0.5, 0.5, 0.5))
		Assets._diamond(self, hex_to_local(int(shex)), col, 0.92)

	# 3. Hover & AoE highlights
	for hx in aoe_hexes:
		Assets._diamond(self, hex_to_local(hx), Color(0.95, 0.35, 0.20, 0.38), 0.92)
	if hover_hex >= 0:
		var hp := hex_to_local(hover_hex)
		var ring := PackedVector2Array([
			hp + Vector2(0, -TILE_H * 0.92), hp + Vector2(TILE_W * 0.92, 0),
			hp + Vector2(0, TILE_H * 0.92), hp + Vector2(-TILE_W * 0.92, 0), hp + Vector2(0, -TILE_H * 0.92)
		])
		draw_polyline(ring, Assets.GOLD, 2.4)

	# 4. Depth-sorted Props & Actors (painter's order by isometric Y)
	var drawables := []
	for pid in site.get("props", {}):
		var pr: Dictionary = site.props[pid]
		var pp := hex_to_local(int(pr.get("at", 0)))
		drawables.append({"y": pp.y, "kind": "prop", "pos": pp, "data": pr})
	for aid in snap.get("actors", {}):
		var a: Dictionary = snap.actors[aid]
		var ap := hex_to_local(int(a.get("at", 0)))
		drawables.append({"y": ap.y + 4.0, "kind": "actor", "pos": ap, "data": a})
	drawables.sort_custom(func(a, b): return a.y < b.y)

	var font := ThemeDB.fallback_font
	for item in drawables:
		var pos: Vector2 = item.pos
		if item.kind == "prop":
			var pr: Dictionary = item.data
			var pkind: String = str(PROP_MAP.get(str(pr.get("kind", "cache")), str(pr.get("kind", "cache"))))
			var lit_or_used: bool = bool(pr.get("lit", false)) or (bool(pr.get("open", false)) and pkind == "cache")
			if not Props.draw_prop(self, pkind, pos, lit_or_used, Assets.GOLD, biome, clock):
				Props.draw_prop(self, "cache", pos, lit_or_used, Assets.GOLD, biome, clock)
			if bool(pr.get("lit", false)):
				var pulse := 0.90 + 0.10 * sin(clock * 4.5 + pos.x * 0.03)
				draw_circle(pos - Vector2(0, 14), 72.0 * pulse, Color(1.0, 0.65, 0.25, 0.14))
		else:
			var a: Dictionary = item.data
			var col: Color = DISPOSITION_COLORS.get(str(a.get("disposition", "neutral")), Assets.WHITE)
			if not a.get("alive", true):
				col = Color("5a534f")
			# Ground shadow + disposition ring + cloak silhouette + head + nameplate
			draw_circle(pos + Vector2(0, 3), 18.0, Color(0, 0, 0, 0.35))
			draw_arc(pos + Vector2(0, 2), 19.0, 0.0, TAU, 24, col, 2.2)
			var cloak := PackedVector2Array([
				pos + Vector2(-12, 0), pos + Vector2(-8, -28),
				pos + Vector2(8, -28), pos + Vector2(12, 0)
			])
			draw_colored_polygon(cloak, col.darkened(0.22))
			draw_polyline(cloak, Assets.INK, 1.5)
			draw_circle(pos + Vector2(0, -35), 9.0, Assets.WHITE)
			draw_arc(pos + Vector2(0, -35), 9.0, 0.0, TAU, 16, Assets.INK, 1.5)
			var label := str(a.get("name", ""))
			if font and not label.is_empty():
				draw_string(font, pos + Vector2(-label.length() * 3.5, -50), label, HORIZONTAL_ALIGNMENT_CENTER, -1, 13, Assets.WHITE)
