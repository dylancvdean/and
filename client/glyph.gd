extends Button

# Original vector glyphs in a 40-unit square. Controls keep native focus,
# tooltips and activation while their contents follow the live game state.
const IVORY = Color("f0e4ca")
const BRASS = Color("cfa158")
const SHADE = Color("140f0c")
const TONES = {
	"challenge":"ee8a64","attack":"ff9466","advance":"e5b576","flee":"f19c85",
	"guard":"99cff2","rally":"ecc779","mend":"82dfaa","potion":"f67e98",
	"renew":"67efbd","draught":"70d5f4","volley":"ace178","ward":"a7bfff","burst":"efa1f4","shimmer":"dabcff","ai":"baabf7",
	"shove":"f2a359","disengage":"7dd3c8","stabilize":"6ee7b7","bless":"fde68a","frostbite":"7dd3fc","mark":"f87171",
	"antitoxin":"6ee7b7","smoke":"cbd5e1","oil":"f5b954","phial":"fff0a6",
	"sneak":"c084fc","smite":"fde047","firebolt":"fb923c","entangle":"86efac","radiance":"fef08a",
	"explore":"85e2cb","near":"9cddb0","labels":"89cfde","center":"8fc6f5","link":"d8a95a","split":"c97b63",
	"rest":"abafff","short_rest":"ffb46e","pack":"f8bd70","light":"ffbf70"
}
var glyph := ""
var caption := ""
var hotkey := ""
var member := {}
var active := false
var ink := BRASS

func _ready():
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal","pressed","hover","focus","disabled","hover_pressed"]:
		add_theme_stylebox_override(state,StyleBoxEmpty.new())
	focus_mode = Control.FOCUS_NONE

func stroke(points:Array, color:Color, width:=1.7):
	draw_polyline(PackedVector2Array(points),color,width,true)

func fill(points:Array,color:Color):
	draw_colored_polygon(PackedVector2Array(points),color)

func disk(x,y,r,c):
	draw_circle(Vector2(x,y),r,c,true,-1,true)

func gem(x,y,r,c):
	fill([Vector2(x,y-r),Vector2(x+r*0.72,y),Vector2(x,y+r),Vector2(x-r*0.72,y)],c)

func portrait():
	var coat := Color.from_string(member.appearance,BRASS)
	if member.hp <= 0:
		coat = Color("696568")
	disk(0,0,23,coat.darkened(0.73))
	for i in 14:
		var d := Vector2.UP.rotated(i*TAU/14)
		draw_line(13*d,22*d,coat.darkened(0.49),1,true)
	fill([Vector2(-21,18),Vector2(-15,7),Vector2(0,1),Vector2(15,7),Vector2(21,18),Vector2(0,22)],coat.darkened(0.2))
	fill([Vector2(-19,16),Vector2(-13,7),Vector2(-5,4),Vector2(0,19)],coat)
	fill([Vector2(19,16),Vector2(13,7),Vector2(5,4),Vector2(0,19)],coat.darkened(0.36))
	fill([Vector2(-10,-8),Vector2(0,-15),Vector2(10,-8),Vector2(7,4),Vector2(0,10),Vector2(-7,4)],Color("352939"))
	match member.role:
		"Guardian":
			fill([Vector2(-13,-4),Vector2(-11,-14),Vector2(0,-20),Vector2(11,-14),Vector2(13,-4),Vector2(0,-1)],Color("8f9fa9"))
			fill([Vector2(0,-20),Vector2(11,-14),Vector2(13,-4),Vector2(0,-1)],Color("516079"))
			stroke([Vector2(-12,-5),Vector2(0,-2),Vector2(12,-5)],BRASS,2.7)
			stroke([Vector2(0,-18),Vector2(0,4)],IVORY,2.6)
			for x in [-1,1]:
				fill([Vector2(x*12,-5),Vector2(x*10,4),Vector2(x*4,9),Vector2(x*7,-2)],Color("afbfca"))
		"Mage":
			fill([Vector2(-14,-7),Vector2(-9,-17),Vector2(7,-24),Vector2(3,-18),Vector2(14,-7)],coat)
			fill([Vector2(-14,-7),Vector2(1,-14),Vector2(14,-7)],coat.darkened(0.42))
			stroke([Vector2(-19,-5),Vector2(0,-8),Vector2(19,-5)],BRASS,3)
			gem(0,-10,5,IVORY)
		"Ranger":
			fill([Vector2(-15,-3),Vector2(-6,-20),Vector2(5,-16),Vector2(16,-4)],coat)
			stroke([Vector2(-16,-3),Vector2(1,-7),Vector2(16,-4)],BRASS,3)
			stroke([Vector2(-7,-6),Vector2(-14,-20)],IVORY,2)
		"Rogue":
			fill([Vector2(-15,6),Vector2(-13,-10),Vector2(0,-22),Vector2(13,-10),Vector2(15,6),Vector2(8,-4),Vector2(0,-10),Vector2(-8,-4)],coat.darkened(0.28))
			stroke([Vector2(-11,2),Vector2(0,7),Vector2(11,2)],Color("2b2328"),4)
		"Paladin":
			fill([Vector2(-13,-4),Vector2(-11,-15),Vector2(0,-21),Vector2(11,-15),Vector2(13,-4),Vector2(0,-1)],Color("c9b995"))
			stroke([Vector2(-13,-10),Vector2(-19,-18)],BRASS,2.4)
			stroke([Vector2(13,-10),Vector2(19,-18)],BRASS,2.4)
			gem(0,-12,5,IVORY)
		_:
			draw_arc(Vector2(0,-5),15,PI,TAU,24,BRASS,2,true)
			stroke([Vector2(-11,8),Vector2(-11,-8),Vector2(0,-16),Vector2(11,-8),Vector2(11,8)],coat.lightened(0.22),5)
			gem(0,-10,5,BRASS)
	for x in [-5,5]:
		disk(x,-0.5,1.65,IVORY)
	gem(0,14,4,BRASS)
	gem(0,14,2,IVORY)

func icon():
	var dim := ink.darkened(0.53)
	match glyph:
		"explore","center":
			draw_arc(Vector2.ZERO,13,0,TAU,34,ink,1.6,true)
			for i in 4:
				var d=Vector2.UP.rotated(i*PI/2)
				draw_line(10*d,18*d,IVORY,1.6,true)
			if glyph == "explore":
				fill([Vector2(-9,12),Vector2(-4,-3),Vector2(9,-12),Vector2(4,3)],dim)
				fill([Vector2(-4,-3),Vector2(9,-12),Vector2(4,3)],IVORY)
			disk(0,0,3,ink)
		"challenge","attack":
			for side in [-1,1]:
				if side == -1 and glyph == "attack":
					continue
				fill([Vector2(-8*side,5),Vector2(8*side,-14),Vector2(15*side,-16),Vector2(13*side,-9),Vector2(-5*side,8)],ink)
				stroke([Vector2(-14*side,15),Vector2(12*side,-13)],IVORY,1.8)
				stroke([Vector2(-13*side,1),Vector2(-2*side,12)],BRASS,3)
		"guard","ward","equip","unequip":
			var shield := [Vector2(0,-16),Vector2(14,-10),Vector2(11,6),Vector2(0,16),Vector2(-11,6),Vector2(-14,-10),Vector2(0,-16)]
			fill(shield,dim)
			stroke(shield,ink,2)
			gem(0,-1,9,IVORY)
		"near","inspect","labels":
			stroke([Vector2(-18,0),Vector2(-10,-7),Vector2(0,-10),Vector2(10,-7),Vector2(18,0),Vector2(9,7),Vector2(0,10),Vector2(-9,7),Vector2(-18,0)],ink)
			disk(0,0,7,ink)
			gem(0,0,6,SHADE)
			for x in [-8,0,8]:
				draw_line(Vector2(x,-11),Vector2(x*1.25,-15),IVORY,1.3,true)
		"ai","talk":
			for x in [-9,9,0]:
				var y := -6 if x == 0 else 0
				var color := IVORY if x == 0 else ink
				disk(x,y-2,5,color)
				fill([Vector2(x-8,y+13),Vector2(x-5,y+5),Vector2(x,y+3),Vector2(x+6,y+5),Vector2(x+8,y+13)],color)
		"volley":
			for x in [-10,0,10]:
				stroke([Vector2(x-4,13),Vector2(x+4,-11)],ink,2)
				fill([Vector2(x+5,-16),Vector2(x-2,-7),Vector2(x+7,-5)],IVORY)
		"potion","mend","draught","renew","antitoxin":
			disk(0,5,11,ink)
			disk(0,4,9,dim)
			stroke([Vector2(-4,-5),Vector2(-4,-14),Vector2(4,-14),Vector2(4,-5)],ink,2)
			draw_line(Vector2(-6,-14),Vector2(6,-14),BRASS,4)
			if glyph == "antitoxin":
				gem(0,5,7,IVORY)
			else:
				draw_line(Vector2(-6,5),Vector2(6,5),IVORY,3)
				draw_line(Vector2(0,-1),Vector2(0,11),IVORY,3)
		"smoke":
			for pos_r in [[Vector2(-8,4),8.0],[Vector2(8,4),8.0],[Vector2(0,-4),10.0],[Vector2(0,6),7.0]]:
				disk(pos_r[0].x,pos_r[0].y,pos_r[1],dim)
				draw_arc(pos_r[0],pos_r[1],0,TAU,18,ink,1.6,true)
			gem(0,-2,4,IVORY)
		"oil":
			fill([Vector2(-12,12),Vector2(6,-12),Vector2(14,-14),Vector2(12,-6),Vector2(-6,14)],ink)
			stroke([Vector2(-10,10),Vector2(11,-11)],IVORY,2.0)
			gem(-10,-8,5,IVORY)
			gem(10,8,4,BRASS)
		"phial":
			disk(0,4,10,dim)
			draw_arc(Vector2(0,4),10,0,TAU,20,ink,2.0,true)
			stroke([Vector2(-4,-6),Vector2(-4,-13),Vector2(4,-13),Vector2(4,-6)],BRASS,2.0)
			for i in 4:
				var d := Vector2.UP.rotated(i*PI/2 + PI/4)
				draw_line(Vector2(0,4)+d*3,Vector2(0,4)+d*12,IVORY,1.8,true)
			gem(0,4,4,IVORY)
		"sneak":
			fill([Vector2(-14,12),Vector2(2,-4),Vector2(14,-14),Vector2(6,2),Vector2(-10,14)],ink)
			stroke([Vector2(-12,12),Vector2(12,-12)],IVORY,1.8)
			draw_arc(Vector2(-4,-4),12,PI*0.7,PI*1.8,14,BRASS,1.8,true)
		"smite","radiance":
			for i in 8:
				var d := Vector2.UP.rotated(i*PI/4)
				draw_line(5*d,(17 if i%2==0 else 11)*d,IVORY if i%2==0 else ink,2.2,true)
			fill([Vector2(-3,14),Vector2(-3,-10),Vector2(0,-16),Vector2(3,-10),Vector2(3,14)],IVORY)
		"firebolt":
			fill([Vector2(-12,12),Vector2(-2,-6),Vector2(14,-14),Vector2(6,2),Vector2(-6,14)],ink)
			gem(4,-4,6,IVORY)
		"entangle":
			for y in [-8,0,8]:
				stroke([Vector2(-14,y+4),Vector2(-4,y-4),Vector2(6,y+4),Vector2(14,y-4)],ink,2.4)
			gem(0,0,5,IVORY)
		"advance","flee":
			for x in [-8,3]:
				stroke([Vector2(x-3,-12),Vector2(x+8,0),Vector2(x-3,12)],ink,4)
		"disengage":
			for x in [8,-3]:
				stroke([Vector2(x+3,-11),Vector2(x-7,0),Vector2(x+3,11)],ink,3.2)
			draw_arc(Vector2(2,0),15,-0.9,0.9,14,IVORY,2,true)
		"shove":
			fill([Vector2(-15,-8),Vector2(-3,-8),Vector2(-3,-14),Vector2(12,0),Vector2(-3,14),Vector2(-3,8),Vector2(-15,8)],ink)
			draw_arc(Vector2(4,0),13,-0.8,0.8,14,IVORY,2.2,true)
		"stabilize":
			draw_arc(Vector2.ZERO,15,0,TAU,28,ink,1.8,true)
			draw_line(Vector2(-10,0),Vector2(10,0),IVORY,4)
			draw_line(Vector2(0,-10),Vector2(0,10),IVORY,4)
		"bless":
			for i in 8:
				var d := Vector2.UP.rotated(i*PI/4)
				draw_line(4*d,(17 if i%2==0 else 11)*d,IVORY if i%2==0 else ink,2.2,true)
			draw_arc(Vector2.ZERO,9,0,TAU,20,BRASS,1.5,true)
		"frostbite":
			for i in 6:
				var d := Vector2.UP.rotated(i*PI/3)
				draw_line(Vector2.ZERO,16*d,ink,2,true)
				draw_line(10*d,14*d+d.orthogonal()*4,IVORY,1.5,true)
				draw_line(10*d,14*d-d.orthogonal()*4,IVORY,1.5,true)
			gem(0,0,4,IVORY)
		"mark":
			draw_arc(Vector2.ZERO,12,0,TAU,24,ink,2,true)
			for i in 4:
				var d := Vector2.UP.rotated(i*PI/2)
				draw_line(7*d,17*d,IVORY,2,true)
			disk(0,0,3,ink)
		"pack","nearby":
			var chest := Rect2(-15,-7,30,20)
			draw_rect(chest,dim)
			draw_rect(chest,ink,false,2)
			stroke([Vector2(-7,-7),Vector2(-5,-13),Vector2(5,-13),Vector2(7,-7)],ink,2)
			draw_line(Vector2(-15,1),Vector2(15,1),ink,2)
			gem(0,3,5,IVORY)
		"rest":
			disk(-2,0,15,ink)
			disk(4,-6,14,SHADE)
			gem(9,-4,6,IVORY)
		"short_rest","light","rally":
			fill([Vector2(-2,16),Vector2(-13,8),Vector2(-10,-7),Vector2(-5,-2),Vector2(3,-17),Vector2(12,2),Vector2(9,12)],ink)
			gem(0,7,9,IVORY)
		"map":
			stroke([Vector2(-16,13),Vector2(-16,-9),Vector2(-5,-14),Vector2(6,-9),Vector2(16,-14),Vector2(16,9),Vector2(5,14),Vector2(-6,9),Vector2(-16,13)],ink)
			for x in [-6,6]:
				draw_line(Vector2(x,-10),Vector2(x,10),IVORY,1.6)
		"link","split":
			draw_arc(Vector2(-7,0),8,0,TAU,18,ink,2.4,true)
			draw_arc(Vector2(7,0),8,0,TAU,18,ink,2.4,true)
			if glyph == "link":
				draw_line(Vector2(-6,0),Vector2(6,0),IVORY,2.6)
			else:
				draw_line(Vector2(-3,-12),Vector2(3,12),IVORY,2.2)
		_:
			for i in 8:
				var d := Vector2.UP.rotated(i*PI/4)
				draw_line(7*d,(13 if i%2 else 18)*d,ink,2,true)
			gem(0,0,8,IVORY)

func _draw():
	var lit := active or (is_hovered() and not disabled)
	ink = Color(TONES.get(glyph,"edc580"))
	var border := BRASS if active else (IVORY if lit else Color("6f5536"))
	var rect := Rect2(Vector2.ZERO,size)
	draw_rect(rect,Color("16110d"))
	draw_rect(rect.grow(-3),ink.darkened(0.74 if lit else 0.86))
	draw_rect(rect.grow(-1),border,false,1.2)
	draw_rect(rect.grow(-3),border.darkened(0.45),false,1)
	for corner in [Vector2(4,4),Vector2(size.x-4,4),Vector2(4,size.y-4),Vector2(size.x-4,size.y-4)]:
		draw_circle(corner,1.4,border)
	var center := Vector2(size.x*0.5,29)
	var font := ThemeDB.fallback_font
	var mode := HORIZONTAL_ALIGNMENT_CENTER
	if member:
		draw_set_transform(center,0,Vector2.ONE*1.04)
		portrait()
		draw_set_transform(Vector2.ZERO)
		draw_rect(Rect2(4,54,size.x-8,5),Color("512d35"))
		draw_rect(Rect2(4,54,(size.x-8)*member.hp/member.max_hp,5),Color("df6263"))
		draw_string(font,Vector2(0,73),"%d/%d"%[member.hp,member.max_hp],mode,size.x,12,Color("ff8f8f") if member.hp <= 0 else IVORY)
		if member.ai:
			gem(size.x-8,9,4,Color("c3acff"))
		var conds: Array = member.get("conditions",[])
		for idx in mini(4, conds.size()):
			var c_tint: Color = {"Blessed":Color("fde68a"),"Warded":Color("a7bfff"),"Poisoned":Color("86efac"),"Prone":Color("f2a359"),"Frightened":Color("e879f9"),"Disengaged":Color("7dd3c8"),"Stabilized":Color("93c5fd"),"Sharpened":Color("f5b954")}.get(conds[idx],BRASS)
			disk(9 + idx*9, 9, 3.2, c_tint)
	else:
		for i in 5:
			draw_circle(center,25-i*4,Color(ink,0.045))
		draw_set_transform(center)
		icon()
		draw_set_transform(Vector2.ZERO)
		draw_string(font,Vector2(5,14),hotkey,HORIZONTAL_ALIGNMENT_LEFT,18,11,BRASS)
		var n := 12
		while n > 10 and font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,n).x > size.x-4:
			n -= 1
		draw_string(font,Vector2(2,size.y-8),caption,mode,size.x-4,n,IVORY)
	if disabled:
		draw_rect(rect,Color("12141a90"))
