extends RefCounted

const Board = preload("res://game/board.gd")

# Declarative content v1. No scripts, external entities or resource evaluation.
const FIELDS = {
	"pack":["version","name","intro","width","height","spawn"],
	"asset":["id","src"], "class":["id","extends","asset"],
	"room":["id","x","y","width","height"], "wall":["at"],
	"elevation":["at","feet"], "edge":["from","to","kind"],
	"door":["id","at","room"], "link":["from","to"],
	"entity":["id","class","role","at","asset"],
	"property":["id","value"], "interaction":["id","text","property","requires","set"]
}
const NUMBERS = ["version","width","height","spawn","x","y","at","feet"]

static func _id(value) -> bool:
	return value is String and value.length() <= 48 and value.is_valid_ascii_identifier()

static func _text(value, limit: int) -> bool:
	return value is String and value.length() <= limit and not value.strip_edges().is_empty()

static func _number(value, minimum: int, limit: int) -> bool:
	return typeof(value) in [TYPE_INT,TYPE_FLOAT] and value >= minimum and value < limit and int(value) == value

static func _xml_escape(text: String) -> String:
	return text.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace("\"", "&quot;")

static func export_xml(snapshot: Dictionary) -> String:
	var scene: Dictionary = snapshot.get("scene", {})
	var world: Dictionary = snapshot.get("world", {})
	var bp: Dictionary = world.get("blueprint", {})
	var lines := PackedStringArray()
	lines.append("<?xml version=\"1.0\" encoding=\"UTF-8\"?>")
	lines.append("<pack version=\"1\" name=\"%s\" shape=\"%d\" archetype=\"%s\" indoors=\"%s\" floor=\"%s\" lighting=\"%s\" furniture=\"%s\" layout=\"%s\" scale=\"%s\">" % [
		_xml_escape(str(scene.get("name", "Area"))),
		int(scene.get("shape", 0)),
		_xml_escape(str(bp.get("archetype", "wilds"))),
		"true" if bp.get("indoors", false) else "false",
		_xml_escape(str(bp.get("floor", "moss"))),
		_xml_escape(str(bp.get("lighting", "torch"))),
		_xml_escape(str(bp.get("furniture", "boulders"))),
		_xml_escape(str(bp.get("layout", "forks"))),
		_xml_escape(str(bp.get("scale", "medium")))
	])
	var premise := str(world.get("premise", ""))
	if premise:
		lines.append("  <premise>%s</premise>" % _xml_escape(premise))
	var rocks: Array = scene.get("rocks", [])
	var rock_strs := PackedStringArray()
	for r in rocks:
		rock_strs.append(str(int(r)))
	lines.append("  <obstacles tiles=\"%s\"/>" % ",".join(rock_strs))
	var elevation: Array = scene.get("elevation",[])
	for tile in elevation.size():
		if elevation[tile]:
			lines.append("  <elevation at=\"%d\" feet=\"%d\"/>" % [tile,elevation[tile]])
	for edge in scene.get("edges",[]):
		lines.append("  <edge from=\"%d\" to=\"%d\" kind=\"%s\"/>" % [edge[0],edge[1],edge[2]])
	lines.append("  <exits>")
	var exits: Dictionary = world.get("exits", {})
	var dests: Dictionary = world.get("destinations", {})
	for key in exits:
		lines.append("    <exit id=\"%s\" label=\"%s\" at=\"%d\"/>" % [
			_xml_escape(str(key)), _xml_escape(str(dests.get(key, key))), int(exits[key])])
	lines.append("  </exits>")
	lines.append("  <residents>")
	for npc in snapshot.get("npcs", []):
		lines.append("    <npc id=\"%s\" name=\"%s\" role=\"%s\" at=\"%d\"/>" % [
			_xml_escape(str(npc.get("id", ""))), _xml_escape(str(npc.get("name", ""))),
			_xml_escape(str(npc.get("role", ""))), int(npc.get("at", 0))])
	lines.append("  </residents>")
	lines.append("  <entities>")
	for prop in snapshot.get("props", []):
		lines.append("    <entity id=\"%s\" kind=\"%s\" label=\"%s\" at=\"%d\" used=\"%s\"/>" % [
			_xml_escape(str(prop.get("id", ""))), _xml_escape(str(prop.get("kind", "prop"))),
			_xml_escape(str(prop.get("label", ""))), int(prop.get("at", 0)),
			"true" if prop.get("lit", false) else "false"])
	lines.append("  </entities>")
	lines.append("</pack>")
	return "\n".join(lines)

static func validate_xml_string(xml_text: String) -> Dictionary:
	var parser := XMLParser.new()
	var err := parser.open_buffer(xml_text.to_utf8_buffer())
	if err != OK:
		return {"ok": false, "summary": "Could not open XML buffer."}
	var stack := []
	var entities := 0
	var exits := 0
	var root_ok := false
	while parser.read() == OK:
		var kind := parser.get_node_type()
		if kind == XMLParser.NODE_ELEMENT:
			var tag := parser.get_node_name()
			if tag == "pack":
				root_ok = true
			elif tag == "entity":
				entities += 1
			elif tag == "exit":
				exits += 1
			if not parser.is_empty():
				stack.append(tag)
		elif kind == XMLParser.NODE_ELEMENT_END:
			var tag := parser.get_node_name()
			if stack.is_empty() or stack.back() != tag:
				return {"ok": false, "summary": "Mismatched closing tag </%s>." % tag}
			stack.pop_back()
	if not root_ok or not stack.is_empty():
		return {"ok": false, "summary": "Incomplete XML structure (missing <pack> or unclosed tags)."}
	return {"ok": true, "summary": "Valid XML pack (%d exits, %d entities)." % [exits, entities]}

static func load_pack(path: String) -> Dictionary:
	var file := FileAccess.open(path,FileAccess.READ)
	if not file or file.get_length() > 262144:
		return {}
	var bytes := file.get_buffer(file.get_length())
	return parse(bytes)

static func parse(bytes: PackedByteArray) -> Dictionary:
	if bytes.is_empty() or bytes.size() > 262144 or 0 in bytes:
		return {}
	var reader := XMLParser.new()
	if reader.open_buffer(bytes) != OK:
		return {}
	var pack := {}
	var stack := []
	var current := {}
	var heights := {}
	var terrain_edges := []
	var err := reader.read()
	while err == OK:
		match reader.get_node_type():
			XMLParser.NODE_ELEMENT:
				var tag := reader.get_node_name()
				if tag not in FIELDS:
					return {}
				var a := {}
				for i in reader.get_attribute_count():
					var key := reader.get_attribute_name(i)
					var value := reader.get_attribute_value(i)
					if key not in FIELDS[tag] or key in a or not _text(value,1200):
						return {}
					if key in NUMBERS or (tag == "edge" and key in ["from","to"]):
						if not value.is_valid_int() or value.length() > 5:
							return {}
						a[key] = int(value)
					else:
						a[key] = value
				if tag == "pack":
					if pack or not a.has_all(FIELDS.pack) or a.version != 1:
						return {}
					pack = {"version":1, "intro":a.intro, "width":a.width, "height":a.height,
						"spawn":a.spawn, "scene":{"name":a.name,"rocks":[]}, "assets":{},
						"classes":{}, "entities":{}, "rooms":{}, "walls":[], "doors":{}, "links":[]}
				elif tag in ["property","interaction"]:
					if stack.size() != 2 or stack.back() not in ["class","entity"] or not _id(a.get("id")):
						return {}
					if tag == "property":
						if not "value" in a or a.id in current.properties:
							return {}
						current.properties[a.id] = a.value
					else:
						if stack.back() != "class" or a.id in current.interactions:
							return {}
						var op: String = a.id
						a.erase("id")
						current.interactions[op] = a
				else:
					if stack != ["pack"]:
						return {}
					if tag in ["elevation","edge"]:
						if not reader.is_empty() or not a.has_all(FIELDS[tag]):
							return {}
						if tag == "elevation":
							if a.at in heights or not Board.cell(a.at) or not Board.cell(a.feet,61):
								return {}
							heights[a.at] = a.feet
						else:
							terrain_edges.append([a.from,a.to,a.kind])
					elif tag in ["wall","link"]:
						if not a.has_all(FIELDS[tag]):
							return {}
						if tag == "wall":
							pack.walls.append(a.at)
						else:
							pack.links.append(a)
					else:
						var key: String = {"class":"classes","entity":"entities"}.get(tag,tag+"s")
						if not _id(a.get("id")) or a.id in pack[key]:
							return {}
						var id: String = a.id
						a.erase("id")
						if tag == "asset":
							if not "src" in a:
								return {}
							pack.assets[id] = a.src
						else:
							if tag in ["class","entity"]:
								a.properties = {}
								a.interactions = {}
								current = a
							pack[key][id] = a
				if not reader.is_empty():
					stack.append(tag)
			XMLParser.NODE_ELEMENT_END:
				if stack.is_empty() or stack.pop_back() != reader.get_node_name():
					return {}
			XMLParser.NODE_TEXT:
				if not reader.get_node_data().strip_edges().is_empty():
					return {}
			XMLParser.NODE_COMMENT:
				pass
			XMLParser.NODE_UNKNOWN:
				if pack or not reader.get_node_name().begins_with("?xml "):
					return {}
			_:
				return {}
		err = reader.read()
	if err != ERR_FILE_EOF or stack or pack.is_empty():
		return {}
	pack.scene.rocks = pack.walls.duplicate()
	if heights or terrain_edges:
		pack.scene.elevation = []
		pack.scene.elevation.resize(Board.CORE)
		pack.scene.elevation.fill(0)
		for tile in heights:
			pack.scene.elevation[tile] = heights[tile]
		pack.scene.edges = terrain_edges
	var classes := _resolve_classes(pack.classes,pack.assets)
	for entity in pack.entities.values():
		if not entity.get("class") in classes or not _id(entity.get("role")) or not "at" in entity:
			return {}
		var base: Dictionary = classes[entity["class"]]
		if entity.role in pack.scene:
			return {}
		pack.scene[entity.role] = entity.at
		if not _properties(entity.properties,base.properties):
			return {}
		entity.properties.merge(base.properties)
		entity.interactions = base.interactions.duplicate(true)
		entity.asset = entity.get("asset",base.asset)
	return pack if valid(pack) else {}

static func _properties(values, allowed = null) -> bool:
	if not values is Dictionary:
		return false
	for key in values:
		if not _id(key) or not _text(values[key],256) or (allowed != null and key not in allowed):
			return false
	return true

static func _interactions(actions, properties: Dictionary) -> bool:
	if not actions is Dictionary:
		return false
	for key in actions:
		var op = actions[key]
		if not _id(key) or not op is Dictionary or not _text(op.get("text"),600):
			return false
		if op.size() == 1:
			continue
		if op.size() != 4 or op.get("property") not in properties or not _text(op.get("requires"),256) or not _text(op.get("set"),256):
			return false
	return true

# Resolve parents before children regardless of declaration order. No progress
# means either an unknown parent or a cycle.
static func _resolve_classes(raw: Dictionary, assets: Dictionary) -> Dictionary:
	var resolved := {}
	if raw.size() > 128:
		return {}
	while resolved.size() < raw.size():
		var previous := resolved.size()
		for id in raw:
			if id in resolved:
				continue
			var cls = raw[id]
			if not _id(id) or not cls is Dictionary or not _properties(cls.get("properties")):
				return {}
			if "asset" in cls and cls.asset not in assets:
				return {}
			var base := {"asset":"", "properties":{}, "interactions":{}}
			if "extends" in cls:
				if cls["extends"] not in resolved:
					continue
				base = resolved[cls["extends"]].duplicate(true)
			base.asset = cls.get("asset",base.asset)
			base.properties.merge(cls.properties,true)
			if not _interactions(cls.get("interactions"),base.properties):
				return {}
			base.interactions.merge(cls.interactions,true)
			resolved[id] = base
		if resolved.size() == previous:
			return {}
	return resolved

static func _rooms(pack: Dictionary) -> Dictionary:
	var cells := {}
	for id in pack.rooms:
		var room = pack.rooms[id]
		if not _id(id) or not room is Dictionary:
			return {}
		if not _number(room.get("x"),0,pack.width) or not _number(room.get("y"),0,pack.height):
			return {}
		if not _number(room.get("width"),1,pack.width - room.x + 1) or not _number(room.get("height"),1,pack.height - room.y + 1):
			return {}
		for y in range(room.y,room.y + room.height):
			for x in range(room.x,room.x + room.width):
				var tile := int(y*pack.width+x)
				if tile in cells:
					return {}
				cells[tile] = id
	return cells

static func _accessible(pack: Dictionary) -> Dictionary:
	var size := int(pack.width * pack.height)
	var rooms := _rooms(pack)
	if rooms.size() != size:
		return {}
	var blocked := {}
	for cell in pack.walls:
		if not _number(cell,0,size) or int(cell) in blocked or cell == pack.spawn:
			return {}
		blocked[int(cell)] = true
	var doors := {}
	for key in pack.doors:
		var door = pack.doors[key]
		if not _id(key) or not door is Dictionary or not _number(door.get("at"),0,size):
			return {}
		var tile := int(door.at)
		if tile in blocked or tile in doors or rooms[tile] != door.get("room"):
			return {}
		doors[tile] = key
	var pairs := {}
	for link in pack.links:
		if not link is Dictionary or link.get("from") not in pack.doors or link.get("to") not in pack.doors:
			return {}
		var start := int(pack.doors[link.from].at)
		var end := int(pack.doors[link.to].at)
		if start in pairs or end in pairs or rooms[start] == rooms[end]:
			return {}
		var delta := absi(start-end)
		if delta != pack.width and (delta != 1 or int(start/pack.width) != int(end/pack.width)):
			return {}
		pairs[start] = end
		pairs[end] = start
	if pairs.size() != doors.size():
		return {}
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(0,0,pack.width,pack.height)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grid.update()
	var width := int(pack.width)
	for tile in rooms:
		if tile in blocked:
			grid.set_point_solid(Vector2i(tile%width,tile/width))
			continue
		# Ordinary movement must never bypass an authored doorway.
		for neighbor in [tile+width,tile+1]:
			if neighbor >= size or neighbor in blocked or (neighbor == tile+1 and neighbor%width == 0):
				continue
			if rooms[tile] != rooms[neighbor] and pairs.get(tile) != neighbor:
				return {}
	var start := Vector2i(int(pack.spawn)%width,int(pack.spawn)/width)
	for tile in doors:
		if grid.get_id_path(start,Vector2i(tile%width,tile/width)).is_empty():
			return {}
	var occupied := doors.duplicate()
	for entity in pack.entities.values():
		if not entity is Dictionary or not _number(entity.get("at"),0,size):
			return {}
		var tile := int(entity.at)
		if tile == pack.spawn or tile in occupied or tile in blocked or grid.get_id_path(start,Vector2i(tile%width,tile/width)).is_empty():
			return {}
		occupied[tile] = true
	return rooms

static func terrain(scene: Dictionary) -> Dictionary:
	var fields := {}
	for key in ["elevation","edges"]:
		if scene.has(key) and not Board.cell(scene[key],4225):
			fields[key] = scene[key]
	return fields

static func valid(pack) -> bool:
	if not pack is Dictionary or pack.get("version") != 1 or not _text(pack.get("intro"),1200):
		return false
	if not _number(pack.get("width"),2,65) or not _number(pack.get("height"),2,65) or not _number(pack.get("spawn"),0,pack.width*pack.height):
		return false
	for key in ["classes","entities","scene","assets","rooms","doors"]:
		if not pack.get(key) is Dictionary:
			return false
	if not pack.get("walls") is Array or not pack.get("links") is Array or not _text(pack.scene.get("name"),48):
		return false
	var relief := terrain(pack.scene)
	if pack.scene.get("rocks") != pack.walls or pack.entities.is_empty() or pack.scene.size() != pack.entities.size()+2+relief.size():
		return false
	if relief:
		if pack.width != 8 or pack.height != 8 or pack.scene.has("shape") or pack.scene.has("shore") or not Board.terrain_valid(relief):
			return false
	for key in pack.assets:
		var src = pack.assets[key]
		if not _id(key) or not _text(src,256) or not src.begins_with("res://") or src.simplify_path() != src:
			return false
		if src.get_extension() not in ["svg","png","webp","ogg","wav"] or not (FileAccess.file_exists(src) or ResourceLoader.exists(src)):
			return false
	var classes := _resolve_classes(pack.classes,pack.assets)
	var roles := {}
	for entity_id in pack.entities:
		var entity = pack.entities[entity_id]
		if not _id(entity_id) or not entity is Dictionary or entity.get("class") not in classes:
			return false
		if not _id(entity.get("role")) or entity.role in roles or entity.role in ["rocks","name"] or entity.role in relief or pack.scene.get(entity.role) != entity.get("at"):
			return false
		roles[entity.role] = true
		var base: Dictionary = classes[entity["class"]]
		if entity.get("interactions") != base.interactions or not _properties(entity.get("properties"),base.properties):
			return false
		if entity.properties.size() != base.properties.size() or (entity.get("asset") != "" and entity.get("asset") not in pack.assets):
			return false
	return not _accessible(pack).is_empty()

static func actions(pack: Dictionary, at: int) -> Array:
	var result := []
	for entity in pack.entities.values():
		if entity.at != at:
			continue
		for key in entity.interactions:
			var op = entity.interactions[key]
			if "property" not in op or entity.properties[op.property] == op.requires:
				result.append(key)
	return result

static func interact(pack: Dictionary, at: int, action: String) -> String:
	if not valid(pack) or action not in actions(pack,at):
		return ""
	for entity in pack.entities.values():
		if entity.at != at:
			continue
		var op = entity.interactions[action]
		if "property" in op:
			entity.properties[op.property] = op.set
		return op.text
	return ""
