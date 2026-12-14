extends RefCounted

var path: String
const PAGE_SIZE = 128
const HISTORY = "user://history/"

func _init(slot: String):
	assert(slot.is_valid_identifier())
	path = ProjectSettings.globalize_path("user://" + slot + ".json")

static func timeline_id() -> String:
	return Crypto.new().generate_random_bytes(16).hex_encode()

static func checkpoint_path(id: String, turn: int) -> String:
	if id.length() != 32 or not id.is_valid_hex_number(false) or turn < 0:
		return ""
	return ProjectSettings.globalize_path("user://timelines/%s/%d.json" % [id,turn])

static func checkpoint_owner(s: Dictionary, turn: int) -> String:
	var owner: String = s.timeline
	for segment in s.get("checkpoint_lineage",[]):
		if segment.turn > turn:
			break
		owner = segment.id
	return owner

static func split_checkpoints(s: Dictionary, prefix: Dictionary, turn: int) -> void:
	var lineage: Array = prefix.get("checkpoint_lineage",[]).filter(func(segment): return segment.turn < turn)
	lineage.append({"turn":turn,"id":timeline_id()})
	s.checkpoint_lineage = lineage

static func valid_checkpoint_lineage(s: Dictionary) -> bool:
	if not s.has("checkpoint_lineage"):
		return true
	if not s.has("timeline") or not s.checkpoint_lineage is Array:
		return false
	var last := -1
	for segment in s.checkpoint_lineage:
		if not segment is Dictionary or not segment.get("turn") is int or segment.turn <= last or segment.turn > s.turn:
			return false
		if not segment.get("id") is String or checkpoint_path(segment.id,segment.turn).is_empty():
			return false
		last = segment.turn
	return true

static func checkpoint(s: Dictionary) -> bool:
	var target := checkpoint_path(checkpoint_owner(s,s.turn),s.turn)
	if target.is_empty() or DirAccess.make_dir_recursive_absolute(target.get_base_dir()) != OK:
		return false
	return replace(target,JSON.stringify(s))

static func previous(id: String, turn: int):
	var target := checkpoint_path(id,turn)
	if target.is_empty() or not FileAccess.file_exists(target):
		return null
	var saved = read_path(target)
	if saved is Dictionary and saved.get("turn") == turn and saved.get("timeline") is String \
	and valid_checkpoint_lineage(saved) and checkpoint_owner(saved,turn) == id:
		return saved
	return null

func read():
	return read_path(path)

static func read_path(source: String):
	var raw := FileAccess.get_file_as_string(source) if FileAccess.file_exists(source) else ""
	var parsed = JSON.parse_string(raw) if not raw.is_empty() else null
	if parsed == null and FileAccess.file_exists(source + ".bak"):
		parsed = JSON.parse_string(FileAccess.get_file_as_string(source + ".bak"))
	var value = normalized(parsed)
	if value is Dictionary:
		var checked := {}
		if not _pages_ok(value,checked):
			return null
		var tree = value.get("loom_history",{})
		if tree is Dictionary and tree.get("nodes") is Dictionary:
			for node in tree.nodes.values():
				if node is Dictionary and node.get("state") is Dictionary and not _pages_ok(node.state,checked):
					return null
	return value

static func _pages_ok(state: Dictionary, checked: Dictionary) -> bool:
	var pages = state.get("pages",[])
	if not pages is Array:
		return false
	for digest in pages:
		if not digest is String:
			return false
		if digest not in checked:
			if page(digest).is_empty():
				return false
			checked[digest] = true
	return true

static func page(digest) -> Array:
	if not digest is String or digest.length() != 64 or not digest.is_valid_hex_number(false):
		return []
	var source: String = HISTORY + digest + ".json"
	if not FileAccess.file_exists(source):
		return []
	var raw := FileAccess.get_file_as_string(source)
	if raw.sha256_text() != digest:
		return []
	var parsed = JSON.parse_string(raw)
	if parsed is Array and parsed.size() == PAGE_SIZE and parsed.all(func(line): return line is String):
		return parsed
	return []

func write(state: Dictionary) -> bool:
	if not state.has("summary_turn") or state.journal.size() < PAGE_SIZE + 16:
		return replace(path,JSON.stringify(state))
	# Store immutable transcript pages first. A failed snapshot write leaves
	# the previous save fully usable. Branches can share immutable pages.
	var history := ProjectSettings.globalize_path(HISTORY)
	if DirAccess.make_dir_recursive_absolute(history) != OK:
		return false
	var raw := JSON.stringify(state.journal.slice(0,PAGE_SIZE))
	var digest := raw.sha256_text()
	var target := history.path_join(digest + ".json")
	if not FileAccess.file_exists(target) and not replace(target,raw):
		return false
	if page(digest).is_empty():
		return false
	var candidate := state.duplicate()
	candidate.pages = state.get("pages",[]).duplicate()
	candidate.pages.append(digest)
	candidate.journal = state.journal.slice(PAGE_SIZE)
	if not replace(path,JSON.stringify(candidate)):
		return false
	state.merge(candidate,true)
	return true

static func replace(destination: String, raw: String) -> bool:
	var temp := destination + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if not file:
		return false
	file.store_string(raw)
	file.flush()
	var ok := file.get_error() == OK
	file.close()
	if not ok:
		return false
	if FileAccess.file_exists(destination):
		DirAccess.copy_absolute(destination, destination + ".bak")
	return DirAccess.rename_absolute(temp, destination) == OK

# JSON parses every number as a float. Restore integral fields recursively,
# leaving fractional values intact so validators reject invalid coordinates.
static func normalized(value):
	if value is Dictionary or value is Array:
		var keys = value.keys() if value is Dictionary else range(value.size())
		for key in keys:
			value[key] = normalized(value[key])
	elif value is float and is_finite(value) and value == int(value):
		return int(value)
	return value
