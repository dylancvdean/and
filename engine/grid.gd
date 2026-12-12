extends RefCounted

const SIZE = 8

static func cell(value) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and value >= 0 and value < SIZE * SIZE and value == int(value)

static func point(index: int) -> Vector2i:
	return Vector2i(index % SIZE, index / SIZE)

static func route(start: int, end: int, blocked: Array) -> Array:
	if not cell(start) or not cell(end) or end in blocked or start in blocked:
		return []
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(0, 0, SIZE, SIZE)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	grid.update()
	for tile in blocked:
		grid.set_point_solid(point(tile))
	var result := []
	for p in grid.get_id_path(point(start), point(end)):
		result.append(p.x + p.y * SIZE)
	return result
