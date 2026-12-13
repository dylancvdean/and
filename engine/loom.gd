extends RefCounted

const Store = preload("res://engine/store.gd")
const MAX_NODES = 8
const MAX_BYTES = 4 * 1024 * 1024

static func snapshot(state: Dictionary) -> Dictionary:
	var plain := state.duplicate()
	plain.erase("loom_history")
	return plain

static func fingerprint(state: Dictionary, replay := false) -> String:
	var plain := snapshot(state)
	if replay:
		plain.erase("checkpoint_lineage")
		plain.erase("guide")
	var tail: Array = plain.journal
	var pages: Array = plain.get("pages",[]).duplicate()
	while tail.size() >= Store.PAGE_SIZE + 16:
		pages.append(JSON.stringify(tail.slice(0,Store.PAGE_SIZE)).sha256_text())
		tail = tail.slice(Store.PAGE_SIZE)
	plain.journal = tail
	plain.pages = pages
	return JSON.stringify(plain).sha256_text()

static func safe(state: Dictionary) -> bool:
	return state.get("clarifications",{}).is_empty()

static func carry_guide(source: Dictionary, destination: Dictionary) -> void:
	if source.has("guide"):
		destination.guide = source.guide
	else:
		destination.erase("guide")

static func begin_timeline(state: Dictionary) -> void:
	state.timeline = Store.timeline_id()
	for node in state.get("loom_history",{}).get("nodes",{}).values():
		if not node.state.has("timeline"):
			node.state.timeline = state.timeline

static func compatible(state: Dictionary, node: Dictionary) -> bool:
	return safe(node.state) and node.state.claims == state.claims and node.state.get("timeline","") == state.get("timeline","")

static func replay_source(state: Dictionary) -> Dictionary:
	var tree: Dictionary = state.get("loom_history",{})
	var nodes: Dictionary = tree.get("nodes",{})
	var node: Dictionary = nodes.get(tree.get("head",""),{})
	if not node or not node.request or node.state.turn != state.turn:
		return {}
	var parent: Dictionary = nodes.get(node.parent,{})
	if not parent or not compatible(state,parent) or fingerprint(node.state,true) != fingerprint(state,true):
		return {}
	return {"parent":node.parent,"state":parent.state,"request":node.request}

static func _append(tree: Dictionary, state: Dictionary, parent: String, request: Dictionary) -> String:
	var id := Store.timeline_id()
	tree.nodes[id] = {"parent":parent,"state":snapshot(state).duplicate(true),"request":request.duplicate(true)}
	tree.order.append(id)
	return id

static func _trim(tree: Dictionary) -> bool:
	var head: Dictionary = tree.nodes[tree.head]
	var protected := [tree.head,head.parent] if head.request else [tree.head]
	while tree.order.size() > MAX_NODES or JSON.stringify(tree).to_utf8_buffer().size() > MAX_BYTES:
		var evictable: Array = tree.order.filter(func(id): return id not in protected)
		if evictable.is_empty():
			return false
		var removed: String = evictable[0]
		tree.order.erase(removed)
		tree.nodes.erase(removed)
		for node in tree.nodes.values():
			if node.parent == removed:
				node.parent = ""
				node.request = {}
	return true

static func record(before: Dictionary, after: Dictionary, request: Dictionary, parent := "") -> void:
	var old: Dictionary = before.get("loom_history",{})
	var tree := {"head":"","nodes":old.get("nodes",{}).duplicate(),"order":old.get("order",[]).duplicate()}
	for id in tree.nodes:
		tree.nodes[id] = tree.nodes[id].duplicate()
	if parent.is_empty():
		parent = old.get("head","")
		if parent.is_empty() or fingerprint(tree.nodes[parent].state,true) != fingerprint(before,true):
			parent = _append(tree,before,parent,{})
	tree.head = _append(tree,after,parent,request)
	if _trim(tree):
		after.loom_history = tree
	elif old:
		after.loom_history = old

static func _id(value) -> bool:
	return value is String and value.length() == 32 and value.is_valid_hex_number(false)

static func _request(form, parent: Dictionary) -> bool:
	if not form is Dictionary:
		return false
	if form.is_empty():
		return true
	return form.size() == 6 and form.get("actor") in parent.party and form.get("seat") in parent.claims \
		and form.get("action") is String and not form.action.is_empty() and form.action.length() <= 500 \
		and form.get("target") is String and form.get("tile") is int and form.get("controlled") is Array \
		and form.controlled.size() <= parent.party.size() and form.controlled.all(func(id): return id in parent.party)

static func valid(tree, engine_valid: Callable) -> bool:
	if not tree is Dictionary or tree.size() != 3 or not tree.get("nodes") is Dictionary or not tree.get("order") is Array:
		return false
	if not _id(tree.get("head")) or tree.head not in tree.nodes or tree.nodes.size() != tree.order.size() or tree.order.size() > MAX_NODES:
		return false
	var seen := {}
	for id in tree.order:
		if not _id(id) or id in seen or id not in tree.nodes:
			return false
		var node = tree.nodes[id]
		if not node is Dictionary or node.size() != 3 or not node.get("parent") is String or not node.get("state") is Dictionary \
		or node.state.has("loom_history") or not engine_valid.call(node.state):
			return false
		if node.parent and node.parent not in seen:
			return false
		var parent: Dictionary = tree.nodes[node.parent].state if node.parent else node.state
		if not _request(node.get("request"),parent):
			return false
		seen[id] = true
	return JSON.stringify(tree).to_utf8_buffer().size() <= MAX_BYTES
