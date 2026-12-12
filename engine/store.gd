extends RefCounted

var path: String

func _init(slot: String):
	assert(slot.is_valid_identifier())
	path = ProjectSettings.globalize_path("user://" + slot + ".json")

func read():
	return JSON.parse_string(FileAccess.get_file_as_string(path))

func write(state: Dictionary) -> bool:
	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if not file:
		return false
	file.store_string(JSON.stringify(state))
	file.flush()
	var ok := file.get_error() == OK
	file.close()
	return ok and DirAccess.rename_absolute(temp, path) == OK
