extends RefCounted

# Atomic Crash-Safe v5 Campaign Persistence.
# Writes to `.tmp`, validates JSON + Campaign.valid(), rotates prior save to `.bak`,
# and renames `.tmp` -> primary. On corrupt/interrupted primary, recovers cleanly from `.bak`.

const Campaign = preload("res://game/campaign.gd")

static func save_atomic(path: String, state: Dictionary) -> bool:
	if not Campaign.valid(state):
		return false
	var raw := JSON.stringify(state)
	var parsed = JSON.parse_string(raw)
	if not parsed is Dictionary or not Campaign.valid(parsed):
		return false
	var tmp_path := path + ".tmp"
	var bak_path := path + ".bak"
	var dir := path.get_base_dir()
	if not dir.is_empty():
		DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(tmp_path, FileAccess.WRITE)
	if not f:
		return false
	f.store_string(raw)
	f.flush()
	f.close()
	# Rotate existing primary to .bak before replacing
	if FileAccess.file_exists(path):
		var old_raw := FileAccess.get_file_as_string(path)
		var bf := FileAccess.open(bak_path, FileAccess.WRITE)
		if bf:
			bf.store_string(old_raw)
			bf.flush()
			bf.close()
	return DirAccess.rename_absolute(tmp_path, path) == OK

static func _try_load(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var raw := FileAccess.get_file_as_string(path)
	if raw.is_empty():
		return {}
	var parsed = JSON.parse_string(raw)
	if parsed is Dictionary and Campaign.valid(parsed):
		return parsed
	return {}

static func load_safe(path: String) -> Dictionary:
	var primary := _try_load(path)
	if not primary.is_empty():
		return {"ok": true, "recovered_from_backup": false, "state": primary}
	var backup := _try_load(path + ".bak")
	if not backup.is_empty():
		return {"ok": true, "recovered_from_backup": true, "state": backup}
	return {"ok": false, "recovered_from_backup": false, "state": {}}
