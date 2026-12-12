extends "res://engine/grid.gd"

# Additional spans are [row, first column, last column], inclusive.
const BANKS = [[-1,1,4], [0,-1,-1], [1,-3,-1], [2,-3,-1], [3,-3,-1],
	[4,-2,-1], [5,-2,-1], [6,-1,-1], [8,0,3], [8,6,8],
	[7,8,9], [6,8,10], [5,8,10], [4,8,10], [3,8,8], [2,8,9], [1,8,9], [0,8,9]]
static var waterfront = null

static func _static_init():
	waterfront = new(SIZE,SIZE,BANKS)

static func count(scene: Dictionary) -> int:
	return waterfront.points.size() if scene.has("shore") else CORE

static func point(index: int) -> Vector2i:
	return waterfront.points[index]

static func path(scene: Dictionary, start: int, end: int, extra := []) -> Array:
	if scene.has("shore"):
		return waterfront.shortest(start,end,scene.rocks + extra)
	if not standard:
		standard = new()
	return standard.shortest(start,end,scene.rocks + extra,scene.get("rooms",[]))
