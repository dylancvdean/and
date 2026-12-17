extends RefCounted

# Multi-NPC Phase Schedules & Per-NPC Relationship / Memory Dossiers.
# Synchronizes NPC locations, facing, and shop/door locks with `s.clock`.

const PHASES = ["dawn", "day", "dusk", "night"]

static func phase_for_hour(hour: int) -> String:
	var h := posmod(hour, 24)
	if h >= 5 and h < 9:
		return "dawn"
	if h >= 9 and h < 17:
		return "day"
	if h >= 17 and h < 21:
		return "dusk"
	return "night"

static func current_phase(s: Dictionary) -> String:
	return phase_for_hour(int(s.get("clock", {}).get("hour", 9)))

# Syncs every alive NPC's position, facing, activity, and optional shop portal lock
# with the current time-of-day phase.
static func sync_schedules(s: Dictionary) -> Array:
	var phase := current_phase(s)
	var moved := []
	for aid in s.get("actors", {}):
		var actor: Dictionary = s.actors[aid]
		if not actor.get("alive", true) or actor.get("control") != "npc":
			continue
		var sched: Array = actor.get("schedule", [])
		if sched.is_empty():
			continue
		var slot := {}
		for entry in sched:
			if entry is Dictionary and str(entry.get("phase", "")) == phase:
				slot = entry
				break
		if slot.is_empty():
			continue
		var target_site: String = str(slot.get("site_id", actor.site_id))
		var target_hex: int = int(slot.get("at", actor.at))
		if target_site in s.sites:
			var changed: bool = actor.site_id != target_site or int(actor.at) != target_hex
			actor.site_id = target_site
			actor.at = target_hex
			if slot.has("facing"):
				actor.facing = clampi(int(slot.facing), 0, 5)
			actor.activity = str(slot.get("activity", ""))
			if changed:
				moved.append({"actor_id": aid, "site_id": target_site, "at": target_hex, "phase": phase})
		# Optional shop door / portal locking on schedule transition
		if slot.has("lock_portal"):
			var lock_spec = slot.lock_portal
			if lock_spec is Dictionary:
				var lsite: String = str(lock_spec.get("site_id", ""))
				var lpid: String = str(lock_spec.get("portal_id", ""))
				var should_lock: bool = bool(lock_spec.get("locked", true))
				var dc: int = maxi(10, int(lock_spec.get("dc", 14)))
				if lsite in s.sites and lpid in s.sites[lsite].portals:
					s.sites[lsite].portals[lpid].locked_dc = dc if should_lock else 0
	return moved

static func ensure_dossier(s: Dictionary, npc_id: String) -> Dictionary:
	if npc_id not in s.actors:
		return {}
	var actor: Dictionary = s.actors[npc_id]
	if not actor.get("memory") is Dictionary:
		actor.memory = {
			"exchanges": [],
			"promises": [],
			"known_facts": [],
			"secrets_revealed": false
		}
	if not actor.get("rapport") is Dictionary:
		actor.rapport = {}
	return actor.memory

static func record_exchange(s: Dictionary, npc_id: String, actor_id: String, asked: String, reply: String) -> void:
	var mem := ensure_dossier(s, npc_id)
	if mem.is_empty():
		return
	mem.exchanges.append({
		"turn": int(s.get("turn", 0)),
		"actor_id": actor_id,
		"asked": asked.strip_edges().left(160),
		"reply": reply.strip_edges().left(280)
	})
	if mem.exchanges.size() > 8:
		mem.exchanges = mem.exchanges.slice(-8)

static func reveal_npc_secret(s: Dictionary, npc_id: String) -> String:
	var mem := ensure_dossier(s, npc_id)
	var secret_rec: Dictionary = s.get("secrets", {}).get("npcs", {}).get(npc_id, {})
	if secret_rec.is_empty():
		return ""
	mem.secrets_revealed = true
	return str(secret_rec.get("secret", ""))

static func elapsed_minutes(s: Dictionary) -> int:
	var turn := int(s.get("turn", 0))
	if not s.has("clock_turn"):
		return 480 + turn * 10
	return int(s.clock_minutes) + maxi(0, turn - int(s.clock_turn)) * 10
