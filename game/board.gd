extends "res://engine/grid.gd"

# Each run is [row, first column, last column], inclusive. Order is part of
# the save format. Every new geometry starts with the full legacy shoreline.
const BANKS = [[-1,1,4], [0,-1,-1], [1,-3,-1], [2,-3,-1], [3,-3,-1],
	[4,-2,-1], [5,-2,-1], [6,-1,-1], [8,0,3], [8,6,8],
	[7,8,9], [6,8,10], [5,8,10], [4,8,10], [3,8,8], [2,8,9], [1,8,9], [0,8,9]]

# A forked northern shelf, western loop around a basin, and small southern islets.
const FORKS = [
	[-2,1,4],[-3,0,5],[-4,-2,1],[-4,4,6],[-5,-5,0],[-5,5,8],
	[-6,-6,0],[-6,5,11],[-7,-6,-2],[-7,6,12],[-8,-5,-2],[-8,9,12],[-9,10,11],
	[1,-9,-4],[0,-10,-7],[-1,-11,-7],[-2,-11,-8],[-3,-10,-9],
	[2,-10,-9],[3,-11,-10],[4,-11,-9],[5,-11,-7],[6,-10,-3],[7,-9,-4],[8,-8,-6],
	[5,-4,-3],[4,-4,-3],[3,-4,-4],
	[2,10,13],[1,13,16],[0,13,17],[-1,14,17],[-2,14,16],
	[3,13,14],[4,14,17],[5,14,18],[6,15,18],[7,15,17],[8,16,16],
	[9,1,2],[10,1,4],[11,0,5],[12,0,4],[13,2,3],
	[9,7,7],[10,7,7],[11,7,10],[12,7,12],[13,8,13],[14,9,12],[15,10,12]
]
# Long broken terraces with two passes to the north and a hooked southern arm.
const TERRACES = [
	[-1,-4,0],[-1,8,10],[-2,-6,-3],[-2,8,11],[-3,-8,-4],[-3,9,12],
	[-4,-8,-5],[-4,10,14],[-5,-9,-6],[-5,11,14],[-6,-7,-4],[-6,8,13],
	[-7,-6,10],[-8,-2,7],[-9,1,5],[-6,1,4],[-5,2,3],
	[4,-8,-3],[3,-10,-7],[2,-11,-8],[1,-11,-9],[0,-11,-10],[5,-9,-8],
	[6,-10,-8],[7,-11,-7],[8,-10,-6],[9,-9,-5],[10,-7,-4],[11,-4,-2],
	[12,-3,8],[13,0,6],[14,2,5],[11,1,3],[10,1,3],[9,1,2],
	[11,8,12],[10,11,13],[9,12,14],[8,13,15],[7,14,16],[6,14,17],
	[5,13,18],[4,13,18],[3,14,17],[2,15,17],[1,16,16],[5,11,12]
]
# A chain of small islands with single-hex bridges and a long eastern spur.
const ISLES = [
	[-2,3,3],[-3,2,4],[-4,1,5],[-5,1,4],[-6,2,3],
	[-4,-3,0],[-5,-5,-3],[-6,-7,-2],[-7,-7,-3],[-8,-6,-4],
	[-4,6,9],[-5,8,11],[-6,8,12],[-7,9,12],[-8,10,11],
	[3,-7,-4],[2,-10,-6],[1,-11,-7],[0,-11,-7],[-1,-10,-8],
	[4,-8,-7],[5,-9,-8],[6,-10,-7],[7,-11,-6],[8,-11,-6],[9,-10,-8],
	[8,-5,-1],[9,-2,0],[10,-3,1],[11,-4,1],[12,-4,0],[13,-3,-2],
	[9,7,7],[10,7,7],[11,6,9],[12,5,10],[13,5,10],[14,6,8],
	[12,1,4],[13,1,3],[14,0,3],[15,0,2],[16,1,2],
	[5,11,14],[4,14,17],[3,13,18],[2,14,18],[1,14,16],
	[0,14,14],[-1,13,16],[-2,12,17],[-3,12,16],[-4,13,15],
	[6,14,14],[7,14,15],[8,13,16],[9,13,17],[10,14,17],[11,15,16]
]
# Compact architectural hall with north hearth recess, west bar alcove, and south cellar landing (~148 hexes).
const HALL = [
	[-2,1,4],[-1,-1,0],[-1,5,7],
	[0,-2,-2],[0,10,10],[1,10,10],[2,10,10],[3,9,10],
	[6,-2,-2],[7,-1,-1],[7,10,10],
	[8,-1,-1],[8,4,5],[9,0,7]
]
# Multi-room dungeon/crypt/forge wing: north sanctum, east vault, west ossuary, south crypt (~192 hexes).
const CHAMBERS = [
	[-2,2,3],[-3,0,5],[-4,0,5],[-5,1,4],
	[2,-5,-4],[3,-7,-4],[4,-7,-3],[5,-7,-3],[6,-6,-2],
	[3,9,10],[2,10,13],[3,11,14],[4,11,14],[5,11,14],[6,11,13],
	[8,4,5],[9,2,5],[10,1,6],[11,2,5]
]
# Broad octagonal courtyard / town square / harbor plaza (~206 hexes).
const COURTYARD = [
	[-2,-1,6],[-3,0,5],[-1,-2,0],[-1,5,8],
	[0,-3,-2],[0,10,11],[1,-4,-4],[1,10,12],[2,-4,-4],[2,10,12],
	[3,-4,-4],[3,9,12],[4,-4,-3],[4,11,12],[5,-4,-3],[5,11,12],
	[6,-3,-2],[6,11,11],[7,-2,-1],[7,10,11],
	[8,-1,-1],[8,4,5],[9,-1,8],[10,0,7]
]
# Elongated winding mountain pass / gorge / bridge corridor (~212 hexes).
const PASSAGE = [
	[-2,1,4],[-1,5,7],[8,4,5],
	[2,-7,-4],[3,-9,-4],[4,-10,-3],[5,-10,-3],[6,-9,-2],[7,-7,-1],
	[1,10,12],[2,10,14],[3,9,15],[4,11,16],[5,11,16],[6,11,15],[7,10,13]
]
const SHAPE_COUNT = 7
static var waterfront = null
static var shapes := []

static func _static_init():
	waterfront = new(SIZE,SIZE,BANKS)
	shapes = [
		new(SIZE,SIZE,BANKS + FORKS),
		new(SIZE,SIZE,BANKS + TERRACES),
		new(SIZE,SIZE,BANKS + ISLES),
		new(SIZE,SIZE,BANKS + HALL),
		new(SIZE,SIZE,BANKS + CHAMBERS),
		new(SIZE,SIZE,BANKS + COURTYARD),
		new(SIZE,SIZE,BANKS + PASSAGE)
	]

static func geometry(scene: Dictionary):
	if scene.has("shape") and cell(scene.shape,SHAPE_COUNT + 1) and scene.shape >= 1:
		return shapes[int(scene.shape)-1]
	if scene.has("shore"):
		return waterfront
	if not standard:
		standard = new()
	return standard

static func count(scene: Dictionary) -> int:
	return geometry(scene).points.size()

static func point(index: int, scene := {}) -> Vector2i:
	return (waterfront if scene.is_empty() else geometry(scene)).points[index]

static func find(scene: Dictionary, coordinate: Vector2i) -> int:
	return geometry(scene).points.find(coordinate)

static func perimeter_tile(scene: Dictionary, side: String) -> int:
	var geo = geometry(scene)
	var best := -1
	var best_primary := 0
	var best_center := 9999
	for id in geo.points.size():
		if id == 56:
			continue
		var p: Vector2i = geo.points[id]
		var primary := 0
		var center := 0
		match side:
			"north":
				primary = -p.y
				center = absi(p.x - 3)
			"south":
				primary = p.y
				center = absi(p.x - 3)
			"west":
				primary = -p.x
				center = absi(p.y - 4)
			"east":
				primary = p.x
				center = absi(p.y - 4)
			_:
				continue
		if best == -1 or primary > best_primary or (primary == best_primary and center < best_center):
			best = id
			best_primary = primary
			best_center = center
	return best

static func perimeter_tiles(scene: Dictionary) -> Array:
	var out := []
	for side in ["north", "south", "west", "east"]:
		var t := perimeter_tile(scene, side)
		if t >= 0 and t not in out:
			out.append(t)
	return out

static func neighbors(scene: Dictionary, tile: int) -> Array:
	var geo = geometry(scene)
	return geo.edges[tile] if cell(tile, geo.points.size()) else []

static func path(scene: Dictionary, start: int, end: int, extra := []) -> Array:
	return geometry(scene).shortest(start,end,scene.rocks + extra,scene.get("rooms",[]),_terrain_cost(scene))

static func safe_path(scene: Dictionary, start: int, end: int) -> Array:
	return geometry(scene).shortest(start,end,scene.rocks,scene.get("rooms",[]),
		func(a,b): return step_cost(scene,a,b) if fall_dice(scene,a,b) == 0 else -1)

static func distances(scene: Dictionary, start: int, extra := [], budget := -1) -> Dictionary:
	return geometry(scene).flood(start,scene.rocks + extra,scene.get("rooms",[]),budget,-1,{},_terrain_cost(scene))

const EDGE_KINDS = ["climb", "stairs", "ledge"]
const FEET_PER_HEX = 5
const HIGH_GROUND_BONUS = 2

static func terrain_valid(scene: Dictionary) -> bool:
	var limit := count(scene)
	if scene.has("elevation"):
		var levels = scene.elevation
		if not levels is Array or levels.size() != limit or not levels.all(func(n): return cell(n, 61)):
			return false
	var features = scene.get("edges", [])
	if not features is Array:
		return false
	var used := {}
	for edge in features:
		if not edge is Array or edge.size() != 3 or not cell(edge[0],limit) or not cell(edge[1],limit) or edge[2] not in EDGE_KINDS:
			return false
		var a := int(edge[0])
		var b := int(edge[1])
		if b not in neighbors(scene,a) or elevation(scene,a) == elevation(scene,b):
			return false
		var key := Vector2i(mini(a,b),maxi(a,b))
		if key in used:
			return false
		used[key] = true
	return true

static func elevation(scene: Dictionary, tile: int) -> int:
	return int(scene.elevation[tile]) if scene.has("elevation") else 0

static func edge_kind(scene: Dictionary, a: int, b: int) -> String:
	for edge in scene.get("edges", []):
		if (edge[0] == a and edge[1] == b) or (edge[1] == a and edge[0] == b):
			return edge[2]
	return ""

static func _terrain_cost(scene: Dictionary) -> Callable:
	return func(a,b): return step_cost(scene,a,b) if scene.has("elevation") else 1

static func step_cost(scene: Dictionary, a: int, b: int) -> int:
	var rise := elevation(scene,b) - elevation(scene,a)
	var kind := edge_kind(scene,a,b)
	if kind == "stairs":
		return 1
	if kind == "climb":
		return 1 + ceili(absi(rise) / float(FEET_PER_HEX))
	if rise > FEET_PER_HEX or (rise > 0 and kind == "ledge"):
		return -1
	return 1

static func path_cost(scene: Dictionary, route: Array) -> int:
	var total := 0
	for i in range(1,route.size()):
		total += step_cost(scene,route[i-1],route[i])
	return total

static func fall_dice(scene: Dictionary, a: int, b: int, jumping := false) -> int:
	if not jumping and edge_kind(scene,a,b) in ["stairs","climb"]:
		return 0
	return clampi((elevation(scene,a) - elevation(scene,b)) / 10,0,20)

static func occupiable(scene: Dictionary, tile) -> bool:
	return cell(tile,count(scene)) and tile not in scene.rocks

static func _cube(p: Vector2i) -> Vector3:
	var q := p.x - (p.y - (p.y & 1)) / 2
	return Vector3(q,-q-p.y,p.y)

static func _uncube(p: Vector3) -> Vector2i:
	var r := p.round()
	var e := (r-p).abs()
	if e.x >= e.y and e.x >= e.z:
		r.x = -r.y-r.z
	elif e.y >= e.z:
		r.y = -r.x-r.z
	else:
		r.z = -r.x-r.y
	var y := int(r.z)
	return Vector2i(int(r.x) + (y - (y & 1)) / 2,y)

static func hex_distance(scene: Dictionary, a: int, b: int) -> int:
	var delta := (_cube(point(a,scene)) - _cube(point(b,scene))).abs()
	return int(maxf(delta.x,maxf(delta.y,delta.z)))

static func melee_reach(scene: Dictionary, a: int, b: int) -> bool:
	if b not in neighbors(scene,a) or absi(elevation(scene,a)-elevation(scene,b)) > FEET_PER_HEX:
		return false
	return step_cost(scene,a,b) >= 0 and step_cost(scene,b,a) >= 0 and _clear_ray(scene,a,b,5.0)

static func _clear_ray(scene: Dictionary, a: int, b: int, eye: float, arc := 0.0, target_eye := -1.0) -> bool:
	var start := _cube(point(a,scene))
	var end := _cube(point(b,scene))
	var samples := hex_distance(scene,a,b) * 4
	var rooms: Array = scene.get("rooms",[])
	var geo = geometry(scene)
	var previous := a
	for i in range(1,samples+1):
		var t := float(i) / samples
		var tile := find(scene,_uncube(start.lerp(end,t)))
		if tile < 0:
			if rooms:
				return false
			continue
		if not geo.allows_room_edge(previous,tile,rooms):
			return false
		previous = tile
		if tile == a or tile == b:
			continue
		var top := elevation(scene,tile) + (FEET_PER_HEX if tile in scene.rocks else 0)
		var height := lerpf(elevation(scene,a)+eye,elevation(scene,b)+(eye if target_eye < 0 else target_eye),t) + 4.0 * arc * t * (1.0-t)
		if top > height or (tile in scene.rocks and is_equal_approx(top,height)):
			return false
	return true

static func line_of_sight(scene: Dictionary, a: int, b: int) -> bool:
	return occupiable(scene,a) and occupiable(scene,b) and _clear_ray(scene,a,b,5.0)

static func cover(scene: Dictionary, a: int, b: int) -> int:
	if not line_of_sight(scene,a,b):
		return -1
	if not _clear_ray(scene,a,b,5.0,0.0,3.0):
		return 5
	return 0 if _clear_ray(scene,a,b,5.0,0.0,1.0) else 2

static func high_ground(scene: Dictionary, a: int, b: int) -> int:
	return HIGH_GROUND_BONUS if elevation(scene,a)-elevation(scene,b) >= FEET_PER_HEX else 0

static func jump_plan(scene: Dictionary, a: int, b: int, strength: int, budget: int, blocked: Array, running := false) -> Dictionary:
	if a == b or not occupiable(scene,b) or b in blocked:
		return {}
	var gap := hex_distance(scene,a,b)
	var rise := maxi(0,elevation(scene,b) - elevation(scene,a))
	var long_feet := strength if running else strength / 2
	var high_feet := maxi(0,3 + floori((strength-10)/2.0))
	if not running:
		high_feet /= 2
	var distance := gap * FEET_PER_HEX
	var over := maxi(distance-long_feet,rise-high_feet)
	var cost := maxi(gap,ceili(rise/float(FEET_PER_HEX)))
	if over > FEET_PER_HEX or cost > budget and budget >= 0:
		return {}
	if not _clear_ray(scene,a,b,0.0,maxf(4.0,high_feet + float(maxi(0,over)))):
		return {}
	return {"cost":cost,"dc":10 + over if over > 0 else 0}
