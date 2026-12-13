extends SceneTree

const Reach = preload("res://game/reach.gd")
const Store = preload("res://engine/store.gd")
const Memory = preload("res://engine/memory.gd")
const Journal = preload("res://engine/journal.gd")

class LimitedProvider:
	var context_full := false
	var fail_summary := false
	var reject_summary := false
	var summary_source := ""
	var prompts := []

	func generate(_chat, prompt):
		prompts.append(prompt)
		context_full = prompts.size() == 1
		return "" if context_full else "A bell rings."

	func structured(prompt):
		if prompt.begins_with("Validate this campaign recap"):
			assert("committed" in prompt)
			return {"grounded":not reject_summary}
		assert("Summarize" in prompt and "Events: " in prompt)
		summary_source = prompt
		context_full = false
		return {} if fail_summary else {"summary":"Remember the ferry."}

func _initialize():
	var name := "history_" + str(OS.get_process_id())
	var store := Store.new(name)
	var branch := Store.new(name + "_fork")
	var state := Reach.new_state(Reach.layout(Reach.SAMPLE),name)
	state.summary_turn = 0
	state.summary = ""
	for i in range(1,1025):
		state.turn += 1
		state.journal.append("Table: %s %d" % [name,i])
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
	assert(Memory.entries(saved) == all)
	var provider := LimitedProvider.new()
	var candidate: Dictionary = saved.duplicate(true)
	assert(await Memory.request(candidate,provider,false,"Guide","\nDM:") == "A bell rings.")
	assert(candidate.summary_turn == 257 and provider.prompts.size() == 2)
	assert("Remember the ferry." in provider.prompts[1] and provider.prompts[1].ends_with("\nDM:"))
	assert(Memory.entries(candidate) == all.slice(257) and candidate.journal == saved.journal)
	assert(branch.write(candidate) and Memory.entries(branch.read()) == all.slice(257))
	provider.prompts.clear()
	provider.fail_summary = true
	assert(await Memory.request(saved,provider,false,"Guide","\nDM:") == "")
	assert(saved.summary_turn == 0 and saved.summary == "")
	provider.prompts.clear()
	provider.fail_summary = false
	provider.reject_summary = true
	assert(await Memory.request(saved,provider,false,"Guide","\nDM:") == "")
	assert(saved.summary_turn == 0 and saved.summary == "")
	assert(not name + "\n" in provider.summary_source and "Table: " in provider.summary_source)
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
