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
		assert(not ids.has(points[id]), "Overlapping geometry at " + str(points[id]))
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

func shortest(start: int, end: int, blocked: Array, rooms := [], cost := Callable()) -> Array:
	if not cell(end,points.size()):
		return []
	var previous := {}
	flood(start,blocked,rooms,-1,end,previous,cost)
	if end not in previous:
		return []
	var result := [end]
	while end != start:
		end = previous[end]
		result.push_front(end)
	return result

func allows_room_edge(a: int, b: int, rooms: Array) -> bool:
	# XML v1 links are cardinal. Extra hex edges may not bypass a doorway.
	return rooms.is_empty() or rooms[a] == rooms[b] or points[a].x == points[b].x or points[a].y == points[b].y

# A single bounded traversal supplies all legal distances for movement
# previews. When a destination is provided, also retain predecessors.
func flood(start: int, blocked: Array, rooms := [], budget := -1, end := -1, previous := {}, cost := Callable()) -> Dictionary:
	var limit := points.size()
	if not cell(start,limit) or (rooms and rooms.size() != limit):
		return {}
	var walls := {}
	for tile in blocked:
		if not cell(tile,limit):
			return {}
		walls[int(tile)] = true
	if start in walls or end in walls:
		return {}
	var steps := {start:0}
	previous[start] = start
	var buckets := [[start]]
	var depth := 0
	while depth < buckets.size():
		if buckets[depth].is_empty():
			depth += 1
			continue
		var here: int = buckets[depth].pop_front()
		if steps[here] != depth:
			continue
		if here == end:
			break
		if budget >= 0 and steps[here] >= budget:
			continue
		for neighbor in edges[here]:
			if neighbor in walls:
				continue
			if not allows_room_edge(here,neighbor,rooms):
				continue
			var weight: int = cost.call(here,neighbor) if cost.is_valid() else 1
			var total := depth + weight
			if weight < 1 or (budget >= 0 and total > budget) or total >= steps.get(neighbor, 2147483647):
				continue
			previous[neighbor] = here
			steps[neighbor] = total
			while buckets.size() <= total:
				buckets.append([])
			buckets[total].append(neighbor)
	return steps
