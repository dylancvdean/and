extends SceneTree

const Campaign = preload("res://game/campaign.gd")
const Entities = preload("res://engine/entities.gd")
const Presets = preload("res://game/presets.gd")
const Effects = preload("res://game/effects.gd")
const Orchestrator = preload("res://game/orchestrator.gd")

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
	assert(await _test_freeform_orchestration())
	assert(await _test_streaming_kv_and_grounding_modes())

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

func _test_freeform_orchestration() -> bool:
	var s := Campaign.new_campaign("Freeform Gauntlet")
	var site := Campaign.add_site(s, {"name": "Market Gate", "description": "Rain-slick cobbles beneath the iron gate."})
	var hero := Entities.create_actor(s, {"name": "Rowan", "class_id": "fighter", "control": "player", "site_id": site, "at": 2, "gold_gp": 40})
	var guard := Entities.create_actor(s, {"name": "Captain Hale", "class_id": "fighter", "control": "npc", "disposition": "wary", "site_id": site, "at": 3})
	Entities.add_to_party(s, hero)
	var mock := MockProvider.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7

	# Clarification short-circuit does not mutate state or advance turn
	mock.next_plan = {"clarification": {"question": "Which guard do you mean?", "options": ["Captain Hale", "Wait"]}}
	var clar := await Orchestrator.run_turn(s, hero, "I shove him", mock, rng)
	assert(clar.has("clarification") and s.turn == 0)

	# Attacking an NPC triggers real grid combat (`start_combat`), never an instant kill
	mock.next_plan = {
		"intent": "attack_guard",
		"checks": [],
		"effects": [{"op": "start_combat", "aggressors": [guard]}]
	}
	var combat_turn := await Orchestrator.run_turn(s, hero, "I draw my sword and lunge at Captain Hale", mock, rng)
	assert(combat_turn.ok and s.has("combat_active") and guard in s.combat_active.hostiles)
	assert(s.actors[guard].alive and s.actors[guard].disposition == "hostile")
	assert(combat_turn.high_stakes)
	assert(Campaign.valid(s))
	return true

func _test_streaming_kv_and_grounding_modes() -> bool:
	var s := Campaign.new_campaign("Streaming Test", {}, "balanced")
	var site := Campaign.add_site(s, {"name": "Old Wharf", "description": "Tarred pilings and fog."})
	var hero := Entities.create_actor(s, {"name": "Rowan", "class_id": "wizard", "control": "player", "site_id": site, "at": 1})
	Entities.add_to_party(s, hero)
	var mock := MockProvider.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 99

	# 1. Balanced mode on low-stakes turn: streams immediately in 2 LLM calls (1 plan + 1 base)
	mock.next_plan = {"intent": "look_around", "checks": [], "effects": []}
	var chunks := []
	var t1 := await Orchestrator.run_turn(s, hero, "I listen to the foghorn", mock, rng, func(c): chunks.append(c))
	assert(t1.ok and t1.streamed and not t1.high_stakes and t1.llm_calls == 2 and chunks.size() == 3)

	# 2. Switch to stream_fast at runtime: byte-identical KV prefix_hash across consecutive turns!
	assert(Orchestrator.set_grounding_mode(s, "stream_fast"))
	chunks.clear()
	mock.stream_chunks = ["Fog curls ", "around the pilings."]
	var t2 := await Orchestrator.run_turn(s, hero, "I check the mooring rope", mock, rng, func(c): chunks.append(c))
	assert(t2.ok and t2.streamed and t2.llm_calls == 2 and t2.prefix_hash == t1.prefix_hash)

	# 3. Switch to stream_async: streams immediately and flags ungrounded drift post-stream
	assert(Orchestrator.set_grounding_mode(s, "stream_async"))
	mock.next_grounded = false
	mock.stream_chunks = ["You suddenly find ", "a golden dragon."]
	var t3 := await Orchestrator.run_turn(s, hero, "I glance at the water", mock, rng)
	assert(t3.ok and t3.streamed and t3.grounding_flagged and not t3.grounded and t3.prefix_hash == t1.prefix_hash)

	# 4. Switch to strict: buffers and suppresses ungrounded prose before display
	assert(Orchestrator.set_grounding_mode(s, "strict"))
	mock.next_grounded = false
	mock.next_prose = "You teleport to the palace."
	var t4 := await Orchestrator.run_turn(s, hero, "I tap my staff", mock, rng)
	assert(t4.ok and not t4.streamed and not t4.grounded and t4.narration == "")
	mock.next_grounded = true
	mock.next_prose = "Your oak staff clicks sharply against the wet planks."
	var t5 := await Orchestrator.run_turn(s, hero, "I tap my staff again", mock, rng)
	assert(t5.ok and not t5.streamed and t5.grounded and not t5.narration.is_empty())
	assert(Campaign.valid(s))
	return true
