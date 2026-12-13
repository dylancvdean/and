extends RefCounted

# Modular isometric architectural & prop asset kit driven by Architect blueprints.
# Renders floor materials, procedural perimeter walls & sconces for any interior,
# carved doorway arches, and 8 distinct obstacle furniture kits.

const Grid = preload("res://game/board.gd")
const GOLD = Color("d8a95a")
const WHITE = Color("efe4cb")
const INK = Color("19130f")

static func _diamond(c: CanvasItem, p: Vector2, color: Color, scale_factor := 1.0):
	var pts := PackedVector2Array()
	for offset in [Vector2(0,-25), Vector2(49,0), Vector2(0,25), Vector2(-49,0)]:
		pts.append(p + offset * scale_factor)
	c.draw_colored_polygon(pts, color)

static func _box(c: CanvasItem, p: Vector2, w: float, h: float, color: Color):
	c.draw_rect(Rect2(p, Vector2(w, h)), color)

static func backdrop_color(bp: Dictionary, biome: String) -> Color:
	if bp.get("indoors", false):
		match bp.get("lighting", "torch"):
			"hearth": return Color("1a110c")
			"ember": return Color("24100d")
			"moonlit": return Color("101721")
			_: return Color("14100f")
	return Color({"grove":"18211b", "frost":"142434", "ember":"2e1613"}.get(biome, "162122"))

static func floor_palette(bp: Dictionary) -> Array:
	match bp.get("floor", "moss"):
		"oak":       return ["5c402c", "664731", "523827", "6c4c34"]
		"flagstone": return ["525154", "5a585a", "4a4a4e", "615d5b"]
		"cobble":    return ["635a4f", "6b6155", "5a5248", "706658"]
		"basalt":    return ["543730", "5e3d34", "4c312b", "664338"]
		"snow":      return ["4a6476", "536e80", "5e7989", "435b6d"]
		"timber":    return ["695844", "73624b", "6c5b48", "5e503f"]
		_:           return ["4e5e41", "576545", "475741", "5d6b48"]

static func draw_floor_detail(c: CanvasItem, p: Vector2, color: Color, bp: Dictionary, i: int):
	match bp.get("floor", "moss"):
		"oak", "timber":
			for shift in [-1, 1]:
				var offset := Vector2(12 * shift, 6 * shift)
				c.draw_line(p + offset + Vector2(-22, 11), p + offset + Vector2(22, -11), color.darkened(0.28), 1.5)
				if i % 3 == 0:
					c.draw_circle(p + offset + Vector2(14, -7), 1.4, Color("38291d"))
		"flagstone":
			c.draw_line(p + Vector2(-18, -6), p + Vector2(18, 8), color.darkened(0.22), 1.1)
			c.draw_line(p + Vector2(12, -12), p + Vector2(-12, 12), color.darkened(0.22), 1.1)
		"cobble":
			for k in 4:
				var off := Vector2(((i * 13 + k * 19) % 28) - 14, ((i * 7 + k * 11) % 14) - 7)
				c.draw_circle(p + off, 4.0, color.darkened(0.14))
				c.draw_circle(p + off - Vector2(0, 1), 3.0, color.lightened(0.06))
		"basalt":
			if i % 4 == 0:
				c.draw_polyline(PackedVector2Array([p + Vector2(-18, 3), p + Vector2(-6, -3), p + Vector2(2, 5), p + Vector2(14, 0)]), Color("d96b38"), 1.5)
		"snow":
			if i % 4 == 0:
				c.draw_polyline(PackedVector2Array([p + Vector2(-18, 3), p + Vector2(-6, -3), p + Vector2(2, 5), p + Vector2(14, 0)]), Color("c4e0f2"), 1.4)
		_:
			if i % 5 == 1:
				var root := p + Vector2((i * 7) % 24 - 12, (i * 11) % 14 - 5)
				for blade in range(-2, 3):
					var tip := root + Vector2(blade * 3, -5 - ((i + blade) * 7) % 8)
					c.draw_line(root, tip, Color("36523d") if blade % 2 else Color("7e9455"), 1.8)

static func draw_walls(c: CanvasItem, scene: Dictionary, terrain: Array, centers: Array[Vector2], bp: Dictionary, half_w: float, rad: float, clock: float):
	if not bp.get("indoors", false):
		return
	var arch: String = bp.get("archetype", "castle")
	var wall_dark := Color("2b1e16") if arch in ["tavern", "library"] else (Color("2d1e1c") if arch == "forge" else Color("2c2a2e"))
	var wall_mid := wall_dark.lightened(0.18)
	var wall_cap := Color("4f3827") if arch in ["tavern", "library"] else Color("4d4a4f")
	var geo = Grid.geometry(scene)
	var lookup := {}
	for idx in geo.points.size():
		lookup[geo.points[idx]] = idx
	var wall_h := 38.0
	for i in terrain:
		var pt: Vector2i = geo.points[i]
		var row := pt.y & 1
		var p: Vector2 = centers[i]
		# Check upper-left and upper-right hex neighbors; missing neighbor = back perimeter wall!
		var ul_missing := not lookup.has(pt + Vector2i(row - 1, -1))
		var ur_missing := not lookup.has(pt + Vector2i(row, -1))
		if ul_missing:
			var a := p + Vector2(-half_w, -rad * 0.5)
			var b := p + Vector2(0, -rad)
			c.draw_colored_polygon(PackedVector2Array([a, b, b - Vector2(0, wall_h), a - Vector2(0, wall_h)]), wall_mid)
			c.draw_line(a - Vector2(0, wall_h), b - Vector2(0, wall_h), wall_cap, 2.5)
			c.draw_line(a, b, INK, 1.5)
		if ur_missing:
			var a := p + Vector2(0, -rad)
			var b := p + Vector2(half_w, -rad * 0.5)
			c.draw_colored_polygon(PackedVector2Array([a, b, b - Vector2(0, wall_h), a - Vector2(0, wall_h)]), wall_dark)
			c.draw_line(a - Vector2(0, wall_h), b - Vector2(0, wall_h), wall_cap, 2.5)
			c.draw_line(a, b, INK, 1.5)
		# Wall sconce / torch every few perimeter hexes
		if (ul_missing or ur_missing) and i % 7 == 2:
			var sconce := p + Vector2(0, -rad - wall_h * 0.55)
			var pulse := 0.88 + 0.12 * sin(clock * 6.0 + float(i))
			c.draw_circle(sconce, 24.0 * pulse, Color("ff9e4216"))
			_box(c, sconce - Vector2(2, 0), 4, 8, Color("3c332e"))
			c.draw_circle(sconce - Vector2(0, 3), 3.6, GOLD)

static func draw_doorway(c: CanvasItem, p: Vector2, bp: Dictionary):
	var wood: bool = bp.get("archetype", "") in ["tavern", "library", "market"]
	var frame := Color("4f3422") if wood else Color("4a484c")
	var trim := Color("825a38") if wood else Color("736e73")
	# Warm exterior light spilling inward across the threshold
	_diamond(c, p + Vector2(0, 6), Color("e6b05c32"), 0.78)
	# Recessed arched doorway flush against the room's back perimeter wall
	var base := p - Vector2(0, 14)
	_box(c, base + Vector2(-21, -48), 8, 50, frame)
	_box(c, base + Vector2(13, -48), 8, 50, frame)
	_box(c, base + Vector2(-25, -55), 50, 9, trim)
	_box(c, base + Vector2(-13, -46), 26, 46, Color("110c0a"))
	# Warm lantern glow on the door panels & iron handle
	c.draw_line(base + Vector2(0, -45), base + Vector2(0, 0), Color("291d16"), 1.5)
	c.draw_circle(base + Vector2(6, -20), 2.5, GOLD)
	c.draw_line(base + Vector2(-13, -46), base + Vector2(13, -46), GOLD, 1.5)
	c.draw_circle(base + Vector2(0, -50), 3.5, GOLD)

static func draw_furniture(c: CanvasItem, p: Vector2, bp: Dictionary, seed_val: int):
	match bp.get("furniture", "boulders"):
		"tavern_tables":
			_diamond(c, p, Color("160f0b"), 0.66)
			if seed_val % 3 == 0:
				_box(c, p + Vector2(-13, -26), 26, 26, Color("5e3b24"))
				_box(c, p + Vector2(-10, -26), 8, 26, Color("7a4f31"))
				for y in [-21, -9]:
					_box(c, p + Vector2(-14, y), 28, 3, Color("3c3633"))
				_diamond(c, p - Vector2(0, 26), Color("805536"), 0.32)
			else:
				_box(c, p + Vector2(-17, -14), 6, 16, Color("382316"))
				_box(c, p + Vector2(11, -14), 6, 16, Color("382316"))
				_diamond(c, p - Vector2(0, 16), Color("6b452b"), 0.58)
				_diamond(c, p - Vector2(0, 19), Color("855838"), 0.54)
				_box(c, p + Vector2(-9, -28), 7, 10, Color("7a8084"))
				_box(c, p + Vector2(6, -28), 4, 10, Color("ede0c2"))
				c.draw_circle(p + Vector2(8, -31), 13, Color("ffa84222"))
				c.draw_circle(p + Vector2(8, -31), 3, GOLD)
		"sarcophagi":
			_diamond(c, p, INK, 0.72)
			_box(c, p + Vector2(-22, -24), 44, 24, Color("48464a"))
			_box(c, p + Vector2(-20, -28), 40, 8, Color("6b6768"))
			c.draw_line(p + Vector2(-14, -24), p + Vector2(14, -24), Color("8a7c66"), 2.0)
			if seed_val % 2 == 0:
				c.draw_circle(p + Vector2(0, -32), 9, Color("ff934224"))
				c.draw_circle(p + Vector2(0, -32), 3, GOLD)
		"bookshelves":
			_diamond(c, p, INK, 0.7)
			_box(c, p - Vector2(23, 40), 46, 42, Color("462e27"))
			for y in [18, 36]:
				for n in 6:
					var col = [Color("92603b"), Color("6c7854"), Color("8f3427"), Color("446b68")][(n + y) % 4]
					_box(c, p + Vector2(n * 7 - 20, -y), 6, 16, col)
					_box(c, p + Vector2(n * 7 - 20, -y + 3), 6, 1, GOLD)
				_box(c, p + Vector2(-24, -y - 3), 48, 3, Color("8f6342"))
		"anvils":
			_diamond(c, p, INK, 0.65)
			if seed_val % 2 == 0:
				# Dwarven horned anvil on timber block
				_box(c, p + Vector2(-12, -16), 24, 18, Color("4a3120"))
				c.draw_colored_polygon(PackedVector2Array([p + Vector2(-20, -24), p + Vector2(18, -24), p + Vector2(24, -18), p + Vector2(12, -14), p + Vector2(-14, -14)]), Color("52555c"))
				c.draw_line(p + Vector2(-18, -24), p + Vector2(18, -24), Color("949aa3"), 2.5)
			else:
				# Glowing slag brazier
				_box(c, p + Vector2(-14, -22), 28, 22, Color("383130"))
				c.draw_circle(p - Vector2(0, 22), 18, Color("ff6e2b2c"))
				c.draw_circle(p - Vector2(0, 22), 9, Color("f08232"))
		"columns":
			_diamond(c, p, INK, 0.58)
			_box(c, p + Vector2(-11, -50), 22, 50, Color("56555c"))
			_box(c, p + Vector2(-11, -50), 8, 50, Color("76757d"))
			_box(c, p + Vector2(-15, -54), 30, 7, Color("8c8a91"))
			_box(c, p + Vector2(-15, -5), 30, 6, Color("424147"))
			if seed_val % 2 == 0:
				c.draw_colored_polygon(PackedVector2Array([p + Vector2(-8, -42), p + Vector2(8, -42), p + Vector2(8, -18), p + Vector2(0, -24), p + Vector2(-8, -18)]), Color("7a241d"))
		"stalls":
			_diamond(c, p, INK, 0.72)
			_box(c, p + Vector2(-22, -20), 44, 20, Color("6e4b30"))
			for x in [-20, 17]:
				_box(c, p + Vector2(x, -44), 4, 44, Color("4f3422"))
			c.draw_colored_polygon(PackedVector2Array([p + Vector2(-26, -38), p + Vector2(0, -52), p + Vector2(26, -38), p + Vector2(24, -32), p + Vector2(-24, -32)]), Color("852b23") if seed_val % 2 == 0 else Color("36574c"))
			c.draw_line(p + Vector2(-24, -34), p + Vector2(24, -34), GOLD, 2.0)
		"crates":
			_diamond(c, p, Color("252f32"), 0.68)
			for side in [-1, 1]:
				var offset := Vector2(23 * side, -12)
				var up := Vector2(0, -25)
				var wood := Color("9e683d") if side == -1 else Color("75462e")
				c.draw_colored_polygon(PackedVector2Array([p, p + offset, p + offset + up, p + up]), wood)
				c.draw_line(p + up, p + offset, wood.darkened(0.35), 2.5)
				c.draw_line(p, p + up + offset, wood.darkened(0.35), 2.5)
			_diamond(c, p + Vector2(0, -37), Color("ba8454"), 0.48)
		_:
			# Natural boulders / crags tinted by floor material
			var fl: String = bp.get("floor", "moss")
			if fl == "basalt":
				_diamond(c, p, Color("5c3228"), 0.52)
				_diamond(c, p - Vector2(0, 8), Color("cf6a3a"), 0.40)
			elif fl == "snow":
				_diamond(c, p, Color("466d80"), 0.52)
				_diamond(c, p - Vector2(0, 9), Color("94cad9"), 0.40)
			else:
				_diamond(c, p, INK, 0.65)
				_diamond(c, p - Vector2(0, 13), Color("36473d"), 0.60)
				_diamond(c, p - Vector2(0, 21), Color("677867"), 0.46)
				for x in [-7, 0, 7]:
					c.draw_line(p + Vector2(x, -19), p + Vector2(x * 1.4, -31 + x), Color("889e64"), 2.5)
