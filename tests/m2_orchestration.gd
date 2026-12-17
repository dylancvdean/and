extends SceneTree

const Campaign = preload("res://tests/rules_fixture.gd")
const Entities = preload("res://engine/entities.gd")
const Presets = preload("res://game/presets.gd")
const Effects = preload("res://game/effects.gd")

class MockProvider extends RefCounted:
	var next_plan := {}
	var next_prose := "Rain taps against the leaded glass as the lantern sways."
	var next_grounded := true
	var next_secrets := {}
	var stream_chunks := ["Rain taps ", "against the glass ", "as the lantern sways."]

	func structured(prompt: String) -> Dictionary:
		if "Session-Zero Secret Seeder" in prompt:
			return next_secrets.duplicate(true)
		if "Verify this DM narration" in prompt:
			return {"grounded": next_grounded}
		return next_plan.duplicate(true)

	func generate(_chat: bool, _prompt: String) -> String:
		return next_prose

	func stream_generate(_chat: bool, _prompt: String, on_chunk := Callable(), _overrides := {}) -> String:
		var out := ""
		for ch in stream_chunks:
			out += ch
			if on_chunk.is_valid():
				on_chunk.call(ch)
		return out

func _initialize():
	await _run_all()
	print("PASS m2_orchestration")
	quit()

func _run_all() -> void:
	assert(await _test_presets_and_secret_seeding())
	assert(_test_effects_and_invariants())

func _test_presets_and_secret_seeding() -> bool:
	assert(Presets.list_builtin().size() == 4)
	assert(Presets.ROLE_DOCS.size() == 5)
	var custom := Presets.create_custom("Sunken Crown", "dark_fantasy", {
		"roles": {"dm_narrator": "Write terse, nautical dark-fantasy DM prose."}
	})
	assert(Presets.valid_preset(custom))
	assert(Presets.update_role(custom, "rules_planner", "Reward creative stealth and maritime stunts."))
	assert(not Presets.update_role(custom, "invalid_role", "nope"))
	var s := Campaign.new_campaign("The Sunken Crown", custom)
	var tavern := Campaign.add_site(s, {"name": "The Drowned Bell", "indoors": true})
	var hero := Entities.create_actor(s, {"name": "Rowan", "class_id": "rogue", "control": "player", "site_id": tavern, "at": 10})
	Entities.add_to_party(s, hero)
	var npc := Entities.create_actor(s, {"name": "Maren", "class_id": "bard", "control": "npc", "site_id": tavern, "at": 12})
	var mock := MockProvider.new()
	mock.next_secrets = {
		"factions": [{"name": "Salt Syndicate", "agenda": "Sink the harbor beacon before winter."}],
		"npcs": {npc: {"name": "Maren", "secret": "Hides the syndicate cipher behind the bar.", "reveal_dc": 15}},
		"clues": ["Burned manifest in the hearth."],
		"notes": "Maren is blackmailed by the syndicate."
	}
	var seeded := await Presets.seed_secrets(s, mock)
	assert(seeded.factions.size() == 1 and seeded.npcs.has(npc))
	# Public snapshot must NEVER expose secrets
	var snap := Campaign.snapshot(s, hero)
	assert(not snap.has("secrets"))
	# Host Peek / Edit Secrets toggle works cleanly
	var peek := Presets.peek_secrets(s)
	assert(peek.notes == "Maren is blackmailed by the syndicate.")
	assert(Presets.edit_secrets(s, {"notes": "Host-edited secret truth."}))
	assert(s.secrets.notes == "Host-edited secret truth.")
	assert(Campaign.valid(s))
	return true

func _test_effects_and_invariants() -> bool:
	var s := Campaign.new_campaign("Invariant Lab")
	var room := Campaign.add_site(s, {"name": "Guardhouse", "indoors": true})
	var hero := Entities.create_actor(s, {"name": "Vex", "class_id": "rogue", "control": "player", "site_id": room, "at": 5, "gold_gp": 30})
	var guard := Entities.create_actor(s, {"name": "Bram", "class_id": "fighter", "control": "npc", "disposition": "neutral", "site_id": room, "at": 6, "gold_gp": 10})
	var key_id := Entities.spawn_item(s, "iron_key", {"name": "Cellar Key", "key_code": "cellar_01"})
	Entities.give_item(s, guard, key_id)
	var chest := Entities.add_prop(s, room, {"kind": "chest", "label": "Watch Strongbox", "at": 7, "tags": ["container", "lockable", "destructible"], "locked_dc": 15, "key_id": "cellar_01", "open": false})
	var torch := Entities.add_prop(s, room, {"kind": "brazier", "label": "Wall Brazier", "at": 8, "tags": ["light_source"], "lit": true})
	var rng := RandomNumberGenerator.new()
	rng.seed = 42

	# 1. Illegal ops strictly rejected: arbitrary kill, grant_xp, magic item spawn, lock bypass without check/key
	var bad_plan := {
		"intent": "cheat",
		"effects": [
			{"op": "kill_actor", "actor": guard},
			{"op": "grant_xp", "amount": 5000},
			{"op": "spawn_common_item", "catalog_id": "plate_armor", "to": hero},
			{"op": "spawn_common_item", "catalog_id": "crowbar", "to": hero, "bonuses": {"attack": 3}},
			{"op": "set_prop_state", "prop_id": chest, "state": "unlock"}
		]
	}
	var bad_res := Effects.execute_turn_plan(s, hero, bad_plan, rng)
	assert(bad_res.applied.is_empty() and bad_res.rejected.size() == 5)
	assert(s.actors[guard].alive and int(s.sites[room].props[chest].locked_dc) == 15)

	# 2. Valid bounded improvisation (crowbar = 2 gp <= 10 gp), extinguish torch, surface, time advance, bribe, unlock with key
	var good_plan := {
		"intent": "improvise_and_bribe",
		"effects": [
			{"op": "spawn_common_item", "catalog_id": "crowbar", "name": "Bent Iron Bar", "to": hero},
			{"op": "set_prop_state", "prop_id": torch, "state": "extinguish"},
			{"op": "create_surface", "surface": "oil", "at": 6, "turns": 4},
			{"op": "transfer_gold", "from": hero, "to": guard, "amount": 15},
			{"op": "shift_disposition", "actor": guard, "delta": 1},
			{"op": "transfer_item", "item_id": key_id, "from": guard, "to": hero},
			{"op": "set_prop_state", "prop_id": chest, "state": "unlock"},
			{"op": "advance_time", "minutes": 75}
		]
	}
	var good_res := Effects.execute_turn_plan(s, hero, good_plan, rng)
	assert(good_res.rejected.is_empty() and good_res.applied.size() == 8)
	assert(not s.sites[room].props[torch].lit)
	assert(s.sites[room].surfaces["6"].kind == "oil")
	assert(s.actors[hero].gold_gp == 15 and s.actors[guard].gold_gp == 25)
	assert(s.actors[guard].disposition == "friendly")
	assert(s.sites[room].props[chest].open and int(s.sites[room].props[chest].locked_dc) == 0)
	assert(s.clock.hour == 10 and s.clock.minute == 15)
	assert(Campaign.valid(s))
	return true
