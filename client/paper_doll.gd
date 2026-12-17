extends PanelContainer

# BG3-Style Paper-Doll Character Sheet, Inventory & Action Economy Bar.
# Consumes generic v5 snapshot actor & item records.

signal consume_requested(item_id: String)
signal unequip_requested(item_id: String)
signal equip_requested(actor_id: String, item_id: String, slot: String)
signal autopilot_toggled(actor_id: String, enabled: bool)

const Items = preload("res://rules/items.gd")

var header_label := Label.new()
var stats_label := Label.new()
var economy_label := Label.new()
var slots_grid := GridContainer.new()
var pack_list := VBoxContainer.new()
var autopilot_chk := CheckBox.new()

var current_actor_id := ""
var slot_labels := {}

func _init():
	var root := VBoxContainer.new()
	add_child(root)
	root.add_child(header_label)
	root.add_child(stats_label)
	root.add_child(economy_label)

	autopilot_chk.text = "Combat AI Autopilot"
	autopilot_chk.toggled.connect(func(on: bool):
		if not current_actor_id.is_empty():
			autopilot_toggled.emit(current_actor_id, on))
	root.add_child(autopilot_chk)

	slots_grid.columns = 2
	for slot in Items.SLOTS:
		var lbl := Label.new()
		lbl.text = "%s: —" % slot.capitalize()
		slots_grid.add_child(lbl)
		slot_labels[slot] = lbl
	root.add_child(slots_grid)
	root.add_child(pack_list)

func render_actor(snap: Dictionary, actor_id: String, turn_state := {}) -> void:
	current_actor_id = actor_id
	var actor: Dictionary = snap.get("actors", {}).get(actor_id, {})
	if actor.is_empty():
		return
	var items: Dictionary = snap.get("items", {})
	var sheet: Dictionary = actor.get("sheet", {})
	header_label.text = "%s · Level %d %s" % [
		str(actor.name), int(sheet.get("level", 1)), str(actor.get("species", "")).capitalize()
	]
	var enc_tag := " [ENCUMBERED]" if bool(actor.get("encumbered", false)) else ""
	stats_label.text = "HP %d/%d · AC %d · Gold %d gp · Weight %.1f/%.0f lb%s" % [
		int(sheet.get("hp", 0)), int(sheet.get("max_hp", 0)),
		int(actor.get("ac", 10)), int(actor.get("gold_gp", 0)),
		float(actor.get("carry_weight", 0.0)), float(actor.get("carry_capacity", 150.0)), enc_tag
	]
	autopilot_chk.visible = str(actor.get("control", "")) == "companion"
	autopilot_chk.set_pressed_no_signal(bool(actor.get("autopilot", false)))

	if not turn_state.is_empty():
		economy_label.text = "Action: %d · Bonus: %d · Reaction: %d · Move: %d ft" % [
			int(turn_state.get("action", 0)), int(turn_state.get("bonus_action", 0)),
			int(turn_state.get("reaction", 0)), int(turn_state.get("movement_ft", 0))
		]
	else:
		economy_label.text = "Exploration Mode · Speed %d ft" % int(sheet.get("speed", 30))

	var equip: Dictionary = actor.get("equipment", {})
	for slot in Items.SLOTS:
		var iid: String = str(equip.get(slot, ""))
		var iname := str(items[iid].name) if (not iid.is_empty() and iid in items) else "—"
		slot_labels[slot].text = "%s: %s" % [slot.capitalize(), iname]

	for c in pack_list.get_children():
		pack_list.remove_child(c)
		c.queue_free()
	for iid in actor.get("inventory", []):
		if iid in items:
			var inst: Dictionary = items[iid]
			var btn := Button.new()
			btn.text = "%s (x%d · %.1f lb)" % [str(inst.name), int(inst.qty), float(inst.weight)]
			var use: String = actor.get("usable_items",{}).get(iid,"")
			if use:
				btn.text = "Use " + btn.text
				btn.disabled = use not in snap.get("actions",[])
				btn.pressed.connect(func(): consume_requested.emit(iid))
			elif iid in equip.values():
				btn.text = "Stow " + btn.text
				btn.pressed.connect(func(): unequip_requested.emit(iid))
			elif Items.valid_slot_for(inst,str(Items.template(inst).get("slot",""))):
				btn.text = "Equip " + btn.text
				btn.pressed.connect(func(): equip_requested.emit(actor_id, iid, ""))
			else:
				btn.disabled = true
			if not use and snap.get("in_combat",false):
				btn.disabled = true
			pack_list.add_child(btn)
