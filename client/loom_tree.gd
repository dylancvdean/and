extends PanelContainer

# Visual State Loom Branch Tree UI (M7).
# Displays authoritative timeline forks, dice verdicts, active head marker,
# and retention/pruning controls.

signal branch_selected(node_id: String)
signal prune_requested(keep_count: int)

var header := Label.new()
var tree := Tree.new()
var prune_btn := Button.new()
var item_map := {}

func _init():
	var root := VBoxContainer.new()
	add_child(root)
	header.text = "State Loom · Timeline Branches"
	root.add_child(header)
	tree.custom_minimum_size = Vector2(360, 220)
	tree.item_activated.connect(func():
		var sel := tree.get_selected()
		if sel:
			var nid: String = str(sel.get_metadata(0))
			if not nid.is_empty():
				branch_selected.emit(nid))
	root.add_child(tree)
	prune_btn.text = "Prune Old Branches (Keep 8)"
	prune_btn.pressed.connect(func(): prune_requested.emit(8))
	root.add_child(prune_btn)

# `loom_data`: {"head": node_id, "order": [id...], "nodes": {id: {"parent": str, "turn": int, "summary": str}}}
func render_tree(loom_data: Dictionary) -> int:
	tree.clear()
	item_map.clear()
	var nodes: Dictionary = loom_data.get("nodes", {})
	var order: Array = loom_data.get("order", [])
	var head: String = str(loom_data.get("head", ""))
	if order.is_empty():
		return 0
	var root_item := tree.create_item()
	root_item.set_text(0, "Campaign Root")
	root_item.set_metadata(0, "")
	var rendered := 0
	for nid in order:
		if nid not in nodes:
			continue
		var n: Dictionary = nodes[nid]
		var parent_id: String = str(n.get("parent", ""))
		var parent_item: TreeItem = item_map.get(parent_id, root_item)
		var item := tree.create_item(parent_item)
		var badge := " ★" if nid == head else ""
		item.set_text(0, "T%d · %s%s" % [int(n.get("turn", 0)), str(n.get("summary", "Branch")).left(42), badge])
		item.set_metadata(0, nid)
		item_map[nid] = item
		rendered += 1
	return rendered
