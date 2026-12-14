extends RefCounted

# Open-Ended Region Graph, Dynamic Site Expansion, Failure-Forward Quest Engine
# & Offscreen Faction Simulation. Zero hardcoded 4-site or 4-exit caps.

const Entities = preload("res://engine/entities.gd")
const Prefabs = preload("res://engine/prefabs.gd")
const Effects = preload("res://game/effects.gd")
const Schedules = preload("res://game/schedules.gd")
const LongMemory = preload("res://engine/long_memory.gd")

static func _ensure_graph(s: Dictionary) -> void:
	if not s.get("region_graph") is Dictionary:
		s.region_graph = {"edges": {}} # site_id -> Array of {"to": site_id, "hours": int, "danger": int}

static func link_sites(s: Dictionary, a: String, b: String, travel_hours := 2, danger := 1) -> bool:
	_ensure_graph(s)
	if a not in s.sites or b not in s.sites or a == b:
		return false
	for pair in [[a, b], [b, a]]:
		var src: String = pair[0]
		var dst: String = pair[1]
		if src not in s.region_graph.edges:
			s.region_graph.edges[src] = []
		var exists := false
		for e in s.region_graph.edges[src]:
			if e.to == dst:
				exists = true
				break
		if not exists:
			s.region_graph.edges[src].append({"to": dst, "hours": maxi(1, travel_hours), "danger": clampi(danger, 0, 5)})
	return true

static func neighbors(s: Dictionary, site_id: String) -> Array:
	_ensure_graph(s)
	return s.region_graph.edges.get(site_id, [])

# Session-Zero Region Seeding: 1 hub + 4-6 regional landmarks + 3+ factions + emergent quest.
static func seed_region(s: Dictionary, models = null) -> Dictionary:
	_ensure_graph(s)
	var title: String = str(s.get("title", "The Frontier"))
	var seeder_guide: String = str(s.get("preset", {}).get("roles", {}).get("world_seeder", ""))
	var proposal := {}
	if models:
		var prompt := """Session-Zero Region Seeder.
Instructions: %s
Campaign: %s
Return ONLY JSON:
{"hub":{"name":"...","prefab":"tavern_hearth|market_plaza","description":"..."},
 "landmarks":[{"name":"...","prefab":"watchtower|crypt_wing|forest_crossroads|bandit_camp|harbor_dock|ancient_ruins|temple_nave|cliff_pass","description":"...","hours":2,"danger":2}],
 "factions":[{"id":"...","name":"...","goal":"...","power":3,"clock_max":4}],
 "quest":{"id":"...","title":"...","summary":"...","leads":["..."]}}""" % [seeder_guide, title]
		var raw = await models.structured(prompt)
		if raw is Dictionary and raw.get("hub") is Dictionary and raw.get("landmarks") is Array and raw.landmarks.size() >= 4:
			proposal = raw

	if proposal.is_empty():
		proposal = {
			"hub": {"name": "%s Crossroad Inn" % title, "prefab": "tavern_hearth", "description": "Timber beams, hearthsmoke, and travelers trading rumors."},
			"landmarks": [
				{"name": "North Ridge Watchtower", "prefab": "watchtower", "description": "A weathered beacon overlooking the valley.", "hours": 3, "danger": 2},
				{"name": "Sunken Barrow Crypt", "prefab": "crypt_wing", "description": "Moss-choked flagstones descending beneath old roots.", "hours": 4, "danger": 3},
				{"name": "Saltmarsh Harbor", "prefab": "harbor_dock", "description": "Tarred piers where smugglers unload after dusk.", "hours": 2, "danger": 2},
				{"name": "Thornwood Crossroads", "prefab": "forest_crossroads", "description": "A forked mud track beneath dark pines.", "hours": 2, "danger": 1},
				{"name": "Red Fang Encampment", "prefab": "bandit_camp", "description": "Canvas tents and sharpened stakes behind a creek.", "hours": 5, "danger": 4}
			],
			"factions": [
				{"id": "watch", "name": "Frontier Watch", "goal": "Hold the roads and collect tolls.", "power": 3, "clock_max": 4},
				{"id": "syndicate", "name": "Red Ledger Syndicate", "goal": "Control smuggling through the harbor.", "power": 3, "clock_max": 4},
				{"id": "raiders", "name": "Red Fang Raiders", "goal": "Seize the North Ridge Watchtower.", "power": 4, "clock_max": 3}
			],
			"quest": {
				"id": "quest_opening",
				"title": "Shadows Over %s" % title,
				"summary": "Uncover who is arming the raiders along the valley roads.",
				"leads": ["Question locals at the hub.", "Investigate North Ridge Watchtower or Saltmarsh Harbor."]
			}
		}

	var hub_pf: String = str(proposal.hub.get("prefab", "tavern_hearth"))
	if hub_pf not in Prefabs.PREFABS:
		hub_pf = "tavern_hearth"
	var hub_id := Prefabs.populate_prefab(s, hub_pf, {
		"name": str(proposal.hub.get("name", "Hub")),
		"description": str(proposal.hub.get("description", ""))
	})
	s.active_site = hub_id
	var landmark_ids := []
	for lm in proposal.landmarks.slice(0, 6):
		var pf: String = str(lm.get("prefab", "forest_crossroads"))
		if pf not in Prefabs.PREFABS:
			pf = "forest_crossroads"
		var lid := Prefabs.populate_prefab(s, pf, {
			"name": str(lm.get("name", "Landmark")),
			"description": str(lm.get("description", ""))
		})
		if not lid.is_empty():
			link_sites(s, hub_id, lid, int(lm.get("hours", 2)), int(lm.get("danger", 2)))
			landmark_ids.append(lid)

	# Register factions & assign home sites
	var idx := 0
	for fac in proposal.get("factions", []).slice(0, 5):
		var fid: String = str(fac.get("id", "fac_" + str(idx))).to_snake_case()
		var home: String = landmark_ids[idx % landmark_ids.size()] if not landmark_ids.is_empty() else hub_id
		s.factions[fid] = {
			"id": fid,
			"name": str(fac.get("name", fid.capitalize())),
			"goal": str(fac.get("goal", "")),
			"standing": 0,
			"power": clampi(int(fac.get("power", 3)), 1, 5),
			"clock": 0,
			"clock_max": clampi(int(fac.get("clock_max", 4)), 2, 8),
			"sites": [home],
			"target_site": landmark_ids[(idx + 1) % landmark_ids.size()] if landmark_ids.size() > 1 else hub_id
		}
		idx += 1

	# Register initial emergent quest
	var q: Dictionary = proposal.get("quest", {})
	if not q.is_empty():
		var qid: String = str(q.get("id", "quest_opening"))
		s.quests[qid] = {
			"id": qid,
			"title": str(q.get("title", "Opening Thread")),
			"status": "active",
			"giver_actor_id": "",
			"public_summary": str(q.get("summary", "")),
			"leads": q.get("leads", []).duplicate(),
			"history": ["Campaign opened at %s." % s.sites[hub_id].name]
		}
	return {"hub_id": hub_id, "landmarks": landmark_ids, "factions": s.factions.keys()}

# Unbounded dynamic expansion: no 4-site or 4-exit cap.
static func expand_region(s: Dictionary, from_site_id: String, spec: Dictionary) -> String:
	if from_site_id not in s.sites:
		return ""
	var pf: String = str(spec.get("prefab", "ancient_ruins"))
	var new_id := ""
	if pf == "custom":
		new_id = Prefabs.synthesize_custom_site(s, spec)
	else:
		if pf not in Prefabs.PREFABS:
			pf = "ancient_ruins"
		new_id = Prefabs.populate_prefab(s, pf, spec)
	if new_id.is_empty():
		return ""
	link_sites(s, from_site_id, new_id, int(spec.get("hours", 2)), int(spec.get("danger", 2)))
	LongMemory.record_fact(s, "discovery", "New route opened from %s to %s." % [s.sites[from_site_id].name, s.sites[new_id].name], {"site": new_id})
	return new_id

# Failure-Forward Quest Branching when a quest-giver dies (never deadlocks).
static func on_actor_killed(s: Dictionary, actor_id: String) -> Array:
	var updated := []
	var name: String = str(s.actors[actor_id].name) if actor_id in s.actors else actor_id
	for qid in s.quests:
		var q: Dictionary = s.quests[qid]
		if q.get("status") == "active" and str(q.get("giver_actor_id", "")) == actor_id:
			var note := "%s was killed before the contract concluded; seek clues on their remains or a rival faction." % name
			q.history.append(note)
			q.leads.append("Search %s's remains or approach a rival faction." % name)
			LongMemory.record_fact(s, "quest", note, {"actors": [actor_id], "quests": [qid], "notable": true})
			updated.append(qid)
	return updated

# Offscreen Faction Simulation: advances clocks, shifts real site control, spreads rumors.
static func advance_offscreen_factions(s: Dictionary, ticks := 1) -> Array:
	var events := []
	for fid in s.factions:
		var f: Dictionary = s.factions[fid]
		f.clock = int(f.get("clock", 0)) + ticks
		var cmax := maxi(2, int(f.get("clock_max", 4)))
		if int(f.clock) >= cmax:
			f.clock = 0
			var target_site: String = str(f.get("target_site", ""))
			if not target_site.is_empty() and target_site in s.sites:
				if target_site not in f.sites:
					# Remove from previous faction owner
					for other_fid in s.factions:
						if other_fid != fid and target_site in s.factions[other_fid].sites:
							s.factions[other_fid].sites.erase(target_site)
					f.sites.append(target_site)
				var msg := "%s completed an offscreen agenda and seized control of %s." % [f.name, s.sites[target_site].name]
				LongMemory.record_fact(s, "faction", msg, {"site": target_site, "factions": [fid], "notable": true})
				events.append({"faction_id": fid, "site_id": target_site, "text": msg})
	return events

static func travel_between(s: Dictionary, actor_id: String, to_site_id: String, rng: RandomNumberGenerator) -> Dictionary:
	if actor_id not in s.actors or to_site_id not in s.sites:
		return {"ok": false, "error": "invalid_target"}
	var from_id: String = str(s.actors[actor_id].site_id)
	var edge := {}
	for e in neighbors(s, from_id):
		if e.to == to_site_id:
			edge = e
			break
	if edge.is_empty():
		return {"ok": false, "error": "no_route"}
	var hours := int(edge.hours)
	Effects._advance_clock(s, hours * 60)
	for pid in s.party_ids:
		if pid in s.actors and s.actors[pid].alive and not s.actors[pid].in_camp:
			s.actors[pid].site_id = to_site_id
	s.active_site = to_site_id
	Schedules.sync_schedules(s)
	var faction_events := advance_offscreen_factions(s, maxi(1, floori(hours / 2.0)))
	var road_encounter := rng.randi_range(1, 10) <= int(edge.danger)
	return {
		"ok": true,
		"site_id": to_site_id,
		"hours": hours,
		"road_encounter": road_encounter,
		"faction_events": faction_events
	}
