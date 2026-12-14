extends RefCounted

# Proactive AI-Voiced Companions.
# Replaces hardcoded 1-liners with AI-orchestrated roadside & camp dialogue,
# contextual 1-line interjections during key NPC scenes, expanded moral approval,
# and approval-gated personal companion quest threads.

const Entities = preload("res://engine/entities.gd")

const MORAL_REACTIONS = {
	"mercy":        {"default": 1,  "cleric": 2, "paladin": 2, "druid": 1, "rogue": 0},
	"cruelty":      {"default": -2, "paladin": -3, "cleric": -2, "warlock": 1, "rogue": 0},
	"theft":        {"default": -1, "paladin": -2, "rogue": 2, "bard": 1},
	"honesty":      {"default": 1,  "paladin": 2, "monk": 2, "rogue": -1},
	"aid":          {"default": 1,  "cleric": 2, "paladin": 2, "ranger": 1},
	"betrayal":     {"default": -2, "paladin": -3, "fighter": -2, "warlock": 1},
	"sacrifice":    {"default": 2,  "paladin": 3, "cleric": 2, "rogue": -1},
	"discovery":    {"default": 1,  "wizard": 2, "bard": 2, "ranger": 1},
	"quest_choice": {"default": 1}
}

const QUEST_UNLOCK_THRESHOLD = 4

static func _primary_class(actor: Dictionary) -> String:
	var classes: Array = actor.get("sheet", {}).get("classes", [])
	return str(classes[0].get("id", "fighter")) if not classes.is_empty() else "fighter"

static func ensure_bond(s: Dictionary, companion_id: String, player_id: String) -> Dictionary:
	if not s.get("companion_bonds") is Dictionary:
		s.companion_bonds = {}
	if companion_id not in s.companion_bonds:
		s.companion_bonds[companion_id] = {}
	if player_id not in s.companion_bonds[companion_id]:
		s.companion_bonds[companion_id][player_id] = {
			"approval": 0,
			"memories": [],
			"camp_scene_ready": false,
			"personal_quest_id": ""
		}
	return s.companion_bonds[companion_id][player_id]

static func approval_of(s: Dictionary, companion_id: String, player_id: String) -> int:
	return int(s.get("companion_bonds", {}).get(companion_id, {}).get(player_id, {}).get("approval", 0))

static func _nearby_companions(s: Dictionary, actor_id: String) -> Array:
	if actor_id not in s.actors:
		return []
	var site_id: String = str(s.actors[actor_id].site_id)
	var out := []
	for cid in s.party_ids:
		if cid != actor_id and cid in s.actors:
			var a: Dictionary = s.actors[cid]
			if a.alive and a.control == "companion" and a.site_id == site_id and not a.in_camp:
				out.append(cid)
	return out

static func record_moral_event(s: Dictionary, actor_id: String, tag: String, summary: String) -> Array:
	if tag not in MORAL_REACTIONS or actor_id not in s.actors:
		return []
	var table: Dictionary = MORAL_REACTIONS[tag]
	var shifts := []
	for cid in _nearby_companions(s, actor_id):
		var comp: Dictionary = s.actors[cid]
		var cls := _primary_class(comp)
		var delta: int = int(table.get(cls, table.get("default", 0)))
		if delta == 0:
			continue
		var bond := ensure_bond(s, cid, actor_id)
		bond.approval = clampi(int(bond.approval) + delta, -10, 10)
		bond.memories.append({"turn": int(s.get("turn", 0)), "tag": tag, "summary": summary.strip_edges().left(200)})
		if bond.memories.size() > 8:
			bond.memories = bond.memories.slice(-8)
		var unlocked_quest := ""
		if absi(int(bond.approval)) >= QUEST_UNLOCK_THRESHOLD and str(bond.personal_quest_id).is_empty():
			var qid := "companion_%s" % cid
			bond.personal_quest_id = qid
			bond.camp_scene_ready = true
			if qid not in s.quests:
				var tone := "Trust" if int(bond.approval) > 0 else "Reckoning"
				s.quests[qid] = {
					"id": qid,
					"title": "%s's %s" % [comp.name, tone],
					"status": "active",
					"leads": ["Speak with %s at camp." % comp.name],
					"history": [summary.strip_edges().left(200)]
				}
			unlocked_quest = qid
		shifts.append({
			"companion_id": cid,
			"name": comp.name,
			"delta": delta,
			"approval": int(bond.approval),
			"unlocked_quest": unlocked_quest
		})
	return shifts

# Up to 2 nearby companions with strong opinions deliver a crisp 1-line interjection.
static func interject(s: Dictionary, actor_id: String, scene_context: String, moral_tag := "", models = null) -> Array:
	var nearby := _nearby_companions(s, actor_id)
	if nearby.is_empty():
		return []
	var ranked := []
	for cid in nearby:
		var comp: Dictionary = s.actors[cid]
		var cls := _primary_class(comp)
		var weight := absi(int(MORAL_REACTIONS.get(moral_tag, {}).get(cls, MORAL_REACTIONS.get(moral_tag, {}).get("default", 1))))
		ranked.append({"id": cid, "weight": weight})
	ranked.sort_custom(func(a, b): return a.weight > b.weight)
	var chosen := ranked.slice(0, mini(2, ranked.size()))
	var voice_guide: String = str(s.get("preset", {}).get("roles", {}).get("npc_voices", ""))
	var out := []
	for entry in chosen:
		var cid: String = entry.id
		var comp: Dictionary = s.actors[cid]
		var appr := approval_of(s, cid, actor_id)
		var line := ""
		if models:
			var prompt := """Companion 1-line interjection.
Voice guide: %s
Companion: %s (%s %s, bio: %s, approval toward %s: %d/10)
Moment: %s
Write ONE crisp, in-character sentence (under 25 words) reacting to this moment. No narration or quotes around the whole line.""" % [
				voice_guide, comp.name, comp.species, _primary_class(comp), comp.bio, s.actors[actor_id].name, appr, scene_context
			]
			line = (await models.generate(false, prompt)).strip_edges().left(200)
		if line.is_empty():
			line = "Careful, %s—I've seen how this kind of bargain ends." % s.actors[actor_id].name if appr >= 0 else "Do what you like, %s, just don't expect me to clean it up." % s.actors[actor_id].name
		out.append({"companion_id": cid, "name": comp.name, "approval": appr, "line": line})
	return out

# Full AI-voiced roadside or camp conversation grounded in bio, approval & memories.
static func converse(s: Dictionary, actor_id: String, companion_id: String, player_text: String, models = null, at_camp := false) -> Dictionary:
	if actor_id not in s.actors or companion_id not in s.actors:
		return {"ok": false, "error": "invalid_actor"}
	var comp: Dictionary = s.actors[companion_id]
	if not comp.alive or comp.control != "companion":
		return {"ok": false, "error": "not_companion"}
	var bond := ensure_bond(s, companion_id, actor_id)
	var mem_lines := PackedStringArray()
	for m in bond.memories.slice(-4):
		mem_lines.append(str(m.summary))
	var reply := ""
	if models:
		var voice_guide: String = str(s.get("preset", {}).get("roles", {}).get("npc_voices", ""))
		var setting := "around the campfire during a long rest" if at_camp else "on the road"
		var prompt := """Companion Conversation (%s).
Voice guide: %s
Companion: %s (%s %s). Bio: %s. Approval toward %s: %d/10.
Shared memories: %s
%s: %s
%s: """ % [
			setting, voice_guide, comp.name, comp.species, _primary_class(comp), comp.bio,
			s.actors[actor_id].name, int(bond.approval), "; ".join(mem_lines),
			s.actors[actor_id].name, player_text, comp.name
		]
		reply = (await models.generate(false, prompt)).strip_edges().left(400)
	if reply.is_empty():
		var recall := " I still think about what happened: %s" % mem_lines[mem_lines.size() - 1] if mem_lines.size() > 0 else ""
		reply = "I've got your back, %s.%s" % [s.actors[actor_id].name, recall] if int(bond.approval) >= 0 else "We still have things to settle, %s.%s" % [s.actors[actor_id].name, recall]
	if at_camp:
		bond.camp_scene_ready = false
	return {
		"ok": true,
		"companion_id": companion_id,
		"name": comp.name,
		"approval": int(bond.approval),
		"memories_referenced": Array(mem_lines),
		"reply": reply
	}
