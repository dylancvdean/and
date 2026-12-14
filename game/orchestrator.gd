extends RefCounted

# Inference Pipeline v2 & Turn Orchestrator.
# Collapses turn resolution into 2 primary LLM calls:
#   1. Single Instruct Turn-Plan call -> deterministic host execution via Effects
#   2. Single Base Narration call with byte-stable KV-cache prefix & SSE streaming
# Supports 4 per-campaign runtime-switchable grounding modes.

const Campaign = preload("res://game/campaign.gd")
const Entities = preload("res://engine/entities.gd")
const Effects = preload("res://game/effects.gd")

static func set_grounding_mode(s: Dictionary, mode: String) -> bool:
	if mode not in Campaign.GROUNDING_MODES:
		return false
	s.grounding_mode = mode
	return true

# Byte-stable KV-cache prefix: depends ONLY on preset narrator prompt, campaign title,
# and static site header. Changing turn numbers, HP, or journal deltas NEVER enter here.
static func stable_prefix(s: Dictionary, site_id: String) -> String:
	var guide: String = str(s.get("preset", {}).get("roles", {}).get("dm_narrator", ""))
	var site: Dictionary = s.sites.get(site_id, {})
	return "DM Guide: %s\nCampaign: %s\nLocation: %s (%s)\nSetting: %s\n" % [
		guide,
		str(s.get("title", "")),
		str(site.get("name", "")),
		"Indoors" if site.get("indoors", false) else "Outdoors",
		str(site.get("description", ""))
	]

static func _turn_delta(s: Dictionary, site_id: String, actor_id: String, player_input: String, table_summary: String) -> String:
	var present := PackedStringArray()
	for aid in Entities.actors_at_site(s, site_id, false):
		var a: Dictionary = s.actors[aid]
		present.append("%s (%s)" % [a.name, a.disposition])
	var recent := "\n".join(s.get("journal", []).slice(-3))
	var actor_name: String = str(s.actors[actor_id].name) if actor_id in s.actors else "Player"
	return "\nPresent: %s\nRecent:\n%s\n%s: %s\nTable: %s\nDM: " % [
		", ".join(present), recent, actor_name, player_input, table_summary
	]

static func build_turn_plan_prompt(s: Dictionary, actor_id: String, player_input: String, compact := false) -> String:
	var actor: Dictionary = s.actors[actor_id]
	var site_id: String = str(actor.site_id)
	var site: Dictionary = s.sites.get(site_id, {})
	var planner_guide: String = str(s.get("preset", {}).get("roles", {}).get("rules_planner", ""))
	var actors_view := []
	for aid in Entities.actors_at_site(s, site_id, true):
		var a: Dictionary = s.actors[aid]
		actors_view.append({"id": aid, "name": a.name, "alive": a.alive, "disposition": a.disposition, "at": a.at, "merchant": a.merchant != null})
	var props_view := []
	for pid in site.get("props", {}):
		var p: Dictionary = site.props[pid]
		props_view.append({"id": pid, "label": p.label, "at": p.at, "locked": int(p.locked_dc) > 0, "open": p.open, "lit": p.lit})
	var ops_list: Array = ["transfer_item", "transfer_gold", "set_prop_state", "shift_disposition", "start_combat", "record_fact"] if compact else Effects.VALID_OPS
	return """Rules & Turn Planner.
Instructions: %s
Actor: %s (%s, gold=%d gp)
Site: %s
Actors here: %s
Props here: %s
Allowed ops: %s
Return ONLY JSON: {"intent":"...","clarification":null,"checks":[{"actor":"%s","kind":"skill|contested|save","skill":"...","dc_tier":"trivial|easy|medium|hard|very_hard","rule_of_cool":"","risk":"none|minor|moderate"}],"on_success":[...],"on_failure":[...]}.
Player: %s""" % [
		planner_guide, actor.name, actor_id, int(actor.gold_gp),
		str(site.get("name", "")), JSON.stringify(actors_view), JSON.stringify(props_view),
		JSON.stringify(ops_list), actor_id, player_input
	]

static func is_high_stakes(exec_res: Dictionary) -> bool:
	if not exec_res.get("ok", false):
		return false
	for c in exec_res.get("checks", []):
		if int(c.get("mishap_dmg", 0)) > 0 or c.get("critical", false) or c.get("fumble", false):
			return true
	var applied: Array = exec_res.get("applied", [])
	if applied.size() >= 2:
		return true
	var summary: String = str(exec_res.get("summary", ""))
	for kw in ["Combat begins", "Combat ends", "Quest updated", "joins the company", "Witnesses raise the alarm", "shatters"]:
		if kw in summary:
			return true
	return false

static func deterministic_defect(s: Dictionary, prose: String) -> String:
	var clean := prose.strip_edges()
	if clean.length() < 8:
		return "short"
	var rx := RegEx.new()
	rx.compile("(?i)\\b(\\d+/\\d+\\s*hp|dc\\s*\\d+|ac\\s*\\d+|d20)\\b")
	if rx.search(clean) != null:
		return "mech_leak"
	for phrase in ["as an ai", "i cannot", "certainly!", "here is what happens"]:
		if clean.to_lower().find(phrase) >= 0:
			return "assistant_leak"
	var recent: Array = s.get("journal", []).slice(-4)
	for entry in recent:
		if str(entry).ends_with("DM: " + clean):
			return "repeat"
	return ""

static func _review_grounding(models, table_summary: String, player_input: String, prose: String) -> bool:
	if not models:
		return true
	var review = await models.structured("""Verify this DM narration against the authoritative Table outcome. Reject claims of unapproved items, kills, unlocked doors, or state changes not in Table. Return ONLY {"grounded":true} or {"grounded":false}.
Table: %s
Player: %s
Draft: %s""" % [table_summary, player_input, prose])
	return review is Dictionary and review.get("grounded") is bool and review.grounded

static func _generate_narration(models, prompt: String, stream: bool, on_chunk: Callable) -> String:
	if not models:
		return ""
	if stream and models.has_method("stream_generate"):
		return await models.stream_generate(false, prompt, on_chunk)
	var text: String = await models.generate(false, prompt)
	if stream and on_chunk.is_valid() and not text.is_empty():
		on_chunk.call(text)
	return text

static func run_turn(s: Dictionary, actor_id: String, player_input: String, models, rng: RandomNumberGenerator, on_chunk := Callable(), compact_schema := false) -> Dictionary:
	if actor_id not in s.actors or not s.actors[actor_id].alive:
		return {"ok": false, "error": "invalid_actor"}
	var llm_calls := 0
	var plan := {}
	if models:
		var plan_prompt := build_turn_plan_prompt(s, actor_id, player_input, compact_schema)
		plan = await models.structured(plan_prompt)
		llm_calls += 1
	if not plan is Dictionary or plan.is_empty():
		plan = {"intent": "observe", "checks": [], "effects": []}

	var exec_res := Effects.execute_turn_plan(s, actor_id, plan, rng)
	if not exec_res.get("ok", false):
		return exec_res
	if exec_res.has("clarification"):
		return {"ok": true, "clarification": exec_res.clarification, "llm_calls": llm_calls}

	var site_id: String = str(s.actors[actor_id].site_id)
	var prefix := stable_prefix(s, site_id)
	var delta := _turn_delta(s, site_id, actor_id, player_input, exec_res.summary)
	var full_prompt := prefix + delta
	var mode: String = str(s.get("grounding_mode", "balanced"))
	var high_stakes := is_high_stakes(exec_res)

	var streamed := false
	var grounded := true
	var grounding_flagged := false
	var narration := ""

	if models:
		match mode:
			"stream_fast":
				streamed = true
				narration = await _generate_narration(models, full_prompt, true, on_chunk)
				llm_calls += 1
				grounded = deterministic_defect(s, narration).is_empty()
			"strict":
				narration = await _generate_narration(models, full_prompt, false, Callable())
				llm_calls += 1
				grounded = deterministic_defect(s, narration).is_empty() and await _review_grounding(models, exec_res.summary, player_input, narration)
				llm_calls += 1
				if not grounded:
					narration = ""
			"stream_async":
				streamed = true
				narration = await _generate_narration(models, full_prompt, true, on_chunk)
				llm_calls += 1
				var det_ok := deterministic_defect(s, narration).is_empty()
				var rev_ok := det_ok and await _review_grounding(models, exec_res.summary, player_input, narration)
				llm_calls += 1
				grounded = rev_ok
				grounding_flagged = not rev_ok
			_: # "balanced" default
				if high_stakes:
					narration = await _generate_narration(models, full_prompt, false, Callable())
					llm_calls += 1
					grounded = deterministic_defect(s, narration).is_empty() and await _review_grounding(models, exec_res.summary, player_input, narration)
					llm_calls += 1
					if not grounded:
						narration = ""
				else:
					streamed = true
					narration = await _generate_narration(models, full_prompt, true, on_chunk)
					llm_calls += 1
					grounded = deterministic_defect(s, narration).is_empty()

	var actor_name: String = str(s.actors[actor_id].name)
	var entry := "%s: %s\nTable: %s" % [actor_name, player_input, exec_res.summary]
	if not narration.is_empty():
		entry += "\nDM: " + narration
	s.turn = int(s.get("turn", 0)) + 1
	s.journal.append(entry)

	return {
		"ok": true,
		"turn": s.turn,
		"execution": exec_res,
		"narration": narration,
		"streamed": streamed,
		"grounded": grounded,
		"grounding_flagged": grounding_flagged,
		"high_stakes": high_stakes,
		"grounding_mode": mode,
		"prefix_hash": prefix.sha256_text(),
		"llm_calls": llm_calls
	}
