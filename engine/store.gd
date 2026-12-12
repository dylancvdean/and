extends RefCounted

var path: String
const PAGE_SIZE = 128
const HISTORY = "user://history/"

func _init(slot: String):
	assert(slot.is_valid_identifier())
	path = ProjectSettings.globalize_path("user://" + slot + ".json")

func read():
	var value = normalized(JSON.parse_string(FileAccess.get_file_as_string(path)))
	if value is Dictionary and value.has("pages"):
		if not value.pages is Array:
			return null
		for digest in value.pages:
			if page(digest).is_empty():
				return null
	return value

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
	if state.get("summarized",0) < PAGE_SIZE or state.journal.size() < PAGE_SIZE + 16:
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
	candidate.summarized -= PAGE_SIZE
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
	return ok and DirAccess.rename_absolute(temp, destination) == OK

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
