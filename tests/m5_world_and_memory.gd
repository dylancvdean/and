extends SceneTree

const Campaign = preload("res://game/campaign.gd")
const Entities = preload("res://engine/entities.gd")
const Prefabs = preload("res://engine/prefabs.gd")
const Region = preload("res://game/region.gd")
const LongMemory = preload("res://engine/long_memory.gd")

func _initialize():
	await _run_all()
	print("PASS m5_world_and_memory")
	quit()

func _run_all() -> void:
	assert(_test_prefab_and_custom_synthesis())
	assert(await _test_open_region_and_unbounded_exits())
	assert(await _test_failure_forward_quests_and_offscreen_factions())
	assert(_test_150_turn_long_horizon_recall())

func _test_prefab_and_custom_synthesis() -> bool:
	var s := Campaign.new_campaign("Architect Test")
	assert(Prefabs.list_prefabs().size() >= 16)
	var tavern := Prefabs.populate_prefab(s, "tavern_hearth", {"name": "The Amber Kettle", "description": "Warm oak and rain."})
	assert(not tavern.is_empty() and s.sites[tavern].layout.mode == "prefab")
	assert(s.sites[tavern].props.size() >= 2) # hearth + loot niche

	# Custom parametric synthesis succeeds when all portals are reachable from spawn
	var obs := Prefabs.synthesize_custom_site(s, {
		"name": "Sunken Glass Observatory", "width": 8, "height": 8, "spawn": 0,
		"walls": [1, 9, 17], "elevation_tiers": [0, 5, 10],
		"portals": [{"label": "Tide Stair", "at": 24, "kind": "stairs"}],
		"props": [{"kind": "orrery", "label": "Brass Orrery", "at": 32, "tags": ["readable"]}]
	})
	assert(not obs.is_empty() and s.sites[obs].layout.mode == "custom")

	# Rejects custom site with unreachable portal sealed behind a wall ring
	var bad := Prefabs.synthesize_custom_site(s, {
		"name": "Broken Vault", "width": 6, "height": 6, "spawn": 0,
		"walls": [1, 6], # seals tile 0 completely!
		"portals": [{"label": "Trapped Door", "at": 15, "kind": "door"}]
	})
	assert(bad.is_empty())
	assert(Campaign.valid(s))
	return true

func _test_open_region_and_unbounded_exits() -> bool:
	var s := Campaign.new_campaign("Sands of Brass")
	var seeded := await Region.seed_region(s, null)
	assert(not seeded.hub_id.is_empty() and seeded.landmarks.size() == 5 and seeded.factions.size() == 3)
	# Dynamically expand hub past 4 exits (now 7 connected sites from the hub!)
	var e6 := Region.expand_region(s, seeded.hub_id, {"name": "Hidden Smuggler Cellar", "prefab": "sewer_junction", "hours": 1, "danger": 2})
	var e7 := Region.expand_region(s, seeded.hub_id, {"name": "Glass Spire", "prefab": "arcane_sanctum", "hours": 3, "danger": 3})
	assert(not e6.is_empty() and not e7.is_empty())
	assert(Region.neighbors(s, seeded.hub_id).size() == 7)
	# Verify zero legacy Lantern Reach strings
	var raw := JSON.stringify(s)
	for legacy in ["\"court\"", "\"quay\"", "\"archive\"", "\"fen\"", "Aldric", "Khaz-Vorn"]:
		assert(legacy not in raw)
	assert(Campaign.valid(s))
	return true

func _test_failure_forward_quests_and_offscreen_factions() -> bool:
	var s := Campaign.new_campaign("Broken Oaths")
	var seeded := await Region.seed_region(s, null)
	var hub: String = seeded.hub_id
	var hero := Entities.create_actor(s, {"name": "Rowan", "class_id": "fighter", "control": "player", "site_id": hub, "at": 4})
	Entities.add_to_party(s, hero)
	var giver := Entities.create_actor(s, {"name": "Broker Vance", "class_id": "rogue", "control": "npc", "site_id": hub, "at": 8})
	s.quests.quest_opening.giver_actor_id = giver

	# Killing the quest-giver branches the quest cleanly instead of deadlocking
	Entities.kill_actor(s, giver)
	var branched := Region.on_actor_killed(s, giver)
	assert("quest_opening" in branched)
	assert(s.quests.quest_opening.leads.size() >= 3)

	# Traveling advances clock and triggers offscreen faction agendas
	var dest: String = seeded.landmarks[0]
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var tr := Region.travel_between(s, hero, dest, rng)
	assert(tr.ok and s.active_site == dest and s.clock.hour > 9)
	# Advance factions until an agenda completes and seizes a site
	var events := Region.advance_offscreen_factions(s, 4)
	assert(events.size() >= 1)
	assert(Campaign.valid(s))
	return true

func _test_150_turn_long_horizon_recall() -> bool:
	var s := Campaign.new_campaign("Chronicle of Ages")
	var hub := Prefabs.populate_prefab(s, "tavern_hearth", {"name": "The Last Lantern"})
	var hero := Entities.create_actor(s, {"name": "Rowan", "class_id": "paladin", "control": "player", "site_id": hub, "at": 2})
	var npc := Entities.create_actor(s, {"name": "Widow Maren", "class_id": "bard", "control": "npc", "site_id": hub, "at": 5})

	# Turn 5: a crucial promise is made to Widow Maren
	s.turn = 5
	LongMemory.record_fact(s, "promise", "Rowan swore an iron oath to return Widow Maren's silver locket from the sunken barrow.", {
		"site": hub, "actors": [hero, npc], "notable": true
	})

	# Turns 6..150: 145 unrelated filler turns force multiple Tier-1 page archives!
	for t in range(6, 151):
		s.turn = t
		LongMemory.record_fact(s, "travel", "Turn %d: The company marched past wet pines and weathered mileposts." % t, {"site": hub})

	assert(LongMemory.total_facts(s) == 146)
	assert(s.chronicle.archived_pages.size() >= 2) # Turn 5 fact is now archived on page 1!

	# Tier-2 Living Dossier still holds the Turn-5 oath
	var dossier := LongMemory.get_dossier(s, "actors", npc)
	assert("silver locket" in dossier)

	# Tier-3 BM25 + entity-tag retrieval at Turn 150 pulls Turn-5 oath right to #1!
	var hits := LongMemory.retrieve(s, "silver locket oath barrow", {"actors": [npc], "site": hub}, 5)
	assert(not hits.is_empty() and int(hits[0].turn) == 5 and "silver locket" in hits[0].text)
	var block := LongMemory.format_recalled_block(s, "locket", {"actors": [npc]})
	assert("[Turn 5 · promise]" in block)
	assert(Campaign.valid(s))
	return true
