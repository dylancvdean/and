extends SceneTree

const Reach = preload("res://game/reach.gd")
const Store = preload("res://engine/store.gd")
const Memory = preload("res://engine/memory.gd")
const Journal = preload("res://engine/journal.gd")

func _initialize():
	var name := "history_" + str(OS.get_process_id())
	var store := Store.new(name)
	var branch := Store.new(name + "_fork")
	var state := Reach.new_state(Reach.layout(Reach.SAMPLE),name)
	state.summarized = 0
	state.summary = ""
	for i in range(1,1025):
		state.turn += 1
		state.journal.append("Table: %s %d" % [name,i])
		await Memory.compact(state,null)
		assert(store.write(state))
		assert(Reach.valid(state) and Memory.valid(state))
		assert(state.journal.size() < 144)
	var saved = store.read()
	assert(saved.turn == 1024 and saved.pages.size() == 7)
	var before := -1
	var expected := 1024
	while true:
		var result := Journal.search(saved,before,"")
		assert(result.rows.size() <= Journal.PAGE and not result.error)
		for row in result.rows:
			assert(row.turn == expected)
			expected -= 1
		before = result.next
		if before == -1:
			break
	assert(expected == -1)
	assert(Journal.search(saved,130,"TABLE: " + name + " 127").rows[0].turn == 127)
	assert(Journal.search(saved,-1,"absent").next == 513)
	assert(Journal.search(saved,-1,"a".repeat(81)).error)
	assert(Journal.search(saved,-1,saved.notes).rows.is_empty())
	var all := []
	for digest in saved.pages:
		all.append_array(Store.page(digest))
	all.append_array(saved.journal)
	assert(all.size() == 1025 and all[0] == name)
	for i in range(1,1025):
		assert(all[i] == "Table: %s %d" % [name,i])
	saved.journal[-1] = "The fork ends here."
	assert(branch.write(saved))
	assert(store.read().journal.back() != branch.read().journal.back())
	assert(Store.page("../malformed").is_empty())
	for digest in saved.pages:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Store.HISTORY + digest + ".json"))
	assert(store.read() == null)
	DirAccess.remove_absolute(store.path)
	DirAccess.remove_absolute(branch.path)
	print("PASS 1024 turns, archive reconstruction, branch isolation, missing page rejection")
	quit()
