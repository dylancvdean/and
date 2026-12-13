extends RefCounted

# Modular isometric architectural & furniture asset kit driven by Architect blueprints.
# Renders 12 floor materials, procedural perimeter walls & sconces for any interior,
# carved doorway arches, and 14 multi-variant obstacle furniture kits (45+ sprites).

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
			"arcane": return Color("141122")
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
		"marble":    return ["7a756c", "878177", "6e6961", "918b80"]
		"slate":     return ["3d444d", "464e59", "353b44", "4e5663"]
		"brick":     return ["54433c", "5e4a41", "4a3b36", "665147"]
		"dirt":      return ["524436", "5c4c3c", "483c30", "635241"]
		"sand":      return ["8c7856", "96815d", "806d4e", "9e8965"]
		_:           return ["4e5e41", "576545", "475741", "5d6b48"]

static func draw_floor_detail(c: CanvasItem, p: Vector2, color: Color, bp: Dictionary, i: int):
	match bp.get("floor", "moss"):
		"oak", "timber":
			for shift in [-1, 1]:
				var offset := Vector2(12 * shift, 6 * shift)
				c.draw_line(p + offset + Vector2(-22, 11), p + offset + Vector2(22, -11), color.darkened(0.28), 1.5)
				if i % 3 == 0:
					c.draw_circle(p + offset + Vector2(14, -7), 1.4, Color("38291d"))
		"flagstone", "slate":
			c.draw_line(p + Vector2(-18, -6), p + Vector2(18, 8), color.darkened(0.24), 1.2)
			c.draw_line(p + Vector2(12, -12), p + Vector2(-12, 12), color.darkened(0.24), 1.2)
		"marble":
			c.draw_line(p + Vector2(-20, 0), p + Vector2(20, 0), color.darkened(0.18), 1.0)
			if i % 2 == 0:
				c.draw_polyline(PackedVector2Array([p + Vector2(-14, -5), p + Vector2(-3, 2), p + Vector2(12, -3)]), color.lightened(0.14), 1.1)
		"brick":
			for row in [-6, 4]:
				c.draw_line(p + Vector2(-20, row), p + Vector2(20, row), color.darkened(0.3), 1.2)
			c.draw_line(p + Vector2(-6, -6), p + Vector2(-6, 4), color.darkened(0.3), 1.2)
			c.draw_line(p + Vector2(10, -6), p + Vector2(10, 4), color.darkened(0.3), 1.2)
			if i % 4 == 1:
				c.draw_circle(p + Vector2(4, 2), 6.0, Color("244a4d44"))
		"cobble":
			for k in 4:
				var off := Vector2(((i * 13 + k * 19) % 28) - 14, ((i * 7 + k * 11) % 14) - 7)
				c.draw_circle(p + off, 4.0, color.darkened(0.14))
				c.draw_circle(p + off - Vector2(0, 1), 3.0, color.lightened(0.06))
		"dirt", "sand":
			for k in 3:
				var off := Vector2(((i * 17 + k * 13) % 28) - 14, ((i * 9 + k * 7) % 12) - 6)
				c.draw_circle(p + off, 2.2, color.darkened(0.22))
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
	var wall_dark := Color("2b1e16") if arch in ["tavern", "library"] else (Color("2d1e1c") if arch == "forge" else (Color("3d3a36") if arch == "temple" else (Color("212530") if arch == "alchemist" else Color("2c2a2e"))))
	var wall_mid := wall_dark.lightened(0.18)
	var wall_cap := Color("4f3827") if arch in ["tavern", "library"] else (Color("6e6a63") if arch == "temple" else Color("4d4a4f"))
	var geo = Grid.geometry(scene)
	var lookup := {}
	for idx in geo.points.size():
		lookup[geo.points[idx]] = idx
	var wall_h := 38.0
	for i in terrain:
		var pt: Vector2i = geo.points[i]
		var row := pt.y & 1
		var p: Vector2 = centers[i]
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
		if (ul_missing or ur_missing) and i % 7 == 2:
			var sconce := p + Vector2(0, -rad - wall_h * 0.55)
			var pulse := 0.88 + 0.12 * sin(clock * 6.0 + float(i))
			var flame_glow := Color("88c9ff1e") if bp.get("lighting", "") == "arcane" else Color("ff9e4216")
			var flame_core := Color("8fd6ff") if bp.get("lighting", "") == "arcane" else GOLD
			c.draw_circle(sconce, 24.0 * pulse, flame_glow)
			_box(c, sconce - Vector2(2, 0), 4, 8, Color("3c332e"))
			c.draw_circle(sconce - Vector2(0, 3), 3.6, flame_core)

static func draw_doorway(c: CanvasItem, p: Vector2, bp: Dictionary):
	var wood: bool = bp.get("archetype", "") in ["tavern", "library", "market", "camp"]
	var frame := Color("4f3422") if wood else Color("4a484c")
	var trim := Color("825a38") if wood else Color("736e73")
	_diamond(c, p + Vector2(0, 6), Color("e6b05c32"), 0.78)
	var base := p - Vector2(0, 14)
	_box(c, base + Vector2(-21, -48), 8, 50, frame)
	_box(c, base + Vector2(13, -48), 8, 50, frame)
	_box(c, base + Vector2(-25, -55), 50, 9, trim)
	_box(c, base + Vector2(-13, -46), 26, 46, Color("110c0a"))
	c.draw_line(base + Vector2(0, -45), base + Vector2(0, 0), Color("291d16"), 1.5)
	c.draw_circle(base + Vector2(6, -20), 2.5, GOLD)
	c.draw_line(base + Vector2(-13, -46), base + Vector2(13, -46), GOLD, 1.5)
	c.draw_circle(base + Vector2(0, -50), 3.5, GOLD)

static func draw_furniture(c: CanvasItem, p: Vector2, bp: Dictionary, seed_val: int):
	var v := absi(seed_val) % 4
	match bp.get("furniture", "boulders"):
		"tavern_tables":
			_diamond(c, p, Color("160f0b"), 0.66)
			if v == 0:
				# Stacked ale barrels with iron hoops
				_box(c, p + Vector2(-13, -26), 26, 26, Color("5e3b24"))
				_box(c, p + Vector2(-10, -26), 8, 26, Color("7a4f31"))
				for y in [-21, -9]:
					_box(c, p + Vector2(-14, y), 28, 3, Color("3c3633"))
				_diamond(c, p - Vector2(0, 26), Color("805536"), 0.32)
			elif v == 1:
				# Long bench & stool cluster
				_box(c, p + Vector2(-22, -12), 44, 7, Color("6b452b"))
				_box(c, p + Vector2(-18, -5), 5, 10, Color("3d2618"))
				_box(c, p + Vector2(13, -5), 5, 10, Color("3d2618"))
				_box(c, p + Vector2(-6, -22), 12, 10, Color("7d5336"))
			elif v == 2:
				# High-backed wooden settle & warm lantern
				_box(c, p + Vector2(-18, -32), 36, 20, Color("4a2d1b"))
				_box(c, p + Vector2(-18, -12), 36, 10, Color("6e4529"))
				_box(c, p + Vector2(12, -26), 6, 12, Color("3a3532"))
				c.draw_circle(p + Vector2(15, -20), 4, GOLD)
			else:
				# Candlelit oak table with pewter tankard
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
			if v == 0:
				# Carved stone sarcophagus
				_box(c, p + Vector2(-22, -24), 44, 24, Color("48464a"))
				_box(c, p + Vector2(-20, -28), 40, 8, Color("6b6768"))
				c.draw_line(p + Vector2(-14, -24), p + Vector2(14, -24), Color("8a7c66"), 2.0)
			elif v == 1:
				# Ossuary bone-alcove
				_box(c, p + Vector2(-18, -34), 36, 34, Color("3d3a3e"))
				for bx in [-10, 0, 10]:
					for by in [-24, -12]:
						c.draw_circle(p + Vector2(bx, by), 4.2, Color("d4cbb8"))
						c.draw_circle(p + Vector2(bx - 1.5, by), 1.1, INK)
						c.draw_circle(p + Vector2(bx + 1.5, by), 1.1, INK)
			elif v == 2:
				# Broken crypt obelisk
				c.draw_colored_polygon(PackedVector2Array([p + Vector2(-10, 0), p + Vector2(-7, -44), p + Vector2(6, -38), p + Vector2(10, 0)]), Color("59565c"))
				c.draw_line(p + Vector2(-3, -32), p + Vector2(2, -16), Color("8c7a5b"), 1.6)
			else:
				# Iron tripod crypt brazier
				c.draw_line(p + Vector2(-12, 2), p + Vector2(0, -24), Color("383433"), 3.0)
				c.draw_line(p + Vector2(12, 2), p + Vector2(0, -24), Color("383433"), 3.0)
				c.draw_circle(p + Vector2(0, -26), 11, Color("4a4542"))
				c.draw_circle(p + Vector2(0, -30), 14, Color("ff934224"))
				c.draw_circle(p + Vector2(0, -28), 5, GOLD)
		"bookshelves":
			_diamond(c, p, INK, 0.7)
			if v == 0 or v == 1:
				_box(c, p - Vector2(23, 40), 46, 42, Color("462e27"))
				for y in [18, 36]:
					for n in 6:
						var col = [Color("92603b"), Color("6c7854"), Color("8f3427"), Color("446b68")][(n + y + v) % 4]
						_box(c, p + Vector2(n * 7 - 20, -y), 6, 16, col)
						_box(c, p + Vector2(n * 7 - 20, -y + 3), 6, 1, GOLD)
					_box(c, p + Vector2(-24, -y - 3), 48, 3, Color("8f6342"))
			elif v == 2:
				# Scholar's reading desk with open folio & candle
				_box(c, p + Vector2(-18, -18), 36, 18, Color("5c3b24"))
				_diamond(c, p - Vector2(0, 18), Color("7a5033"), 0.56)
				_box(c, p + Vector2(-10, -26), 20, 10, WHITE)
				c.draw_line(p + Vector2(0, -26), p + Vector2(0, -16), Color("5c4a38"), 1.2)
				c.draw_circle(p + Vector2(12, -28), 3, GOLD)
			else:
				# Tall scroll-bin & brass globe
				_box(c, p + Vector2(-14, -22), 28, 22, Color("543622"))
				for sx in [-8, -2, 4, 9]:
					_box(c, p + Vector2(sx, -34), 4, 14, Color("e3d4b4"))
				c.draw_circle(p + Vector2(0, -40), 8, Color("4a6e70"))
				c.draw_arc(p + Vector2(0, -40), 9.5, 0, TAU, 16, GOLD, 1.8)
		"anvils":
			_diamond(c, p, INK, 0.65)
			if v == 0:
				_box(c, p + Vector2(-12, -16), 24, 18, Color("4a3120"))
				c.draw_colored_polygon(PackedVector2Array([p + Vector2(-20, -24), p + Vector2(18, -24), p + Vector2(24, -18), p + Vector2(12, -14), p + Vector2(-14, -14)]), Color("52555c"))
				c.draw_line(p + Vector2(-18, -24), p + Vector2(18, -24), Color("949aa3"), 2.5)
			elif v == 1:
				# Glowing slag brazier
				_box(c, p + Vector2(-14, -22), 28, 22, Color("383130"))
				c.draw_circle(p - Vector2(0, 22), 18, Color("ff6e2b2c"))
				c.draw_circle(p - Vector2(0, 22), 9, Color("f08232"))
			elif v == 2:
				# Leather bellows & coal heap
				c.draw_colored_polygon(PackedVector2Array([p + Vector2(-20, 0), p + Vector2(-8, -16), p + Vector2(14, -14), p + Vector2(20, 0)]), Color("292424"))
				c.draw_colored_polygon(PackedVector2Array([p + Vector2(-14, -18), p + Vector2(10, -34), p + Vector2(18, -22), p + Vector2(-8, -12)]), Color("6e452a"))
			else:
				# Stacked iron ingots & grindstone
				_box(c, p + Vector2(-18, -10), 16, 8, Color("70757d"))
				_box(c, p + Vector2(-14, -18), 16, 8, Color("8a9099"))
				c.draw_circle(p + Vector2(12, -16), 12, Color("69655e"))
				c.draw_circle(p + Vector2(12, -16), 3, Color("382a1e"))
		"columns":
			_diamond(c, p, INK, 0.58)
			if v == 0 or v == 1:
				_box(c, p + Vector2(-11, -50), 22, 50, Color("56555c"))
				_box(c, p + Vector2(-11, -50), 8, 50, Color("76757d"))
				_box(c, p + Vector2(-15, -54), 30, 7, Color("8c8a91"))
				_box(c, p + Vector2(-15, -5), 30, 6, Color("424147"))
				if v == 0:
					c.draw_colored_polygon(PackedVector2Array([p + Vector2(-8, -42), p + Vector2(8, -42), p + Vector2(8, -18), p + Vector2(0, -24), p + Vector2(-8, -18)]), Color("7a241d"))
			elif v == 2:
				# Stone plinth with knightly helm
				_box(c, p + Vector2(-14, -28), 28, 28, Color("5a585e"))
				c.draw_circle(p + Vector2(0, -36), 9, Color("8d949e"))
				_box(c, p + Vector2(-6, -37), 12, 3, INK)
			else:
				# Iron candelabra
				c.draw_line(p + Vector2(0, 0), p + Vector2(0, -44), Color("3a3533"), 3.0)
				c.draw_line(p + Vector2(-14, -36), p + Vector2(14, -36), Color("3a3533"), 2.5)
				for cx in [-12, 0, 12]:
					_box(c, p + Vector2(cx - 2, -46), 4, 10, WHITE)
					c.draw_circle(p + Vector2(cx, -49), 3, GOLD)
		"stalls":
			_diamond(c, p, INK, 0.72)
			if v == 0 or v == 1:
				_box(c, p + Vector2(-22, -20), 44, 20, Color("6e4b30"))
				for x in [-20, 17]:
					_box(c, p + Vector2(x, -44), 4, 44, Color("4f3422"))
				c.draw_colored_polygon(PackedVector2Array([p + Vector2(-26, -38), p + Vector2(0, -52), p + Vector2(26, -38), p + Vector2(24, -32), p + Vector2(-24, -32)]), Color("852b23") if v == 0 else Color("36574c"))
				c.draw_line(p + Vector2(-24, -34), p + Vector2(24, -34), GOLD, 2.0)
			elif v == 2:
				# Spice sacks & amphorae
				for sx in [-12, 4]:
					c.draw_circle(p + Vector2(sx, -10), 10, Color("a68d65"))
					_box(c, p + Vector2(sx - 4, -22), 8, 6, Color("8a724d"))
				c.draw_circle(p + Vector2(16, -14), 7, Color("a35436"))
			else:
				# Handcart with spoked wheel
				_box(c, p + Vector2(-20, -22), 36, 14, Color("704c30"))
				c.draw_arc(p + Vector2(-4, -6), 10, 0, TAU, 14, Color("4a311e"), 2.5)
				c.draw_line(p + Vector2(16, -16), p + Vector2(28, -10), Color("5c3d24"), 3.0)
		"crates":
			_diamond(c, p, Color("252f32"), 0.68)
			if v == 0 or v == 1:
				for side in [-1, 1]:
					var offset := Vector2(23 * side, -12)
					var up := Vector2(0, -25)
					var wood := Color("9e683d") if side == -1 else Color("75462e")
					c.draw_colored_polygon(PackedVector2Array([p, p + offset, p + offset + up, p + up]), wood)
					c.draw_line(p + up, p + offset, wood.darkened(0.35), 2.5)
					c.draw_line(p, p + up + offset, wood.darkened(0.35), 2.5)
				_diamond(c, p + Vector2(0, -37), Color("ba8454"), 0.48)
			elif v == 2:
				# Harbor rope coil & anchor
				c.draw_arc(p + Vector2(-6, -8), 11, 0, TAU, 16, Color("a88e5e"), 4.0)
				c.draw_line(p + Vector2(12, -32), p + Vector2(12, -4), Color("585d63"), 3.5)
				c.draw_arc(p + Vector2(12, -10), 10, 0.2, PI - 0.2, 12, Color("585d63"), 3.0)
			else:
				# Tarred pilings & hanging net
				for px in [-12, 8]:
					_box(c, p + Vector2(px, -36), 9, 36, Color("4d3b2d"))
				c.draw_line(p + Vector2(-8, -28), p + Vector2(12, -16), Color("948466"), 1.6)
				c.draw_line(p + Vector2(-8, -16), p + Vector2(12, -28), Color("948466"), 1.6)
		"pews":
			_diamond(c, p, INK, 0.68)
			if v == 0 or v == 1:
				# Carved abbey oak pew
				_box(c, p + Vector2(-24, -26), 48, 12, Color("543522"))
				_box(c, p + Vector2(-24, -14), 48, 10, Color("6e472d"))
				_box(c, p + Vector2(-22, -4), 6, 8, Color("3b2416"))
				_box(c, p + Vector2(16, -4), 6, 8, Color("3b2416"))
			elif v == 2:
				# Marble fluted sanctuary pillar
				_box(c, p + Vector2(-10, -52), 20, 52, Color("8a857c"))
				_box(c, p + Vector2(-14, -56), 28, 6, Color("a39d93"))
				_box(c, p + Vector2(-14, -4), 28, 6, Color("6e6a62"))
			else:
				# Tall brass candle-stand
				c.draw_line(p + Vector2(0, 0), p + Vector2(0, -40), Color("8c703b"), 3.0)
				_box(c, p + Vector2(-3, -52), 6, 14, WHITE)
				c.draw_circle(p + Vector2(0, -55), 14, Color("ffba5226"))
				c.draw_circle(p + Vector2(0, -55), 3.5, GOLD)
		"alchemy_benches":
			_diamond(c, p, INK, 0.70)
			if v == 0 or v == 1:
				# Glass alembic bench
				_box(c, p + Vector2(-22, -18), 44, 18, Color("4a3328"))
				_diamond(c, p - Vector2(0, 18), Color("634535"), 0.56)
				c.draw_circle(p + Vector2(-10, -28), 6, Color("49c98a"))
				c.draw_circle(p + Vector2(6, -26), 5, Color("9d6ce6"))
				c.draw_circle(p + Vector2(14, -30), 4, Color("e8a943"))
			elif v == 2:
				# Crystal focus stand
				_box(c, p + Vector2(-10, -24), 20, 24, Color("3c3d4a"))
				c.draw_colored_polygon(PackedVector2Array([p + Vector2(-7, -24), p + Vector2(0, -48), p + Vector2(7, -24)]), Color("72b8e8"))
				c.draw_circle(p + Vector2(0, -38), 14, Color("72b8e828"))
			else:
				# Stacked specimen jars
				_box(c, p + Vector2(-18, -36), 36, 36, Color("3b2922"))
				for jx in [-10, 0, 10]:
					_box(c, p + Vector2(jx - 3, -30), 6, 10, Color("66b59a"))
					_box(c, p + Vector2(jx - 3, -16), 6, 10, Color("c4824d"))
		"sewer_grates":
			_diamond(c, p, INK, 0.66)
			if v == 0 or v == 1:
				# Rusted iron sluice grate
				_box(c, p + Vector2(-20, -38), 40, 38, Color("3d3836"))
				for gx in [-14, -6, 2, 10]:
					_box(c, p + Vector2(gx, -34), 3, 32, Color("69605b"))
				c.draw_circle(p + Vector2(0, 0), 12, Color("20474a66"))
			elif v == 2:
				# Moss-slicked drainage pipe
				_box(c, p + Vector2(-16, -24), 32, 24, Color("4f4b48"))
				c.draw_circle(p + Vector2(0, -12), 10, Color("141717"))
				c.draw_circle(p + Vector2(0, 2), 9, Color("2a595c77"))
			else:
				# Slime-covered brick pier
				_box(c, p + Vector2(-14, -36), 28, 36, Color("5c453d"))
				_box(c, p + Vector2(-14, -12), 28, 12, Color("36593a"))
		"cages":
			_diamond(c, p, INK, 0.68)
			if v == 0 or v == 1:
				# Iron dungeon cell bars
				_box(c, p + Vector2(-20, -44), 40, 5, Color("42454a"))
				_box(c, p + Vector2(-20, -5), 40, 5, Color("42454a"))
				for bx in [-16, -8, 0, 8, 16]:
					_box(c, p + Vector2(bx, -42), 3, 40, Color("62666e"))
			elif v == 2:
				# Wooden pillory stocks
				_box(c, p + Vector2(-16, -30), 32, 14, Color("66442b"))
				_box(c, p + Vector2(-12, -16), 5, 16, Color("472e1c"))
				_box(c, p + Vector2(7, -16), 5, 16, Color("472e1c"))
				c.draw_circle(p + Vector2(0, -23), 5, INK)
			else:
				# Iron shackle post
				_box(c, p + Vector2(-5, -40), 10, 40, Color("4c4b52"))
				c.draw_arc(p + Vector2(-10, -22), 5, 0, TAU, 10, Color("7d828a"), 2.0)
				c.draw_arc(p + Vector2(10, -22), 5, 0, TAU, 10, Color("7d828a"), 2.0)
		"headstones":
			_diamond(c, p, INK, 0.60)
			if v == 0:
				# Leaning arched gravestone
				c.draw_colored_polygon(PackedVector2Array([p + Vector2(-11, 0), p + Vector2(-9, -32), p + Vector2(0, -38), p + Vector2(11, -30), p + Vector2(9, 0)]), Color("69676b"))
				c.draw_line(p + Vector2(-4, -22), p + Vector2(4, -22), Color("3c3a3e"), 2.0)
			elif v == 1:
				# Wrought-iron cemetery fence
				_box(c, p + Vector2(-22, -26), 44, 3, Color("2e3033"))
				for fx in [-18, -9, 0, 9, 18]:
					_box(c, p + Vector2(fx, -34), 3, 34, Color("3f4247"))
			elif v == 2:
				# Stone cross monument
				_box(c, p + Vector2(-4, -44), 8, 44, Color("757278"))
				_box(c, p + Vector2(-14, -34), 28, 7, Color("757278"))
			else:
				# Gnarled dead graveyard yew
				_box(c, p + Vector2(-5, -34), 10, 34, Color("45362c"))
				c.draw_line(p + Vector2(0, -30), p + Vector2(-18, -46), Color("45362c"), 3.0)
				c.draw_line(p + Vector2(0, -26), p + Vector2(18, -42), Color("45362c"), 3.0)
		"palisades":
			_diamond(c, p, INK, 0.66)
			if v == 0 or v == 1:
				# Sharpened timber stakes
				for sx in [-16, -6, 4, 14]:
					c.draw_colored_polygon(PackedVector2Array([p + Vector2(sx - 4, 0), p + Vector2(sx, -38 - (sx % 5)), p + Vector2(sx + 4, 0)]), Color("6b492e"))
				_box(c, p + Vector2(-20, -18), 40, 4, Color("4d331f"))
			elif v == 2:
				# Stacked supply crates & shield
				_box(c, p + Vector2(-16, -20), 22, 20, Color("754f30"))
				c.draw_circle(p + Vector2(10, -14), 10, Color("7a2c24"))
				c.draw_circle(p + Vector2(10, -14), 4, GOLD)
			else:
				# Watch-post torch & drum
				_box(c, p + Vector2(-4, -42), 6, 42, Color("573b24"))
				c.draw_circle(p + Vector2(-1, -46), 14, Color("ff9e4228"))
				c.draw_circle(p + Vector2(-1, -46), 4, GOLD)
				_box(c, p + Vector2(8, -14), 14, 14, Color("8a6a42"))
		_:
			var fl: String = bp.get("floor", "moss")
			if fl == "basalt":
				_diamond(c, p, Color("5c3228"), 0.52)
				_diamond(c, p - Vector2(0, 8), Color("cf6a3a"), 0.40)
				if v == 1:
					c.draw_colored_polygon(PackedVector2Array([p + Vector2(-8, -8), p + Vector2(0, -34), p + Vector2(8, -8)]), Color("4a2a24"))
			elif fl == "snow":
				_diamond(c, p, Color("466d80"), 0.52)
				_diamond(c, p - Vector2(0, 9), Color("94cad9"), 0.40)
				if v == 1:
					c.draw_colored_polygon(PackedVector2Array([p + Vector2(-10, -6), p + Vector2(0, -36), p + Vector2(10, -6)]), Color("b8e3f2"))
			else:
				_diamond(c, p, INK, 0.65)
				if v == 0 or v == 1:
					_diamond(c, p - Vector2(0, 13), Color("36473d"), 0.60)
					_diamond(c, p - Vector2(0, 21), Color("677867"), 0.46)
					for x in [-7, 0, 7]:
						c.draw_line(p + Vector2(x, -19), p + Vector2(x * 1.4, -31 + x), Color("889e64"), 2.5)
				elif v == 2:
					# Mossy fallen log
					_box(c, p + Vector2(-22, -12), 44, 12, Color("573d28"))
					_box(c, p + Vector2(-18, -14), 32, 4, Color("567346"))
				else:
					# Ancient gnarled pine / wildwood tree
					_box(c, p + Vector2(-4, -28), 8, 28, Color("593a24"))
					c.draw_colored_polygon(PackedVector2Array([p + Vector2(-20, -20), p + Vector2(0, -52), p + Vector2(20, -20)]), Color("32543d"))
					c.draw_colored_polygon(PackedVector2Array([p + Vector2(-15, -32), p + Vector2(0, -58), p + Vector2(15, -32)]), Color("446e4c"))
