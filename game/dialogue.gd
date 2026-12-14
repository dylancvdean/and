extends RefCounted

# BG3-Style Dialogue Engine with Dynamic Tagged Angles, Inline 5e Skill Checks,
# Secret Reveals, Seamless Grid-Combat Escalation & Companion Interjections.

const Entities = preload("res://engine/entities.gd")
const Effects = preload("res://game/effects.gd")
const Schedules = preload("res://game/schedules.gd")
const CompanionAI = preload("res://game/companion_ai.gd")
const Crime = preload("res://game/crime.gd")

static func _primary_class(actor: Dictionary) -> String:
	var classes: Array = actor.get("sheet", {}).get("classes", [])
	return str(classes[0].get("id", "fighter")).capitalize() if not classes.is_empty() else "Fighter"

static func _default_angles(actor: Dictionary, npc: Dictionary) -> Array:
	var cls := _primary_class(actor)
	var angles := [
		{"id": "persuade", "tag": "[Persuasion]", "skill": "persuasion", "dc_tier": "medium", "text": "Appeal to %s's better judgment." % npc.name},
		{"id": "insight", "tag": "[Insight]", "skill": "insight", "dc_tier": "easy", "text": "Read %s's posture and tone for what they're hiding." % npc.name},
		{"id": "class_angle", "tag": "[%s]" % cls, "skill": "intimidation" if cls in ["Fighter", "Barbarian", "Paladin"] else "arcana", "dc_tier": "medium", "text": "Lean on your training as a %s." % cls}
	]
	return angles

static func start_dialogue(s: Dictionary, actor_id: String, npc_id: String, models = null) -> Dictionary:
	if actor_id not in s.actors or npc_id not in s.actors:
		return {"ok": false, "error": "invalid_actor"}
	var actor: Dictionary = s.actors[actor_id]
	var npc: Dictionary = s.actors[npc_id]
	if not actor.alive or not npc.alive or npc.site_id != actor.site_id:
		return {"ok": false, "error": "unavailable"}
	var dossier := Schedules.ensure_dossier(s, npc_id)
	var angles := _default_angles(actor, npc)
	var greeting := "%s eyes you across the room." % npc.name
	if models:
		var voice_guide: String = str(s.get("preset", {}).get("roles", {}).get("npc_voices", ""))
		var prompt := """Generate an opening greeting and 2-3 BG3-style tactical dialogue angles for the player.
Voice guide: %s
NPC: %s (disposition=%s, bio=%s, prior exchanges=%d)
Player: %s (%s %s)
Return ONLY JSON: {"greeting":"1-2 sentences","angles":[{"id":"...","tag":"[Skill or Class]","skill":"persuasion|deception|intimidation|insight|arcana|history|religion","dc_tier":"easy|medium|hard","text":"..."}]}.""" % [
			voice_guide, npc.name, npc.disposition, npc.bio, dossier.exchanges.size(),
			actor.name, actor.species, _primary_class(actor)
		]
		var proposed = await models.structured(prompt)
		if proposed is Dictionary:
			if not str(proposed.get("greeting", "")).strip_edges().is_empty():
				greeting = str(proposed.greeting).strip_edges().left(320)
			if proposed.get("angles") is Array and proposed.angles.size() >= 2:
				var valid_angles := []
				for a in proposed.angles.slice(0, 3):
					if a is Dictionary and not str(a.get("text", "")).is_empty():
						valid_angles.append({
							"id": str(a.get("id", "opt_" + str(valid_angles.size()))),
							"tag": str(a.get("tag", "[Dialogue]")),
							"skill": str(a.get("skill", "")).to_lower(),
							"dc_tier": str(a.get("dc_tier", "medium")),
							"text": str(a.text).strip_edges().left(160)
						})
				if valid_angles.size() >= 2:
					angles = valid_angles
	return {
		"ok": true,
		"npc_id": npc_id,
		"npc_name": npc.name,
		"disposition": npc.disposition,
		"rapport": int(npc.get("rapport", {}).get(actor_id, 0)),
		"greeting": greeting,
		"angles": angles
	}

static func speak(
	s: Dictionary,
	actor_id: String,
	npc_id: String,
	player_text: String,
	models,
	rng: RandomNumberGenerator,
	chosen_angle := {},
	moral_tag := ""
) -> Dictionary:
	if actor_id not in s.actors or npc_id not in s.actors:
		return {"ok": false, "error": "invalid_actor"}
	var actor: Dictionary = s.actors[actor_id]
	var npc: Dictionary = s.actors[npc_id]
	if not actor.alive or not npc.alive or npc.site_id != actor.site_id:
		return {"ok": false, "error": "unavailable"}

	var plan := {}
	if not chosen_angle.is_empty() and not str(chosen_angle.get("skill", "")).is_empty():
		var sk: String = str(chosen_angle.skill).to_lower()
		var tier: String = str(chosen_angle.get("dc_tier", "medium"))
		var on_ok := [{"op": "shift_rapport", "actor": npc_id, "delta": 1}]
		var on_fail := [{"op": "shift_rapport", "actor": npc_id, "delta": -1}]
		if sk == "intimidation":
			var allies := Crime._allied_guards(s, npc_id)
			on_fail = [
				{"op": "shift_disposition", "actor": npc_id, "delta": -2},
				{"op": "start_combat", "aggressors": allies}
			]
		plan = {
			"intent": "dialogue_" + sk,
			"checks": [{"actor": actor_id, "kind": "skill", "skill": sk, "dc_tier": tier}],
			"on_success": on_ok,
			"on_failure": on_fail
		}
	elif models:
		var secret_rec: Dictionary = s.get("secrets", {}).get("npcs", {}).get(npc_id, {})
		var prompt := """Dialogue Rules Planner.
NPC: %s (%s, disposition=%s, inventory=%s, has_secret=%s)
Player: %s (%s) says: "%s"
If the player attempts Persuasion, Deception, Intimidation, Insight, or a lore check, return a Turn-Plan JSON with checks + on_success/on_failure effects (e.g. transfer_item, shift_rapport, shift_disposition, start_combat, record_fact). Otherwise return {"intent":"chat","checks":[],"effects":[]}.""" % [
			npc.name, npc_id, npc.disposition, JSON.stringify(npc.inventory), str(not secret_rec.is_empty()),
			actor.name, actor_id, player_text
		]
		var proposed = await models.structured(prompt)
		if proposed is Dictionary and not proposed.is_empty():
			plan = proposed
	if plan.is_empty():
		plan = {"intent": "chat", "checks": [], "effects": []}

	var exec_res := Effects.execute_turn_plan(s, actor_id, plan, rng)
	var revealed_secret := ""
	if exec_res.get("checks", []).size() > 0 and exec_res.get("all_passed", false):
		revealed_secret = Schedules.reveal_npc_secret(s, npc_id)

	var reply := ""
	if models:
		var voice_guide: String = str(s.get("preset", {}).get("roles", {}).get("npc_voices", ""))
		var secret_hint := "\nSecret now revealed: " + revealed_secret if not revealed_secret.is_empty() else ""
		var prompt := """NPC Dialogue Reply.
Voice guide: %s
NPC: %s (disposition=%s).%s
%s says: %s
Table outcome: %s
%s: """ % [voice_guide, npc.name, npc.disposition, secret_hint, actor.name, player_text, exec_res.summary, npc.name]
		reply = (await models.generate(false, prompt)).strip_edges().left(360)
	if reply.is_empty():
		if not revealed_secret.is_empty():
			reply = "Fine—keep your voice down. %s" % revealed_secret
		elif s.has("combat_active"):
			reply = "Enough! Guards, cut them down!"
		else:
			reply = "I hear you, %s." % actor.name

	Schedules.record_exchange(s, npc_id, actor_id, player_text, reply)
	var interjections := []
	if not moral_tag.is_empty():
		interjections = await CompanionAI.interject(s, actor_id, "%s told %s: %s -> %s" % [actor.name, npc.name, player_text, reply], moral_tag, models)

	return {
		"ok": true,
		"npc_id": npc_id,
		"npc_name": npc.name,
		"execution": exec_res,
		"revealed_secret": revealed_secret,
		"reply": reply,
		"combat_started": s.has("combat_active") and not s.combat_active.is_empty(),
		"interjections": interjections
	}
