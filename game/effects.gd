extends RefCounted

# Composable Effect Grammar & Host-Validated Turn-Plan Executor.
# Translates Instruct Turn-Plans (checks + on_success / on_failure atomic ops)
# into deterministic v5 state mutations while enforcing absolute host invariants.

const Rules = preload("res://rules/fifth.gd")
const Character = preload("res://rules/fifth_character.gd")
const Items = preload("res://rules/items.gd")
const Entities = preload("res://engine/entities.gd")

const DC_TIERS = {
	"trivial": 5,
	"easy": 10,
	"medium": 13,
	"hard": 16,
	"very_hard": 20
}

const RISK_DICE = {
	"none": [0, 0],
	"minor": [1, 4],
	"moderate": [1, 6],
	"severe": [2, 6]
}

const MAX_IMPROVISED_GP = 10
const MAX_EFFECTS_PER_TURN = 8

const VALID_OPS = [
	# Items & bounded improvisation
	"transfer_item", "drop_item", "pickup_item", "consume_item", "equip_item",
	"transfer_gold", "spawn_common_item",
	# Props & environment
	"set_prop_state", "damage_prop", "create_surface", "clear_surface", "reveal_hidden",
	# Actors, social & combat
	"move_actor", "push_actor", "apply_condition", "remove_condition",
	"shift_rapport", "shift_disposition", "shift_faction",
	"alert_witnesses", "start_combat", "end_combat", "recruit_actor", "open_barter",
	# World & progression
	"advance_time", "unlock_portal", "discover_site", "update_quest", "record_fact"
]

const VALID_CONDITIONS = [
	"Blinded", "Charmed", "Deafened", "Frightened", "Grappled", "Incapacitated",
	"Invisible", "Paralyzed", "Petrified", "Poisoned", "Prone", "Restrained",
	"Stunned", "Unconscious", "Blessed", "Burning", "Chilled", "Surprised"
]

static func _actor_has_key(s: Dictionary, actor_id: String, key_id: String) -> bool:
	if key_id.is_empty() or actor_id not in s.actors:
		return false
	var actor: Dictionary = s.actors[actor_id]
	for iid in actor.inventory:
		if iid == key_id:
			return true
		var inst: Dictionary = s.items.get(iid, {})
		if str(inst.get("key_code", "")) == key_id:
			return true
	return false

static func _sheet_for_check(actor: Dictionary) -> Dictionary:
	var sh: Dictionary = actor.sheet
	return {
		"level": int(sh.level),
		"role": str(sh.classes[0].id) if sh.classes else "fighter",
		"abilities": sh.abilities,
		"skills": sh.proficiencies.skills,
		"saves": sh.proficiencies.saves,
		"conditions": sh.conditions
	}

static func _resolve_check(s: Dictionary, default_actor: String, spec: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var aid: String = str(spec.get("actor", default_actor))
	if aid not in s.actors or not s.actors[aid].alive:
		return {"valid": false, "error": "invalid_actor"}
	var actor: Dictionary = s.actors[aid]
	var kind: String = str(spec.get("kind", "skill"))
	var tier: String = str(spec.get("dc_tier", "medium"))
	var dc: int = int(DC_TIERS.get(tier, 13))
	var roc: String = str(spec.get("rule_of_cool", "")).strip_edges().left(120)
	if not roc.is_empty():
		dc = maxi(5, dc - 2)
	var risk: String = str(spec.get("risk", "none"))
	if risk not in RISK_DICE:
		risk = "none"
	var sh := _sheet_for_check(actor)
	var roll := {}
	if kind == "save":
		var ab: String = str(spec.get("ability", "dex")).to_lower()
		if ab not in Character.ABILITIES:
			ab = "dex"
		roll = Character.save(sh, ab, dc, rng)
	elif kind == "contested":
		var skill: String = str(spec.get("skill", "sleight of hand")).to_lower()
		if skill not in Character.SKILLS:
			skill = "athletics"
		var opp_spec: String = str(spec.get("contested_by", ""))
		var parts := opp_spec.split(":", false)
		var opp_id: String = parts[0] if parts.size() >= 1 else ""
		var opp_skill: String = parts[1].to_lower() if parts.size() >= 2 else "perception"
		if opp_skill not in Character.SKILLS:
			opp_skill = "perception"
		if opp_id in s.actors and s.actors[opp_id].alive:
			var opp_sh := _sheet_for_check(s.actors[opp_id])
			var opp_die := Rules.roll(rng, 1, 20)
			var opp_ab: String = Character.SKILLS[opp_skill]
			var opp_mod := Character.modifier(opp_sh.abilities, opp_ab)
			if opp_skill in opp_sh.skills:
				opp_mod += Character.proficiency(opp_sh.level)
			dc = opp_die + opp_mod
			roll = Character.check(sh, skill, dc, rng)
			roll.report += " (vs %s %s %d)" % [s.actors[opp_id].name, opp_skill.capitalize(), dc]
		else:
			roll = Character.check(sh, skill, dc, rng)
	else:
		var skill: String = str(spec.get("skill", "investigation")).to_lower()
		if skill not in Character.SKILLS:
			skill = "investigation"
		roll = Character.check(sh, skill, dc, rng)
	var report := str(roll.report)
	if not roc.is_empty():
		report += " (Rule of Cool −2 DC: %s)" % roc
	report += " · Success." if roll.success else " · Failure."
	var mishap_dmg := 0
	if not roll.success and risk != "none":
		var dice: Array = RISK_DICE[risk]
		mishap_dmg = Rules.roll(rng, int(dice[0]), int(dice[1]))
		var cur_hp := int(actor.sheet.hp)
		if cur_hp > 1:
			var taken := mini(mishap_dmg, cur_hp - 1)
			actor.sheet.hp = cur_hp - taken
			mishap_dmg = taken
			report += " %s takes %d mishap damage (%d/%d HP)." % [actor.name, taken, actor.sheet.hp, actor.sheet.max_hp]
	return {
		"valid": true,
		"actor": aid,
		"success": bool(roll.success),
		"critical": bool(roll.get("critical", false)),
		"fumble": bool(roll.get("fumble", false)),
		"mishap_dmg": mishap_dmg,
		"report": report
	}

static func _advance_clock(s: Dictionary, minutes: int) -> String:
	var mins := clampi(minutes, 1, 480)
	var total := int(s.clock.minute) + mins
	var hours := int(s.clock.hour) + int(total / 60)
	s.clock.minute = total % 60
	s.clock.day = int(s.clock.day) + int(hours / 24)
	s.clock.hour = hours % 24
	return "Time advances %d min (Day %d, %02d:%02d)." % [mins, s.clock.day, s.clock.hour, s.clock.minute]

static func _record_fact(s: Dictionary, kind: String, summary: String, pub := true, actors := []) -> void:
	if not s.get("chronicle") is Dictionary:
		s.chronicle = {"version": 3, "next": 1, "facts": []}
	var fid := int(s.chronicle.get("next", 1))
	s.chronicle.next = fid + 1
	s.chronicle.facts.append({
		"id": fid,
		"turn": int(s.get("turn", 0)),
		"kind": kind,
		"site": str(s.get("active_site", "")),
		"actors": actors.duplicate(),
		"public": pub,
		"text": summary.strip_edges().left(240)
	})

static func apply_effect(s: Dictionary, actor_id: String, eff: Dictionary, had_check := false) -> Dictionary:
	if not eff is Dictionary:
		return {"ok": false, "reason": "malformed_effect"}
	var op: String = str(eff.get("op", ""))
	if op not in VALID_OPS:
		return {"ok": false, "reason": "disallowed_op:" + op}
	var site_id: String = str(s.actors[actor_id].site_id) if actor_id in s.actors else str(s.active_site)
	var site: Dictionary = s.sites.get(site_id, {})

	match op:
		"transfer_item":
			var iid: String = str(eff.get("item_id", ""))
			var src: String = str(eff.get("from", ""))
			var dst: String = str(eff.get("to", actor_id))
			if src in s.actors and dst in s.actors:
				if Entities.transfer_item(s, src, dst, iid):
					return {"ok": true, "text": "%s receives %s from %s." % [s.actors[dst].name, s.items[iid].name, s.actors[src].name]}
			elif site and src in site.props and dst in s.actors:
				if Entities.loot_item(s, dst, site_id, src, iid):
					return {"ok": true, "text": "%s takes %s from %s." % [s.actors[dst].name, s.items[iid].name, site.props[src].label]}
			return {"ok": false, "reason": "transfer_failed"}

		"drop_item":
			var aid: String = str(eff.get("actor", actor_id))
			var iid: String = str(eff.get("item_id", ""))
			if aid not in s.actors or iid not in s.actors[aid].inventory or site.is_empty():
				return {"ok": false, "reason": "drop_failed"}
			s.actors[aid].inventory.erase(iid)
			var pid := Entities.add_prop(s, site_id, {
				"kind": "dropped_item", "label": s.items[iid].name, "at": int(s.actors[aid].at),
				"tags": ["container"], "open": true, "contents": [iid]
			})
			return {"ok": true, "text": "%s drops %s." % [s.actors[aid].name, s.items[iid].name], "prop_id": pid}

		"pickup_item":
			var aid: String = str(eff.get("actor", actor_id))
			var pid: String = str(eff.get("prop_id", ""))
			var iid: String = str(eff.get("item_id", ""))
			if Entities.loot_item(s, aid, site_id, pid, iid):
				return {"ok": true, "text": "%s picks up %s." % [s.actors[aid].name, s.items[iid].name]}
			return {"ok": false, "reason": "pickup_failed"}

		"consume_item":
			var aid: String = str(eff.get("actor", actor_id))
			var iid: String = str(eff.get("item_id", ""))
			if aid not in s.actors or iid not in s.actors[aid].inventory or iid not in s.items:
				return {"ok": false, "reason": "consume_failed"}
			var inst: Dictionary = s.items[iid]
			var iname: String = str(inst.name)
			if int(inst.qty) > 1:
				inst.qty = int(inst.qty) - 1
			else:
				s.actors[aid].inventory.erase(iid)
				s.items.erase(iid)
			return {"ok": true, "text": "%s uses %s." % [s.actors[aid].name, iname]}

		"equip_item":
			var aid: String = str(eff.get("actor", actor_id))
			var iid: String = str(eff.get("item_id", ""))
			var slot: String = str(eff.get("slot", ""))
			if Entities.equip_item(s, aid, iid, slot):
				return {"ok": true, "text": "%s equips %s." % [s.actors[aid].name, s.items[iid].name]}
			return {"ok": false, "reason": "equip_failed"}

		"transfer_gold":
			var src: String = str(eff.get("from", actor_id))
			var dst: String = str(eff.get("to", ""))
			var amount: int = int(eff.get("amount", 0))
			if amount <= 0 or src not in s.actors or dst not in s.actors or src == dst:
				return {"ok": false, "reason": "invalid_gold_transfer"}
			if int(s.actors[src].gold_gp) < amount:
				return {"ok": false, "reason": "insufficient_gold"}
			s.actors[src].gold_gp = int(s.actors[src].gold_gp) - amount
			s.actors[dst].gold_gp = int(s.actors[dst].gold_gp) + amount
			return {"ok": true, "text": "%s pays %d gp to %s." % [s.actors[src].name, amount, s.actors[dst].name]}

		"spawn_common_item":
			# Bounded improvisation: only common SRD gear <= MAX_IMPROVISED_GP, no magic bonuses, no keys/quest items.
			var cid: String = str(eff.get("catalog_id", ""))
			var dst: String = str(eff.get("to", actor_id))
			if cid not in Items.CATALOG or dst not in s.actors:
				return {"ok": false, "reason": "unknown_catalog_item"}
			var tmpl: Dictionary = Items.CATALOG[cid]
			if int(tmpl.get("value_gp", 999)) > MAX_IMPROVISED_GP or str(tmpl.category) in ["key", "quest"]:
				return {"ok": false, "reason": "exceeds_improvisation_bound"}
			if eff.has("bonuses") and not eff.bonuses.is_empty():
				return {"ok": false, "reason": "no_improvised_magic"}
			var overrides := {}
			if eff.has("name") and not str(eff.name).strip_edges().is_empty():
				overrides.name = str(eff.name).strip_edges().left(48)
			var iid := Entities.spawn_item(s, cid, overrides)
			if iid.is_empty() or not Entities.give_item(s, dst, iid):
				return {"ok": false, "reason": "spawn_failed"}
			return {"ok": true, "text": "%s acquires %s." % [s.actors[dst].name, s.items[iid].name], "item_id": iid}

		"set_prop_state":
			var pid: String = str(eff.get("prop_id", ""))
			var st: String = str(eff.get("state", ""))
			if site.is_empty() or pid not in site.props:
				return {"ok": false, "reason": "missing_prop"}
			var prop: Dictionary = site.props[pid]
			match st:
				"open":
					if int(prop.locked_dc) > 0:
						return {"ok": false, "reason": "prop_locked"}
					prop.open = true
				"close":
					prop.open = false
				"unlock":
					if int(prop.locked_dc) > 0 and not had_check and not _actor_has_key(s, actor_id, str(prop.key_id)):
						return {"ok": false, "reason": "lock_bypass_rejected"}
					prop.locked_dc = 0
					prop.open = true
				"lock":
					prop.open = false
					prop.locked_dc = maxi(12, int(prop.locked_dc))
				"light":
					prop.lit = true
				"extinguish":
					prop.lit = false
				"disarm":
					if int(prop.trap_dc) > 0 and not had_check:
						return {"ok": false, "reason": "trap_bypass_rejected"}
					prop.trap_dc = 0
				"break":
					if "destructible" not in prop.tags and not had_check:
						return {"ok": false, "reason": "not_destructible"}
					prop.broken = true
					prop.hp = 0
					prop.locked_dc = 0
					prop.open = true
				_:
					return {"ok": false, "reason": "unknown_prop_state"}
			return {"ok": true, "text": "%s is now %s." % [prop.label, st]}

		"damage_prop":
			var pid: String = str(eff.get("prop_id", ""))
			var dmg: int = clampi(int(eff.get("damage", 1)), 1, 50)
			if site.is_empty() or pid not in site.props:
				return {"ok": false, "reason": "missing_prop"}
			var prop: Dictionary = site.props[pid]
			prop.hp = maxi(0, int(prop.hp) - dmg)
			if prop.hp == 0:
				prop.broken = true
				prop.locked_dc = 0
				prop.open = true
				return {"ok": true, "text": "%s shatters (%d damage)." % [prop.label, dmg]}
			return {"ok": true, "text": "%s takes %d damage (%d/%d HP)." % [prop.label, dmg, prop.hp, prop.max_hp]}

		"create_surface":
			var surf: String = str(eff.get("surface", ""))
			var hex: int = int(eff.get("at", s.actors[actor_id].at if actor_id in s.actors else 0))
			var dur: int = clampi(int(eff.get("turns", 3)), 1, 10)
			if site.is_empty() or surf not in Entities.SURFACES or hex < 0:
				return {"ok": false, "reason": "invalid_surface"}
			site.surfaces[str(hex)] = {"kind": surf, "turns_left": dur}
			return {"ok": true, "text": "%s spreads across hex %d." % [surf.capitalize(), hex]}

		"clear_surface":
			var hex: int = int(eff.get("at", -1))
			if site.is_empty() or str(hex) not in site.surfaces:
				return {"ok": false, "reason": "no_surface"}
			site.surfaces.erase(str(hex))
			return {"ok": true, "text": "Surface cleared at hex %d." % hex}

		"reveal_hidden":
			var portal_id: String = str(eff.get("portal_id", ""))
			if not portal_id.is_empty() and site and portal_id in site.portals:
				if not had_check and int(site.portals[portal_id].hidden_dc) > 0:
					return {"ok": false, "reason": "hidden_portal_requires_check"}
				site.portals[portal_id].discovered = true
				return {"ok": true, "text": "Discovered hidden passage: %s." % site.portals[portal_id].label}
			var clue: String = str(eff.get("clue", "")).strip_edges().left(200)
			if not clue.is_empty():
				_record_fact(s, "clue", clue, true, [actor_id])
				return {"ok": true, "text": "Clue uncovered: %s" % clue}
			return {"ok": false, "reason": "nothing_to_reveal"}

		"move_actor", "push_actor":
			var aid: String = str(eff.get("actor", actor_id))
			var dest: int = int(eff.get("at", -1))
			if aid not in s.actors or not s.actors[aid].alive or dest < 0:
				return {"ok": false, "reason": "invalid_move"}
			s.actors[aid].at = dest
			var verb := "is pushed to" if op == "push_actor" else "moves to"
			return {"ok": true, "text": "%s %s hex %d." % [s.actors[aid].name, verb, dest]}

		"apply_condition":
			var aid: String = str(eff.get("actor", actor_id))
			var cond: String = str(eff.get("condition", ""))
			if aid not in s.actors or not s.actors[aid].alive or cond not in VALID_CONDITIONS:
				return {"ok": false, "reason": "invalid_condition"}
			if cond not in s.actors[aid].sheet.conditions:
				s.actors[aid].sheet.conditions.append(cond)
			return {"ok": true, "text": "%s becomes %s." % [s.actors[aid].name, cond]}

		"remove_condition":
			var aid: String = str(eff.get("actor", actor_id))
			var cond: String = str(eff.get("condition", ""))
			if aid not in s.actors or cond not in s.actors[aid].sheet.conditions:
				return {"ok": false, "reason": "condition_not_present"}
			s.actors[aid].sheet.conditions.erase(cond)
			return {"ok": true, "text": "%s is no longer %s." % [s.actors[aid].name, cond]}

		"shift_rapport":
			var aid: String = str(eff.get("actor", ""))
			var delta: int = clampi(int(eff.get("delta", 0)), -2, 2)
			if aid not in s.actors or delta == 0:
				return {"ok": false, "reason": "invalid_rapport"}
			var target: Dictionary = s.actors[aid]
			if not target.has("rapport"):
				target.rapport = {}
			target.rapport[actor_id] = clampi(int(target.rapport.get(actor_id, 0)) + delta, -5, 5)
			return {"ok": true, "text": "%s rapport %+d (now %d)." % [target.name, delta, target.rapport[actor_id]]}

		"shift_disposition":
			var aid: String = str(eff.get("actor", ""))
			var delta: int = clampi(int(eff.get("delta", 0)), -2, 2)
			if aid not in s.actors or delta == 0:
				return {"ok": false, "reason": "invalid_disposition"}
			var target: Dictionary = s.actors[aid]
			var idx: int = Entities.DISPOSITIONS.find(str(target.disposition))
			# Positive delta moves toward allied (index 0); negative moves toward hostile (index 4).
			var next_idx := clampi(idx - delta, 0, Entities.DISPOSITIONS.size() - 1)
			target.disposition = Entities.DISPOSITIONS[next_idx]
			return {"ok": true, "text": "%s is now %s." % [target.name, target.disposition]}

		"shift_faction":
			var fid: String = str(eff.get("faction_id", ""))
			var delta: int = clampi(int(eff.get("delta", 0)), -3, 3)
			if fid.is_empty() or fid not in s.factions or delta == 0:
				return {"ok": false, "reason": "invalid_faction"}
			s.factions[fid].standing = clampi(int(s.factions[fid].get("standing", 0)) + delta, -5, 5)
			return {"ok": true, "text": "%s standing %+d." % [s.factions[fid].get("name", fid), delta]}

		"alert_witnesses":
			var crime: String = str(eff.get("crime", "offense")).left(48)
			var culprit: String = str(eff.get("culprit", actor_id))
			_record_fact(s, "crime", "%s witnessed committing %s." % [s.actors[culprit].name if culprit in s.actors else culprit, crime], true, [culprit])
			return {"ok": true, "text": "Witnesses raise the alarm over %s!" % crime}

		"start_combat":
			var aggressors: Array = eff.get("aggressors", [])
			var combatants := []
			for aid in aggressors:
				if aid is String and aid in s.actors and s.actors[aid].alive and s.actors[aid].site_id == site_id:
					s.actors[aid].disposition = "hostile"
					combatants.append(aid)
			if combatants.is_empty():
				return {"ok": false, "reason": "no_valid_aggressors"}
			s.combat_active = {"site_id": site_id, "round": 1, "hostiles": combatants}
			return {"ok": true, "text": "Combat begins against %d hostile(s)!" % combatants.size()}

		"end_combat":
			if not s.has("combat_active") or s.combat_active.is_empty():
				return {"ok": false, "reason": "no_active_combat"}
			s.erase("combat_active")
			return {"ok": true, "text": "Combat ends."}

		"recruit_actor":
			var aid: String = str(eff.get("actor", ""))
			var placed := Entities.recruit_npc(s, aid)
			if placed.is_empty():
				return {"ok": false, "reason": "recruit_failed"}
			return {"ok": true, "text": "%s joins the company (%s)." % [s.actors[aid].name, placed]}

		"open_barter":
			var mid: String = str(eff.get("merchant", ""))
			if mid not in s.actors or not s.actors[mid].alive or not s.actors[mid].get("merchant") is Dictionary or s.actors[mid].disposition == "hostile":
				return {"ok": false, "reason": "barter_unavailable"}
			return {"ok": true, "text": "%s opens their wares for trade." % s.actors[mid].name, "open_barter": mid}

		"advance_time":
			return {"ok": true, "text": _advance_clock(s, int(eff.get("minutes", 10)))}

		"unlock_portal":
			var pid: String = str(eff.get("portal_id", ""))
			if site.is_empty() or pid not in site.portals:
				return {"ok": false, "reason": "missing_portal"}
			var portal: Dictionary = site.portals[pid]
			if int(portal.locked_dc) > 0 and not had_check and not _actor_has_key(s, actor_id, str(portal.key_id)):
				return {"ok": false, "reason": "portal_lock_bypass_rejected"}
			portal.locked_dc = 0
			return {"ok": true, "text": "%s is unlocked." % portal.label}

		"discover_site":
			var name: String = str(eff.get("name", "")).strip_edges().left(64)
			if name.is_empty():
				return {"ok": false, "reason": "empty_site_name"}
			var sid := Entities.next_id(s, "site")
			s.sites[sid] = {
				"id": sid, "name": name, "description": str(eff.get("description", "")).left(400),
				"prefab": str(eff.get("prefab", "")), "indoors": bool(eff.get("indoors", false)),
				"biome": str(eff.get("biome", "temperate")), "lighting": str(eff.get("lighting", "daylight")),
				"props": {}, "portals": {}, "surfaces": {}, "seen": []
			}
			_record_fact(s, "discovery", "Discovered %s." % name, true, [actor_id])
			return {"ok": true, "text": "Discovered new location: %s." % name, "site_id": sid}

		"update_quest":
			var qid: String = str(eff.get("quest_id", "")).strip_edges().left(48)
			var title: String = str(eff.get("title", "")).strip_edges().left(80)
			var status: String = str(eff.get("status", "active"))
			if qid.is_empty() or status not in ["active", "completed", "failed", "abandoned"]:
				return {"ok": false, "reason": "invalid_quest_update"}
			if qid not in s.quests:
				s.quests[qid] = {"id": qid, "title": title if title else qid.capitalize(), "status": status, "leads": [], "history": []}
			else:
				s.quests[qid].status = status
				if title:
					s.quests[qid].title = title
			var note: String = str(eff.get("note", "")).strip_edges().left(240)
			if note:
				s.quests[qid].history.append(note)
			return {"ok": true, "text": "Quest updated: %s (%s)." % [s.quests[qid].title, status]}

		"record_fact":
			var kind: String = str(eff.get("kind", "event")).left(32)
			var summary: String = str(eff.get("summary", "")).strip_edges().left(240)
			if summary.is_empty():
				return {"ok": false, "reason": "empty_fact"}
			_record_fact(s, kind, summary, bool(eff.get("public", true)), [actor_id])
			return {"ok": true, "text": summary}

	return {"ok": false, "reason": "unhandled_op"}

static func execute_turn_plan(s: Dictionary, actor_id: String, plan: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	if not plan is Dictionary or actor_id not in s.actors:
		return {"ok": false, "error": "invalid_plan"}
	# Clarification short-circuit (no state mutation)
	var clar = plan.get("clarification")
	if clar is Dictionary and not str(clar.get("question", "")).strip_edges().is_empty() and clar.get("options") is Array and clar.options.size() >= 2:
		return {"ok": true, "clarification": {"question": str(clar.question).left(240), "options": clar.options.slice(0, 4)}}

	var checks_out := []
	var all_passed := true
	var checks = plan.get("checks", [])
	if checks is Array:
		for c in checks.slice(0, 3):
			if c is Dictionary:
				var res := _resolve_check(s, actor_id, c, rng)
				if res.get("valid", false):
					checks_out.append(res)
					if not res.success:
						all_passed = false

	var had_check := checks_out.size() > 0
	var queue := []
	if plan.get("effects") is Array:
		queue.append_array(plan.effects)
	if had_check:
		var branch = plan.get("on_success" if all_passed else "on_failure", [])
		if branch is Array:
			queue.append_array(branch)
	elif plan.get("on_success") is Array:
		queue.append_array(plan.on_success)

	var applied := []
	var rejected := []
	var lines := PackedStringArray()
	for c in checks_out:
		lines.append(c.report)
	for eff in queue.slice(0, MAX_EFFECTS_PER_TURN):
		var res := apply_effect(s, actor_id, eff, had_check and all_passed)
		if res.get("ok", false):
			applied.append(res)
			if not str(res.get("text", "")).is_empty():
				lines.append(res.text)
		else:
			rejected.append({"effect": eff, "reason": res.get("reason", "rejected")})

	return {
		"ok": true,
		"intent": str(plan.get("intent", "action")),
		"checks": checks_out,
		"all_passed": all_passed,
		"applied": applied,
		"rejected": rejected,
		"summary": " ".join(lines) if lines.size() > 0 else "No mechanical change."
	}
