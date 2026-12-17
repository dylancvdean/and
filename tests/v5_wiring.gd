extends SceneTree

const Campaign = preload("res://game/expedition.gd")
const Simulation = preload("res://game/simulation.gd")
const Residents = preload("res://game/residents.gd")
const Memory = preload("res://engine/memory.gd")
const Stories = preload("res://game/stories.gd")
const Presets = preload("res://game/presets.gd")
const Seats = preload("res://engine/seats.gd")
const Store = preload("res://engine/store.gd")

class FlakySecretModel extends RefCounted:
	var calls := 0
	var last_prompt := ""
	func structured(prompt: String):
		calls += 1
		last_prompt = prompt
		if calls == 1:
			return {"bad": true}
		return {
			"factions": [{"name": "Barrow Wardens", "agenda": "Keep Aldric's seal broken."}],
			"npcs": {"keeper": {"name": "Mira", "secret": "She broke the seal herself.", "reveal_dc": 15}},
			"clues": ["A snapped oath-ring hidden beneath the floorboards."],
			"notes": "Mira secretly shattered Aldric's seal to cover an old betrayal."
		}

func _initialize():
	call_deferred("_run")

func _run():
	var game := Campaign.new(null)
	game.rng.seed = 42
	var s := await game.begin_story({"title": "Ashen Crown", "premise": "A stolen crown ignites war along the river.", "biome": "grove"})
	assert(not s.is_empty())
	assert(await game.initialize(s, false, "standard"))
	assert(Campaign.valid(s))

	# 1. Multi-NPC scene + v5 snapshot projection
	var snap := Campaign.snapshot(s, "host")
	assert(snap.npcs.size() >= 2, "Story site should have primary + ambient NPCs")
	assert(snap.has("simulation") and "host" in snap.simulation.actors)

	# 2. M1: SRD class switch + item equip
	var r_cls := await game.turn(s, "host", "/srd_class wizard", "", -1)
	assert(r_cls and "Wizard" in r_cls.state.journal.back())
	s = r_cls.state
	var r_eq := await game.turn(s, "host", "/equip host_quarterstaff main_hand", "", -1)
	assert(r_eq and "equips" in r_eq.state.journal.back())
	s = r_eq.state

	# 3. M2: Grounding mode + composable effect command
	var r_gm := await game.turn(s, "host", "/grounding stream_fast", "", -1)
	assert(r_gm and r_gm.state.grounding_mode == "stream_fast")
	s = r_gm.state

	# 4. M3: Inline dialogue skill check with NPC
	var npc_id: String = str(snap.npcs[0].id)
	s = (await game.turn(s, "host", "", "", s.scene.keeper)).state
	var r_dlg := await game.turn(s, "host", "/dialogue_check %s persuasion 5 Please share what you know." % npc_id, "", -1)
	assert(r_dlg and "d20 (" in r_dlg.state.journal.back() and "Persuasion" in r_dlg.state.journal.back())
	s = r_dlg.state

	# 5. M4: SRD spell casting + elemental surface + hide + rest
	var r_cast := await game.turn(s, "host", "/cast fire_bolt", "", -1)
	assert(r_cast and "fire surface" in r_cast.state.journal.back())
	s = r_cast.state
	var snap2 := Campaign.snapshot(s, "host")
	assert(not snap2.simulation.surfaces.is_empty(), "Fire Bolt should create a surface on the site")

	var r_hide := await game.turn(s, "host", "/hide", "", -1)
	assert(r_hide and ("d20 (" in r_hide.state.journal.back() or "brightly lit" in r_hide.state.journal.back()))
	s = r_hide.state

	var r_rest := await game.turn(s, "host", "/rest long", "", -1)
	assert(r_rest and not r_rest.state.journal.back().is_empty())
	s = r_rest.state

	# 6. M5: Long-horizon episodic memory recall
	var recalled := Simulation.recalled_memory_block(s, "fireball persuasion")
	assert(not recalled.is_empty(), "LongMemory should recall recorded turns")

	# 7. M7: Store atomic .bak crash recovery
	var slot := "v5_wiring_bak_test"
	var st := Store.new(slot)
	assert(st.write(s))
	assert(st.write(s)) # ensures .bak exists
	var f := FileAccess.open(st.path, FileAccess.WRITE)
	f.store_string("{corrupt")
	f.close()
	var recovered = st.read()
	assert(recovered is Dictionary and recovered.turn == s.turn, "Store should recover from .bak")
	DirAccess.remove_absolute(st.path)
	DirAccess.remove_absolute(st.path + ".bak")

	# 8. Playtest oddity regressions: assistant-tone filter, bare-walk filter, lazy site_cast on travel
	assert(Residents._is_assistant_tone("Rowan, I'm sorry to hear that you're in need of help. How can I assist you today?"))
	assert(not Residents._is_assistant_tone("Take the east track past the stones if you want the barrow."))
	assert(Memory._is_bare_walk("Rowan: Walk to tile 18\nTable: Walk to tile 18."))
	assert(not Memory._is_bare_walk("Rowan: Hello\nMira: Forty gold."))
	var quay_exit: int = int(Campaign.snapshot(s, "host").world.exits.get("quay", -1))
	if quay_exit >= 0:
		var walk_q := await game.turn(s, "host", "", "", quay_exit)
		assert(walk_q)
		var tr_q := await game.turn(walk_q.state, "host", "/travel quay", "", -1)
		assert(tr_q and tr_q.state.world.id == "quay")
		assert(tr_q.state.get("site_cast", {}).has("quay"), "Lazy site arrival should populate ambient site_cast")
		assert(Campaign.snapshot(tr_q.state, "host").npcs.size() >= 2, "Quay should have primary + ambient NPCs")

	# 9. Story quality & Session-Zero secret seeding retry
	assert(not Stories._description_quality_ok("A leaning sign leans over black water.", {}))
	assert(not Stories._description_quality_ok("Rusted spears glint along the muddy track.", {"quay": {"description": "Rusted spears glint along the muddy road fork."}}))
	assert(Stories._description_quality_ok("Floodwater laps against moss-slick ferry pilings.", {"quay": {"description": "Rusted spears glint along the muddy road fork."}}))
	var flaky := FlakySecretModel.new()
	var seeded := await Presets.seed_secrets(s, flaky)
	assert(flaky.calls == 2, "seed_secrets should retry after malformed output")
	assert("Ashen Crown" in flaky.last_prompt and "Rowan" in flaky.last_prompt, "seed_secrets should pass v4 story title and party")
	assert("Mira" in seeded.notes)

	# 10. Lazy NPC trade stock + trade-intent detection + authoritative /buy, /sell, /trade_close
	assert(Residents.wants_trade("I need gear for a journey"))
	assert(not Residents.wants_trade("Who rules these lands?"))
	npc_id = Campaign.Residents.local_id(s)
	if s.party.host.at != s.scene.keeper:
		s = (await game.turn(s, "host", "", "", s.scene.keeper)).state
	var r_tr := await game.turn(s, "host", "/trade " + npc_id, "", -1)
	assert(r_tr and r_tr.state.get("open_trade_npc", "") == npc_id)
	var tsnap: Dictionary = Campaign.snapshot(r_tr.state, "host").simulation.trade
	assert(not tsnap.is_empty() and tsnap.wares.size() >= 4, "Lazy NPC stock should populate wares")
	var ware_id: String = str(tsnap.wares[0].id)
	var before_gold: int = int(tsnap.gold_gp)
	var r_buy := await game.turn(r_tr.state, "host", "/buy %s %s" % [npc_id, ware_id], "", -1)
	assert(r_buy and "buys" in r_buy.state.journal.back())
	assert(int(Campaign.snapshot(r_buy.state, "host").simulation.trade.gold_gp) < before_gold)
	var r_sell := await game.turn(r_buy.state, "host", "/sell %s %s" % [npc_id, ware_id], "", -1)
	assert(r_sell and "sells" in r_sell.state.journal.back())
	var r_close := await game.turn(r_sell.state, "host", "/trade_close", "", -1)
	assert(r_close and Campaign.snapshot(r_close.state, "host").simulation.trade.is_empty())
	assert("concludes trade" in r_close.state.journal.back() and "bought" in r_close.state.journal.back())
	assert(Simulation.recent_trades(r_close.state, npc_id, "host").size() == 2)

	# 11. Joining multiplayer peer replaces an unclaimed AI companion seat cleanly
	var seats := Seats.new()
	var full_party := {
		"host": {"ai": false}, "p2": {"ai": true}, "p3": {"ai": true}, "p4": {"ai": true}
	}
	var claims := {"host": "local"}
	var fake_key := "a".repeat(64)
	seats.enqueue(2, fake_key)
	var assigned := seats.assign(2, claims, full_party, false)
	assert(assigned == "p2", "Joining peer should take over unclaimed AI companion seat")

	# 12. Named companion delegation ("Lark looks at the books" delegates to Lark)
	assert(Campaign.add_member(s, "p2", "Lark", "Mage", true))
	assert(Campaign.named_companion(s, "host", "Lark looks at the books") == "p2")
	assert(Campaign.named_companion(s, "host", "Have Lark read the bookshelf") == "p2")
	assert(Campaign.named_companion(s, "host", "What books are on the bookshelf?") == "")

	assert(Campaign.valid(s))
	print("PASS v5_wiring (M1-M7 live runtime integration)")
	quit(0)
