extends RefCounted

# Clean v5 Campaign State Root & Public Projection.
# Zero legacy Lantern Reach coupling: all campaigns run on unified entities,
# editable 5-role prompt presets, and host-private DM secrets.

const Entities = preload("res://engine/entities.gd")
const Items = preload("res://rules/items.gd")

const VERSION = 5
const GROUNDING_MODES = ["balanced", "stream_async", "stream_fast", "strict"]
const PRESET_ROLES = ["dm_narrator", "rules_planner", "world_seeder", "npc_voices", "offscreen_sim"]

static func default_preset() -> Dictionary:
	return {
		"name": "Dark Fantasy Sandbox",
		"roles": {
			"dm_narrator": "Write grounded, sensory tabletop DM prose—iron, mud, candlelight, consequence. Never sound like an assistant.",
			"rules_planner": "Translate player intent into fair 5e checks and host-validated atomic effects. Honor creative plans.",
			"world_seeder": "Seed a cohesive region with multi-NPC scenes, conflicting factions, and hidden DM secrets.",
			"npc_voices": "Give every NPC and companion a distinct cadence, motive, and memory of prior exchanges.",
			"offscreen_sim": "Advance faction agendas realistically while time passes and propagate rumors across the region."
		}
	}

static func new_campaign(title: String, preset := {}, grounding_mode := "balanced") -> Dictionary:
	var mode := grounding_mode if grounding_mode in GROUNDING_MODES else "balanced"
	var cfg := default_preset() if preset.is_empty() else preset.duplicate(true)
	return {
		"version": VERSION,
		"next_id": 1,
		"title": title.strip_edges().left(80),
		"preset": cfg,
		"grounding_mode": mode,
		"secrets": {
			"factions": [],
			"npcs": {},
			"clues": [],
			"notes": ""
		},
		"clock": {"day": 1, "hour": 9, "minute": 0},
		"turn": 0,
		"active_site": "",
		"actors": {},
		"party_ids": [],
		"camp_ids": [],
		"items": {},
		"sites": {},
		"factions": {},
		"quests": {},
		"chronicle": {"version": 3, "next": 1, "facts": []},
		"journal": [],
		"pages": [],
		"summary": "",
		"summary_turn": 0,
		"claims": {}
	}

static func add_site(s: Dictionary, spec: Dictionary) -> String:
	var sid: String = str(spec.get("id", ""))
	if sid.is_empty():
		sid = Entities.next_id(s, "site")
	if sid in s.sites:
		return ""
	var site := {
		"id": sid,
		"name": str(spec.get("name", "Unnamed Location")).strip_edges().left(64),
		"description": str(spec.get("description", "")).strip_edges().left(400),
		"prefab": str(spec.get("prefab", "")),
		"indoors": bool(spec.get("indoors", false)),
		"biome": str(spec.get("biome", "temperate")),
		"lighting": str(spec.get("lighting", "daylight")),
		"props": {},
		"portals": {},
		"surfaces": {},
		"seen": []
	}
	s.sites[sid] = site
	if s.active_site.is_empty():
		s.active_site = sid
	return sid

static func valid(s: Dictionary) -> bool:
	if not s is Dictionary or int(s.get("version", 0)) != VERSION:
		return false
	if str(s.get("title", "")).is_empty():
		return false
	if str(s.get("grounding_mode", "")) not in GROUNDING_MODES:
		return false
	var preset = s.get("preset")
	if not preset is Dictionary or not preset.get("roles") is Dictionary:
		return false
	for role in PRESET_ROLES:
		if not preset.roles.get(role) is String:
			return false
	var clock = s.get("clock")
	if not clock is Dictionary or int(clock.get("day", 0)) < 1 or int(clock.get("hour", -1)) not in range(0, 24) or int(clock.get("minute", -1)) not in range(0, 60):
		return false
	if not s.get("secrets") is Dictionary:
		return false
	if not s.active_site.is_empty() and s.active_site not in s.sites:
		return false
	return Entities.valid_entities(s)

static func snapshot(s: Dictionary, viewer_actor_id := "") -> Dictionary:
	var site_id := str(s.active_site)
	if not viewer_actor_id.is_empty() and viewer_actor_id in s.actors:
		var viewer: Dictionary = s.actors[viewer_actor_id]
		if not viewer.in_camp and viewer.site_id in s.sites:
			site_id = str(viewer.site_id)
	var site: Dictionary = s.sites.get(site_id, {})
	var visible_actors := {}
	for aid in Entities.actors_at_site(s, site_id, true):
		var a: Dictionary = s.actors[aid].duplicate(true)
		a.ac = Items.armor_class(a, s.items)
		a.carry_weight = Items.carry_weight(a, s.items)
		a.carry_capacity = Items.carry_capacity(a)
		a.encumbered = Items.is_encumbered(a, s.items)
		visible_actors[aid] = a
	var visible_portals := {}
	for pid in site.get("portals", {}):
		var portal: Dictionary = site.portals[pid]
		if portal.get("discovered", true):
			visible_portals[pid] = portal.duplicate(true)
	var visible_props := {}
	for pid in site.get("props", {}):
		var prop: Dictionary = site.props[pid].duplicate(true)
		if int(prop.get("locked_dc", 0)) > 0 and not prop.get("open", false):
			prop.contents = []
			prop.gold_gp = 0
		visible_props[pid] = prop
	# Explicitly exclude host-only `secrets` from the client projection.
	return {
		"version": VERSION,
		"title": s.title,
		"grounding_mode": s.grounding_mode,
		"clock": s.clock.duplicate(),
		"turn": s.turn,
		"site_id": site_id,
		"site": {
			"id": site.get("id", ""),
			"name": site.get("name", ""),
			"description": site.get("description", ""),
			"prefab": site.get("prefab", ""),
			"indoors": site.get("indoors", false),
			"lighting": site.get("lighting", "daylight"),
			"props": visible_props,
			"portals": visible_portals,
			"surfaces": site.get("surfaces", {}).duplicate(true)
		},
		"actors": visible_actors,
		"party_ids": s.party_ids.duplicate(),
		"camp_ids": s.camp_ids.duplicate(),
		"items": s.items.duplicate(true),
		"journal": s.journal.slice(-32),
		"summary": s.summary
	}
