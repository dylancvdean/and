extends SceneTree

const Campaign = preload("res://tests/rules_fixture.gd")
const Entities = preload("res://engine/entities.gd")
const LongMemory = preload("res://engine/long_memory.gd")

func _initialize():
	assert(_test_150_turn_long_horizon_recall())
	print("PASS m5_world_and_memory")
	quit()

func _test_150_turn_long_horizon_recall() -> bool:
	var s := Campaign.new_campaign("Long Horizon Test")
	var hub := Campaign.add_site(s, {"name": "The Last Lantern"})
	var hero := Entities.create_actor(s, {"name": "Rowan", "class_id": "fighter", "control": "player", "site_id": hub, "at": 1})
	Entities.add_to_party(s, hero)
	var npc := Entities.create_actor(s, {"name": "Maren", "class_id": "bard", "control": "npc", "site_id": hub, "at": 2})

	s.turn = 2
	LongMemory.record_fact(s, "promise", "Rowan swore to return Maren's silver locket from the sunken tower.", {"site": hub, "actors": [hero, npc], "notable": true})
	LongMemory.update_dossier(s, "actors", npc, "Maren trusts Rowan to recover her silver locket.")
	for t in range(3, 155):
		s.turn = t
		LongMemory.record_fact(s, "event", "Turn %d: Rain pattered along the river road." % t, {"site": hub})
	assert(LongMemory.total_facts(s) >= 153)
	var hits := LongMemory.retrieve(s, "Maren silver locket", {"actors": [npc]}, 4)
	assert(not hits.is_empty() and "silver locket" in hits[0].text)
	var block := LongMemory.format_recalled_block(s, "silver locket", {"actors": [npc]}, 4)
	assert(not block.is_empty() and "silver locket" in block)
	assert(Campaign.valid(s))
	return true
