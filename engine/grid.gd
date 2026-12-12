extends RefCounted

# Odd rows shift half a hex east. IDs 0–63 stay stable for authored rooms.
const SIZE = 8
const CORE = SIZE * SIZE
var points: Array[Vector2i] = []
var edges: Array = []

func _init(width := SIZE, height := SIZE, spans := []):
	for id in width * height:
		points.append(Vector2i(id % width,id / width))
	for span in spans:
		for x in range(span[1],span[2]+1):
			points.append(Vector2i(x,span[0]))
	var ids := {}
	for id in points.size():
		ids[points[id]] = id
	for p in points:
		var row := p.y & 1
		var adjacent := []
		for step in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i(row-1,-1),Vector2i(row,-1),Vector2i(row-1,1),Vector2i(row,1)]:
			var id: int = ids.get(p+step,-1)
			if id >= 0:
				adjacent.append(id)
		edges.append(adjacent)

static func cell(value, limit := CORE) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and value >= 0 and value < limit and value == int(value)

static var standard

static func route(start: int, end: int, blocked: Array) -> Array:
	if not standard:
		standard = new()
	return standard.shortest(start,end,blocked)

# Breadth-first search gives equal cost to each of the six directions.
func shortest(start: int, end: int, blocked: Array, rooms := []) -> Array:
	var limit := points.size()
	if rooms and rooms.size() != limit:
		return []
	if not cell(start,limit) or not cell(end,limit) or end in blocked or start in blocked:
		return []
	var walls := {}
	for tile in blocked:
		walls[int(tile)] = true
	var previous := {start:start}
	var queue := [start]
	var cursor := 0
	while cursor < queue.size():
		var here: int = queue[cursor]
		cursor += 1
		if here == end:
			var result := [end]
			while here != start:
				here = previous[here]
				result.push_front(here)
			return result
		for neighbor in edges[here]:
			if neighbor >= limit or neighbor in previous or neighbor in walls:
				continue
			# XML v1 links are cardinal. Extra hex edges may not bypass a doorway.
			if rooms and rooms[here] != rooms[neighbor] and points[here].x != points[neighbor].x and points[here].y != points[neighbor].y:
				continue
			previous[neighbor] = here
			queue.append(neighbor)
	return []
