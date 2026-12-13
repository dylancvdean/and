extends RefCounted

# Modular Isometric Interactive Prop & Object Sprite Library (55 bespoke dark-fantasy sprites).
# Each sprite renders distinct active vs used/opened/lit visual states with crisp silhouettes.

const GOLD = Color("d8a95a")
const WHITE = Color("efe4cb")
const INK = Color("19130f")
const SEA = Color("73c2be")
const CRIMSON = Color("8c271e")

static func _box(c: CanvasItem, p: Vector2, w: float, h: float, color: Color):
	c.draw_rect(Rect2(p, Vector2(w, h)), color)

static func _diamond(c: CanvasItem, p: Vector2, color: Color, scale_factor := 1.0):
	var pts := PackedVector2Array()
	for offset in [Vector2(0,-25), Vector2(49,0), Vector2(0,25), Vector2(-49,0)]:
		pts.append(p + offset * scale_factor)
	c.draw_colored_polygon(pts, color)

static func draw_prop(c: CanvasItem, kind: String, p: Vector2, used: bool, accent: Color, biome := "grove", clock := 0.0) -> bool:
	var pulse := 0.88 + 0.12 * sin(clock * 5.0 + p.x * 0.05)
	match kind:
		# --- Core 13 Interactive Landmarks ---
		"cache":
			if used:
				_box(c, p + Vector2(-19, -37), 38, 17, INK)
				_box(c, p + Vector2(-16, -34), 32, 12, Color("804427"))
				_box(c, p + Vector2(-16, -21), 32, 9, INK)
			else:
				_box(c, p + Vector2(-20, -28), 40, 14, Color("713a32"))
				_box(c, p + Vector2(-19, -26), 38, 5, Color("f6b751"))
			for x in [-13, 9]:
				_box(c, p + Vector2(x, -15 if used else -28), 4, 17 if used else 30, accent)
			_box(c, p + Vector2(-4, -16), 8, 9, accent)
			_box(c, p + Vector2(-1, -13), 2, 5, INK)
		"shrine":
			for x in [-15, 9]:
				_box(c, p + Vector2(x, -39), 7, 39, Color("703638"))
				_box(c, p + Vector2(x, -39), 3, 39, Color("e8714c"))
			_box(c, p + Vector2(-21, -36), 42, 6, accent)
			c.draw_colored_polygon(PackedVector2Array([p + Vector2(-27, -41), p + Vector2(0, -58), p + Vector2(27, -41), p + Vector2(0, -36)]), Color("243445"))
			c.draw_line(p + Vector2(-23, -41), p + Vector2(23, -41), accent, 3)
			c.draw_circle(p - Vector2(0, 17), 10, INK)
			c.draw_circle(p - Vector2(0, 17), 7, SEA if used else GOLD)
			if used:
				c.draw_circle(p - Vector2(0, 17), 24 * pulse, Color("a1f2ef40"))
		"fire":
			for i in 8:
				var a := TAU * i / 8.0
				c.draw_circle(p + Vector2(cos(a) * 18, sin(a) * 8), 5, Color("859092"))
			for x in [-1, 1]:
				c.draw_line(p + Vector2(-11, 6 * x), p + Vector2(11, -6 * x), Color("a96a3b"), 6)
			if used:
				c.draw_circle(p - Vector2(0, 12), 37 * pulse, Color("ff833c42"))
				for i in 3:
					var base := p + Vector2(0, -5 - i * 2)
					var h := 41 - i * 12
					c.draw_colored_polygon(PackedVector2Array([base + Vector2(-h * 0.36, 0), base + Vector2(-h * 0.21, -h * 0.65), base + Vector2(3, -h), base + Vector2(h * 0.38, 0)]), Color(["e44822", "ff9b3f", "fff5b6"][i]))
			else:
				for i in 4:
					c.draw_circle(p + Vector2(-4 + i * 2, -8 - i * 8), 3 + i, Color("d4cbc081"))
		"ruin":
			for i in 3:
				var x := -20 + i * 15
				var h := [38, 23, 48][i] as int
				_box(c, p + Vector2(x, -h), 12, h, Color("67757a"))
				_box(c, p + Vector2(x, -h), 6, h, Color("bfb49b"))
				_box(c, p + Vector2(x - 2, -h), 16, 6, Color("ddd3bc"))
				_box(c, p + Vector2(x - 2, -6), 16, 6, Color("889393"))
				if used:
					_box(c, p + Vector2(x + 3, 8 - h), 5, 8, SEA)
		"tree":
			_box(c, p + Vector2(-5, -40), 10, 41, Color("76452e"))
			var leaf := Color({"grove":"3da570", "ember":"e87435", "frost":"9bded5"}.get(biome, "3da570"))
			for i in 3:
				var tip := p - Vector2(0, 32 + i * 13)
				var width := 25 - i * 5
				c.draw_colored_polygon(PackedVector2Array([tip + Vector2(-width, 19), tip + Vector2(0, -5), tip + Vector2(width, 19)]), leaf.darkened(0.45 - i * 0.2))
				c.draw_colored_polygon(PackedVector2Array([tip + Vector2(0, 19), tip + Vector2(0, -5), tip + Vector2(width, 19)]), leaf.lightened(0.1 * i))
				if not used:
					c.draw_circle(tip + Vector2(10 - i * 7, 12), 4, accent)
		"crystal":
			for i in 3:
				var base := p + Vector2((i - 1) * 13, 4)
				var tip := base + Vector2((i - 1) * 8, -(47 if i == 1 else 30) * (0.42 if used else 1.0))
				var mid := base.lerp(tip, 0.7)
				c.draw_colored_polygon(PackedVector2Array([base - Vector2(6, 0), mid - Vector2(10, 0), tip, base]), Color("9672cf"))
				c.draw_colored_polygon(PackedVector2Array([base, tip, mid + Vector2(10, 0), base + Vector2(7, 0)]), Color("d7b5fd"))
				c.draw_line(tip, mid + Vector2(9, 0), WHITE, 2)
		"tent":
			var peak := p + Vector2(-6, -44)
			c.draw_colored_polygon(PackedVector2Array([p + Vector2(-25, 0), peak, p + Vector2(8, 0)]), Color("f4c575"))
			c.draw_colored_polygon(PackedVector2Array([p + Vector2(8, 0), peak, peak + Vector2(17, 2), p + Vector2(26, -5)]), Color("ae6037"))
			c.draw_colored_polygon(PackedVector2Array([p + Vector2(-17, 0), peak + Vector2(0, 12), p + Vector2(1, 0)]), GOLD if used else INK)
			c.draw_line(peak - Vector2(0, 8), p + Vector2(-7, 0), Color("724431"), 3)
		"trap":
			c.draw_arc(p - Vector2(0, 4), 15, 0, TAU, 16, Color("4a4543") if used else Color("7a6d68"), 2.5, true)
			for i in 6:
				var a := TAU * i / 6.0
				var tip := p + Vector2(cos(a) * 14, sin(a) * 7 - 4)
				c.draw_line(tip, tip + Vector2(0, -3 if used else -8), Color("b8543d") if not used else Color("5c524c"), 2.0)
			if not used:
				c.draw_circle(p - Vector2(0, 4), 4, Color("c94a38"))
		"locked":
			_box(c, p + Vector2(-19, -26), 38, 28, Color("2e2a2c"))
			_box(c, p + Vector2(-16, -23), 32, 22, Color("4d464a"))
			for x in [-11, 7]:
				_box(c, p + Vector2(x, -26), 4, 28, Color("8c6f47"))
			c.draw_line(p + Vector2(-18, -12), p + Vector2(18, -12), Color("8c6f47"), 2.5)
			c.draw_circle(p - Vector2(0, 12), 5, Color("5c524c") if used else GOLD)
			if not used:
				c.draw_circle(p - Vector2(0, 12), 11 * pulse, Color("d8a95a26"))
		"fallen":
			c.draw_colored_polygon(PackedVector2Array([p + Vector2(-20, 2), p + Vector2(-8, -12), p + Vector2(14, -10), p + Vector2(20, 4)]), Color("4f2d28"))
			c.draw_circle(p + Vector2(-6, -6), 9, Color("6e7478"))
			c.draw_circle(p + Vector2(-6, -6), 4, Color("8c6f47"))
			c.draw_line(p + Vector2(4, -2), p + Vector2(16, -18), Color("b5bdc2"), 2.2)
			c.draw_line(p + Vector2(10, -15), p + Vector2(17, -10), GOLD, 2.0)
		"spring":
			c.draw_arc(p - Vector2(0, 6), 18, 0, TAU, 20, Color("6e6860"), 5.0, true)
			c.draw_circle(p - Vector2(0, 6), 14, Color("244247") if used else Color("367378"))
			if not used:
				c.draw_circle(p - Vector2(0, 6), 18 * pulse, Color("7fd4d424"))
				c.draw_arc(p - Vector2(0, 6), 8, 0.4, 2.6, 12, Color("c2f0eb"), 1.6, true)
		"secret":
			_diamond(c, p - Vector2(0, 2), Color("4f4b44"), 0.48)
			c.draw_line(p + Vector2(-12, -4), p + Vector2(10, 4), Color("1a1612"), 2.0)
			if not used:
				c.draw_circle(p - Vector2(0, 6), 9 * pulse, Color("e8c47622"))
				c.draw_circle(p - Vector2(0, 6), 2.5, GOLD)
			else:
				_diamond(c, p - Vector2(0, 2), Color("14100d"), 0.28)
		"banner":
			c.draw_circle(p - Vector2(0, 2), 11, Color("5c564e"))
			c.draw_line(p + Vector2(0, -2), p + Vector2(0, -54), Color("856842"), 3.0)
			c.draw_line(p + Vector2(-14, -46), p + Vector2(14, -46), GOLD, 2.5)
			var flag_tint := Color("592c27") if used else CRIMSON
			c.draw_colored_polygon(PackedVector2Array([p + Vector2(-12, -45), p + Vector2(12, -45), p + Vector2(12, -20), p + Vector2(0, -27), p + Vector2(-12, -20)]), flag_tint)
			c.draw_circle(p - Vector2(0, 35), 4, GOLD)

		# --- Tavern & Town (8 new sprites) ---
		"bar_counter":
			_box(c, p + Vector2(-26, -22), 52, 22, Color("54341f"))
			_box(c, p + Vector2(-28, -26), 56, 6, Color("7d5133"))
			for mx in [-16, -2, 12]:
				_box(c, p + Vector2(mx, -34), 6, 8, Color("8a9096") if not used else Color("54585c"))
				if not used:
					c.draw_circle(p + Vector2(mx + 3, -35), 3, Color("e8d29c"))
		"hearth":
			_box(c, p + Vector2(-24, -44), 48, 44, Color("524d4a"))
			_box(c, p + Vector2(-27, -48), 54, 6, Color("6e6761"))
			_box(c, p + Vector2(-14, -26), 28, 26, Color("1a120e"))
			c.draw_circle(p + Vector2(0, -14), 26 * pulse, Color("ff8c382c"))
			c.draw_colored_polygon(PackedVector2Array([p + Vector2(-10, -2), p + Vector2(0, -22), p + Vector2(10, -2)]), Color("e85d24"))
			c.draw_colored_polygon(PackedVector2Array([p + Vector2(-5, -2), p + Vector2(0, -14), p + Vector2(5, -2)]), GOLD)
		"notice_board":
			_box(c, p + Vector2(-18, -46), 5, 46, Color("4f321e"))
			_box(c, p + Vector2(13, -46), 5, 46, Color("4f321e"))
			_box(c, p + Vector2(-20, -44), 40, 26, Color("6e492e"))
			for nx in [-14, -3, 7]:
				_box(c, p + Vector2(nx, -40 + (nx % 4)), 9, 12, WHITE if not used else Color("b5a68b"))
				c.draw_circle(p + Vector2(nx + 4, -39 + (nx % 4)), 1.5, CRIMSON)
		"keg_rack":
			_box(c, p + Vector2(-22, -12), 44, 12, Color("452b1a"))
			for kx in [-12, 8]:
				c.draw_circle(p + Vector2(kx, -20), 10, Color("6e4427"))
				c.draw_arc(p + Vector2(kx, -20), 10, 0, TAU, 14, Color("3c3633"), 2.0)
				c.draw_circle(p + Vector2(kx, -20), 2.5, GOLD if not used else Color("54493c"))
			c.draw_circle(p + Vector2(-2, -33), 9, Color("7d5030"))
		"chandelier":
			c.draw_line(p + Vector2(0, -56), p + Vector2(0, -34), Color("3c3836"), 2.5)
			c.draw_arc(p + Vector2(0, -34), 16, 0, TAU, 18, Color("4d4642"), 3.0)
			for i in 4:
				var a := TAU * i / 4.0
				var cp := p + Vector2(cos(a) * 15, -34 + sin(a) * 7)
				_box(c, cp - Vector2(2, 8), 4, 8, WHITE)
				if not used:
					c.draw_circle(cp - Vector2(0, 10), 10 * pulse, Color("ffba5224"))
					c.draw_circle(cp - Vector2(0, 10), 3, GOLD)
		"bedroll":
			_box(c, p + Vector2(-20, -10), 40, 12, Color("6e342a") if not used else Color("4a2e28"))
			_box(c, p + Vector2(-20, -14), 12, 8, Color("d9cbb0"))
			_box(c, p + Vector2(-8, -10), 26, 4, Color("8f493b"))
		"cellar_door":
			_diamond(c, p - Vector2(0, 2), Color("4f3422"), 0.56)
			c.draw_line(p + Vector2(-16, -2), p + Vector2(16, -2), INK, 2.0)
			c.draw_arc(p + Vector2(0, -4), 5, 0, TAU, 10, GOLD if not used else Color("5c544b"), 2.0)
			if used:
				_diamond(c, p - Vector2(0, 2), Color("120d0a"), 0.34)
		"hanging_sign":
			_box(c, p + Vector2(-16, -54), 5, 54, Color("4a301e"))
			_box(c, p + Vector2(-16, -50), 34, 4, Color("3c3735"))
			_box(c, p + Vector2(-6, -44), 24, 18, Color("6b4428"))
			c.draw_circle(p + Vector2(6, -35), 5, GOLD if not used else Color("8a7858"))

		# --- Dungeon & Crypt (8 new sprites) ---
		"sarcophagus":
			_box(c, p + Vector2(-22, -22), 44, 22, Color("545157"))
			_box(c, p + Vector2(-20, -28 if not used else -24), 40, 8, Color("736e75"))
			if used:
				_box(c, p + Vector2(-14, -22), 28, 12, INK)
			else:
				c.draw_line(p + Vector2(-12, -24), p + Vector2(12, -24), GOLD, 2.0)
		"iron_maiden":
			_box(c, p + Vector2(-12, -48), 24, 48, Color("3a3d42"))
			c.draw_circle(p + Vector2(0, -48), 12, Color("4a4d54"))
			c.draw_line(p + Vector2(0, -46), p + Vector2(0, -2), INK, 2.0)
			if used:
				_box(c, p + Vector2(-8, -40), 16, 36, Color("171314"))
			else:
				c.draw_circle(p + Vector2(-4, -48), 1.8, CRIMSON)
				c.draw_circle(p + Vector2(4, -48), 1.8, CRIMSON)
		"bone_pile":
			for i in 5:
				var off := Vector2((i - 2) * 7, -4 - (i % 2) * 6)
				c.draw_line(p + off - Vector2(6, 2), p + off + Vector2(6, -2), Color("d6ccb6"), 3.0)
			c.draw_circle(p + Vector2(-6, -12), 6, Color("e3dac5"))
			c.draw_circle(p + Vector2(7, -9), 5, Color("cfc5b0"))
			if not used:
				c.draw_circle(p + Vector2(0, -6), 3, GOLD)
		"portcullis":
			_box(c, p + Vector2(-24, -48), 48, 6, Color("4d4a4f"))
			var drop := 14 if used else 44
			for gx in [-18, -9, 0, 9, 18]:
				_box(c, p + Vector2(gx, -44), 3, drop, Color("666b73"))
			_box(c, p + Vector2(-20, -44 + drop - 4), 40, 3, Color("4f5359"))
		"lever":
			_box(c, p + Vector2(-12, -10), 24, 10, Color("575459"))
			var tip := p + (Vector2(14, -34) if used else Vector2(-14, -34))
			c.draw_line(p + Vector2(0, -8), tip, Color("7d828a"), 3.5)
			c.draw_circle(tip, 4.5, SEA if used else CRIMSON)
		"brazier_urn":
			c.draw_line(p + Vector2(-12, 2), p + Vector2(0, -22), Color("453e3b"), 3.0)
			c.draw_line(p + Vector2(12, 2), p + Vector2(0, -22), Color("453e3b"), 3.0)
			c.draw_circle(p + Vector2(0, -24), 12, Color("5c4e44"))
			if used or true:
				var glow := Color("ff8c3832") if not used else Color("73c2be32")
				c.draw_circle(p + Vector2(0, -30), 20 * pulse, glow)
				c.draw_circle(p + Vector2(0, -28), 6, GOLD if not used else SEA)
		"gibbet":
			_box(c, p + Vector2(-16, -56), 5, 56, Color("4a3322"))
			_box(c, p + Vector2(-16, -56), 24, 4, Color("4a3322"))
			c.draw_line(p + Vector2(4, -52), p + Vector2(4, -38), Color("6e7278"), 2.0)
			_box(c, p + Vector2(-6, -38), 20, 26, Color("3c3f45"))
			for cx in [-2, 4, 10]:
				c.draw_line(p + Vector2(cx, -38), p + Vector2(cx, -12), Color("6e7278"), 2.0)
		"blood_altar":
			_box(c, p + Vector2(-22, -24), 44, 24, Color("474347"))
			_box(c, p + Vector2(-24, -28), 48, 6, Color("666066"))
			c.draw_circle(p + Vector2(0, -25), 9, Color("59211d") if used else Color("9e1f19"))
			if not used:
				c.draw_circle(p + Vector2(0, -25), 14 * pulse, Color("b8251e28"))

		# --- Arcane & Library (7 new sprites) ---
		"bookshelf":
			_box(c, p + Vector2(-22, -46), 44, 46, Color("472d22"))
			for y in [-16, -30, -42]:
				for n in 5:
					var col = [Color("8f3427"), Color("446b68"), Color("8f6338"), Color("5c4875")][(n + absi(y)) % 4]
					_box(c, p + Vector2(-18 + n * 7, y), 6, 11, col)
		"lectern":
			_box(c, p + Vector2(-4, -32), 8, 32, Color("593a24"))
			_box(c, p + Vector2(-14, -4), 28, 5, Color("422a19"))
			c.draw_colored_polygon(PackedVector2Array([p + Vector2(-16, -30), p + Vector2(16, -30), p + Vector2(12, -42), p + Vector2(-12, -42)]), Color("785032"))
			_box(c, p + Vector2(-10, -40), 20, 10, WHITE)
			if not used:
				c.draw_circle(p + Vector2(0, -35), 11 * pulse, Color("e8c47626"))
		"alchemy_table":
			_box(c, p + Vector2(-22, -20), 44, 20, Color("543828"))
			_box(c, p + Vector2(-24, -24), 48, 5, Color("734d36"))
			c.draw_circle(p + Vector2(-10, -30), 6, Color("3ec986") if not used else Color("306149"))
			c.draw_circle(p + Vector2(4, -32), 5, Color("9d6ce6") if not used else Color("4f3c6b"))
			c.draw_circle(p + Vector2(14, -29), 4, GOLD)
		"orrery":
			_box(c, p + Vector2(-10, -14), 20, 14, Color("5c4932"))
			c.draw_line(p + Vector2(0, -14), p + Vector2(0, -34), GOLD, 2.5)
			c.draw_arc(p + Vector2(0, -34), 16, 0, TAU, 20, GOLD, 1.8)
			c.draw_arc(p + Vector2(0, -34), 10, 0, TAU, 16, Color("94b8c9"), 1.6)
			c.draw_circle(p + Vector2(0, -34), 4.5, Color("f0b848"))
			c.draw_circle(p + Vector2(cos(clock) * 15, -34 + sin(clock) * 6), 3.0, SEA)
		"mirror":
			_box(c, p + Vector2(-14, -50), 28, 48, Color("735933"))
			_box(c, p + Vector2(-10, -46), 20, 40, Color("667a85") if not used else Color("333d42"))
			c.draw_line(p + Vector2(-8, -42), p + Vector2(6, -14), Color("c4dce888"), 2.0)
		"runic_circle":
			c.draw_arc(p - Vector2(0, 4), 20, 0, TAU, 24, Color("465466") if used else Color("7cb8ff"), 2.2)
			c.draw_arc(p - Vector2(0, 4), 12, 0, TAU, 16, Color("465466") if used else Color("b088ff"), 1.8)
			if not used:
				c.draw_circle(p - Vector2(0, 4), 22 * pulse, Color("7cb8ff22"))
		"scroll_rack":
			_box(c, p + Vector2(-18, -36), 36, 36, Color("5c3d26"))
			for sy in [-30, -20, -10]:
				for sx in [-12, -2, 8]:
					c.draw_circle(p + Vector2(sx, sy), 3.5, WHITE if not used else Color("7a6d59"))

		# --- Forge & Armory (6 new sprites) ---
		"anvil_block":
			_box(c, p + Vector2(-12, -16), 24, 18, Color("4d3320"))
			c.draw_colored_polygon(PackedVector2Array([p + Vector2(-20, -26), p + Vector2(18, -26), p + Vector2(24, -18), p + Vector2(12, -14), p + Vector2(-14, -14)]), Color("5c6069"))
			c.draw_line(p + Vector2(-18, -26), p + Vector2(18, -26), Color("a8b0ba"), 2.5)
		"weapon_rack":
			_box(c, p + Vector2(-22, -44), 4, 44, Color("543622"))
			_box(c, p + Vector2(18, -44), 4, 44, Color("543622"))
			_box(c, p + Vector2(-22, -32), 44, 4, Color("6e482e"))
			for wx in [-12, 0, 10]:
				c.draw_line(p + Vector2(wx, -2), p + Vector2(wx, -46), Color("b8c0c9") if not used else Color("5c6066"), 2.6)
				c.draw_line(p + Vector2(wx - 4, -14), p + Vector2(wx + 4, -14), GOLD, 2.0)
		"armor_stand":
			_box(c, p + Vector2(-3, -46), 6, 46, Color("4f321e"))
			_box(c, p + Vector2(-12, -38), 24, 22, Color("707780") if not used else Color("4a4e54"))
			c.draw_circle(p + Vector2(0, -46), 8, Color("8a919c") if not used else Color("545961"))
			_box(c, p + Vector2(-5, -47), 10, 2.5, INK)
		"quench_trough":
			_box(c, p + Vector2(-22, -18), 44, 18, Color("424042"))
			_box(c, p + Vector2(-18, -16), 36, 10, Color("2e606b"))
			if not used:
				for si in 3:
					c.draw_circle(p + Vector2(-8 + si * 8, -24 - si * 4), 4, Color("d8e3e666"))
		"furnace":
			_box(c, p + Vector2(-22, -48), 44, 48, Color("4a3732"))
			_box(c, p + Vector2(-12, -26), 24, 22, Color("21120e"))
			c.draw_circle(p + Vector2(0, -16), 22 * pulse, Color("ff622436"))
			c.draw_circle(p + Vector2(0, -16), 9, Color("ff9233"))
		"ore_cart":
			c.draw_colored_polygon(PackedVector2Array([p + Vector2(-22, -28), p + Vector2(22, -28), p + Vector2(16, -8), p + Vector2(-16, -8)]), Color("52555c"))
			c.draw_circle(p + Vector2(-12, -4), 6, Color("303236"))
			c.draw_circle(p + Vector2(12, -4), 6, Color("303236"))
			if not used:
				for ox in [-8, 0, 8]:
					c.draw_circle(p + Vector2(ox, -28), 5, GOLD if ox == 0 else Color("8f7356"))

		# --- Harbor, Market & Wilds (15 new sprites) ---
		"mooring_post":
			_box(c, p + Vector2(-8, -32), 16, 32, Color("4f3c2d"))
			c.draw_arc(p + Vector2(0, -12), 14, 0, TAU, 16, Color("a88e5e"), 3.5)
			c.draw_circle(p + Vector2(0, -32), 8, Color("6b523d"))
		"rowboat":
			c.draw_colored_polygon(PackedVector2Array([p + Vector2(-26, -6), p + Vector2(0, -20), p + Vector2(26, -6), p + Vector2(16, 8), p + Vector2(-16, 8)]), Color("754b2e"))
			c.draw_line(p + Vector2(-14, -4), p + Vector2(14, -4), Color("4f321e"), 3.0)
			c.draw_line(p + Vector2(-6, -10), p + Vector2(18, -24), Color("a3764b"), 2.5)
		"lantern_post":
			_box(c, p + Vector2(-3, -54), 6, 54, Color("36383d"))
			_box(c, p + Vector2(-3, -52), 16, 3, Color("36383d"))
			_box(c, p + Vector2(7, -49), 10, 14, Color("4a453e"))
			c.draw_circle(p + Vector2(12, -42), 18 * pulse, Color("ffb84d2a"))
			c.draw_circle(p + Vector2(12, -42), 4.5, GOLD)
		"merchant_cart":
			_box(c, p + Vector2(-24, -24), 48, 16, Color("704b2d"))
			c.draw_colored_polygon(PackedVector2Array([p + Vector2(-24, -24), p + Vector2(-16, -44), p + Vector2(16, -44), p + Vector2(24, -24)]), Color("d6c39c"))
			c.draw_arc(p + Vector2(-14, -6), 8, 0, TAU, 12, Color("472e1b"), 2.5)
			c.draw_arc(p + Vector2(14, -6), 8, 0, TAU, 12, Color("472e1b"), 2.5)
		"gallows":
			_box(c, p + Vector2(-22, -8), 44, 8, Color("593b25"))
			_box(c, p + Vector2(-16, -54), 5, 48, Color("4a301e"))
			_box(c, p + Vector2(-16, -54), 28, 4, Color("4a301e"))
			c.draw_line(p + Vector2(6, -50), p + Vector2(6, -24), Color("bfa36f"), 2.0)
			c.draw_arc(p + Vector2(6, -20), 4, 0, TAU, 10, Color("bfa36f"), 1.8)
		"standing_stone":
			c.draw_colored_polygon(PackedVector2Array([p + Vector2(-12, 0), p + Vector2(-10, -48), p + Vector2(2, -56), p + Vector2(12, -42), p + Vector2(10, 0)]), Color("5e6361"))
			c.draw_line(p + Vector2(0, -42), p + Vector2(0, -16), SEA if used else GOLD, 2.2)
			c.draw_arc(p + Vector2(0, -32), 6, 0, TAU, 12, SEA if used else GOLD, 1.8)
		"mushroom_ring":
			for i in 5:
				var a := TAU * i / 5.0
				var mp := p + Vector2(cos(a) * 14, sin(a) * 7 - 4)
				_box(c, mp - Vector2(2, 6), 4, 8, Color("d9cfb8"))
				c.draw_circle(mp - Vector2(0, 8), 6, Color("54a68e") if not used else Color("4a5e56"))
			if not used:
				c.draw_circle(p - Vector2(0, 6), 18 * pulse, Color("54e0b822"))
		"hollow_stump":
			_box(c, p + Vector2(-16, -18), 32, 18, Color("593c26"))
			c.draw_circle(p + Vector2(0, -18), 14, Color("755236"))
			c.draw_circle(p + Vector2(0, -18), 8, Color("1c120d"))
			if not used:
				c.draw_circle(p + Vector2(0, -18), 3, GOLD)
		"spider_nest":
			c.draw_circle(p + Vector2(0, -10), 16, Color("cfc9be66"))
			for i in 6:
				var a := TAU * i / 6.0
				c.draw_line(p + Vector2(0, -10), p + Vector2(cos(a) * 18, -10 + sin(a) * 12), Color("e0dbd188"), 1.4)
			if not used:
				c.draw_circle(p + Vector2(-5, -12), 5, Color("e8e2d5"))
				c.draw_circle(p + Vector2(6, -8), 4, Color("e8e2d5"))
		"totem":
			_box(c, p + Vector2(-5, -52), 10, 52, Color("63432b"))
			c.draw_circle(p + Vector2(0, -44), 7, Color("e3dac5"))
			c.draw_line(p + Vector2(-14, -36), p + Vector2(14, -36), Color("8c271e"), 3.0)
			c.draw_circle(p + Vector2(0, -24), 4, GOLD if not used else Color("544c44"))
		"grave_marker":
			c.draw_colored_polygon(PackedVector2Array([p + Vector2(-10, 0), p + Vector2(-9, -28), p + Vector2(0, -34), p + Vector2(9, -28), p + Vector2(10, 0)]), Color("6b696e"))
			c.draw_line(p + Vector2(-4, -20), p + Vector2(4, -20), Color("3c3a3e"), 2.0)
			c.draw_line(p + Vector2(0, -25), p + Vector2(0, -13), Color("3c3a3e"), 2.0)
		"camp_cauldron":
			c.draw_line(p + Vector2(-14, 2), p + Vector2(0, -38), Color("4a3322"), 2.5)
			c.draw_line(p + Vector2(14, 2), p + Vector2(0, -38), Color("4a3322"), 2.5)
			c.draw_circle(p + Vector2(0, -14), 12, Color("2e3033"))
			c.draw_circle(p + Vector2(0, -20), 8, Color("68a357") if not used else Color("384534"))
			c.draw_circle(p + Vector2(0, -2), 5, Color("e86b24"))
		"bell_frame":
			_box(c, p + Vector2(-16, -48), 5, 48, Color("543822"))
			_box(c, p + Vector2(11, -48), 5, 48, Color("543822"))
			_box(c, p + Vector2(-18, -50), 36, 5, Color("6e4a2e"))
			c.draw_colored_polygon(PackedVector2Array([p + Vector2(-10, -24), p + Vector2(-6, -42), p + Vector2(6, -42), p + Vector2(10, -24)]), Color("a68846"))
			c.draw_circle(p + Vector2(0, -22), 3, GOLD)
		"statue":
			_box(c, p + Vector2(-14, -14), 28, 14, Color("59575c"))
			_box(c, p + Vector2(-8, -44), 16, 30, Color("7d7a80"))
			c.draw_circle(p + Vector2(0, -50), 7, Color("8f8c94"))
			c.draw_line(p + Vector2(8, -42), p + Vector2(12, -16), Color("a8b0ba"), 2.5)
		"fountain":
			c.draw_arc(p - Vector2(0, 6), 20, 0, TAU, 22, Color("78746e"), 5.0)
			c.draw_circle(p - Vector2(0, 6), 16, Color("31666e") if not used else Color("233d42"))
			_box(c, p + Vector2(-4, -26), 8, 22, Color("8c8780"))
			c.draw_circle(p + Vector2(0, -26), 8, Color("78746e"))
			if not used:
				c.draw_circle(p + Vector2(0, -28), 10 * pulse, Color("8ee6e632"))
		"sundial":
			_box(c, p + Vector2(-5, -26), 10, 26, Color("75716b"))
			c.draw_circle(p + Vector2(0, -28), 12, Color("8f8a82"))
			c.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -28), p + Vector2(0, -40), p + Vector2(8, -28)]), GOLD)
		_:
			return false
	return true
