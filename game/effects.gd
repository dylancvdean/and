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

const EFFECT_FIELDS = {
	"transfer_item": ["item_id","from","to"],
	"drop_item": ["actor","item_id"],
	"pickup_item": ["actor","prop_id","item_id"],
	"consume_item": ["actor","item_id"],
	"equip_item": ["actor","item_id","slot"],
	"transfer_gold": ["from","to","amount"],
	"spawn_common_item": ["catalog_id","name","to","bonuses"],
	"set_prop_state": ["prop_id","state"],
	"damage_prop": ["prop_id","damage"],
	"create_surface": ["surface","at","turns"],
	"clear_surface": ["at"],
	"reveal_hidden": ["portal_id","clue"],
	"move_actor": ["actor","at"],
	"push_actor": ["actor","at"],
	"apply_condition": ["actor","condition"],
	"remove_condition": ["actor","condition"],
	"shift_rapport": ["actor","delta"],
	"shift_disposition": ["actor","delta"],
	"shift_faction": ["faction_id","delta"],
	"alert_witnesses": ["crime","culprit","radius"],
	"start_combat": ["aggressors"],
	"end_combat": [],
	"recruit_actor": ["actor"],
	"open_barter": ["merchant"],
	"advance_time": ["minutes"],
	"unlock_portal": ["portal_id"],
	"discover_site": ["name","description","prefab","indoors","biome","lighting"],
	"update_quest": ["quest_id","title","status","note"],
	"record_fact": ["kind","summary","public"]
}
static var VALID_OPS := EFFECT_FIELDS.keys()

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

static func _local_actor(s: Dictionary, aid: String, site_id: String) -> bool:
	var a: Dictionary = s.actors.get(aid, {})
	return a.get("alive", false) and not a.get("in_camp", false) and a.site_id == site_id

static func _resolve_check(s: Dictionary, default_actor: String, spec: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	for key in spec:
		if key not in ["actor", "kind", "dc_tier", "skill", "ability", "contested_by", "rule_of_cool", "risk"] or not spec[key] is String or "\n" in spec[key]:
			return {"valid": false, "error": "malformed_check"}
	var aid: String = spec.get("actor", default_actor)
	if aid != default_actor:
		return {"valid": false, "error": "invalid_actor"}
	var actor: Dictionary = s.actors[aid]
	var kind: String = spec.get("kind", "skill")
	var tier: String = spec.get("dc_tier", "medium")
	var risk: String = spec.get("risk", "none")
	if tier not in DC_TIERS or risk not in RISK_DICE or kind not in ["skill", "ability", "save", "contested"]:
		return {"valid": false, "error": "invalid_check"}
	var dc: int = DC_TIERS[tier]
	var roc: String = spec.get("rule_of_cool", "").strip_edges().left(120)
	var sh := _sheet_for_check(actor)
	var roll := {}
	var opposed := ""
	if kind == "contested":
		var parts := str(spec.get("contested_by", "")).rsplit(":", true, 1)
		if parts.is_empty():
			return {"valid": false, "error": "invalid_opponent"}
		var opponent: String = parts[0]
		var opp_skill := parts[1].to_lower() if parts.size() == 2 else "perception"
		if opponent == aid or not _local_actor(s, opponent, actor.site_id) or opp_skill not in Character.SKILLS:
			return {"valid": false, "error": "invalid_opponent"}
		var opp_sh := _sheet_for_check(s.actors[opponent])
		dc = Rules.roll(rng, 1, 20) + Character.modifier(opp_sh.abilities, Character.SKILLS[opp_skill])
		if opp_skill in opp_sh.skills:
			dc += Character.proficiency(opp_sh.level)
		opposed = " (vs %s %s %d)" % [s.actors[opponent].name, opp_skill.capitalize(), dc]
	if not roc.is_empty():
		dc -= 2
	if kind in ["save", "ability"]:
		var ab: String = spec.get("ability", "").to_lower()
		if ab not in Character.ABILITIES:
			return {"valid": false, "error": "invalid_ability"}
		if kind == "save":
			roll = Character.save(sh, ab, dc, rng)
		else:
			roll = Character._test(sh, ab, false, dc, rng, "Poisoned" in sh.conditions or "Frightened" in sh.conditions)
			roll.report = ab.to_upper() + " · " + roll.report
	else:
		var skill: String = spec.get("skill", "").to_lower()
		if skill not in Character.SKILLS:
			return {"valid": false, "error": "invalid_skill"}
		roll = Character.check(sh, skill, dc, rng)
		roll.report += opposed
	var report := str(roll.report)
	if not roc.is_empty():
		report += " (Rule of Cool −2 DC: %s)" % roc
	report += " · Success." if roll.success else " · Failure."
	var mishap_dmg := 0
	if not roll.success and risk != "none":
		var dice: Array = RISK_DICE[risk]
		var rolled := Rules.roll(rng, int(dice[0]), int(dice[1]))
		var cur_hp := int(actor.sheet.hp)
		if cur_hp > 1:
			var taken := mini(rolled, cur_hp - 1)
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
	if actor_id not in s.actors:
		return {"ok": false, "reason": "invalid_actor"}
	var site_id: String = s.actors[actor_id].site_id
	if not _valid_effect(eff):
		return {"ok": false, "reason": "malformed_effect"}
	for key in ["actor", "to", "merchant", "culprit", "from"]:
		if key in eff and not _local_actor(s, eff[key], site_id):
			if key != "from" or op != "transfer_item" or eff[key] in s.actors:
				return {"ok": false, "reason": "actor_unavailable"}
	if eff.has("item_id"):
		var source: String = eff.get("from", eff.get("actor", actor_id))
		if eff.item_id not in s.items or (source in s.actors and eff.item_id in s.actors[source].equipment.values()):
			return {"ok": false, "reason": "item_unavailable"}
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
			var pid := Entities.add_prop(s, site_id, {
				"kind": "dropped_item", "label": s.items[iid].name, "at": int(s.actors[aid].at),
				"tags": ["container"], "open": true, "contents": [iid]
			})
			if pid.is_empty():
				return {"ok": false, "reason": "drop_failed"}
			s.actors[aid].inventory.erase(iid)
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
			if aid not in s.actors or not s.actors[aid].equipment.has_all(Items.SLOTS):
				return {"ok": false, "reason": "unsupported_equipment"}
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
					if "destructible" not in prop.tags:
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
			if "destructible" not in prop.tags:
				return {"ok": false, "reason": "not_destructible"}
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
			if not target.rapport is Dictionary:
				return {"ok": false, "reason": "unsupported_rapport"}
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
				if aid == actor_id or not _local_actor(s, aid, site_id) or aggressors.count(aid) > 1:
					return {"ok": false, "reason": "invalid_aggressor"}
			for aid in aggressors:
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
			return {"ok": true, "text": summary if eff.get("public", true) else ""}

	return {"ok": false, "reason": "unhandled_op"}

# JSON numbers may arrive as floats. Never coerce missing or malformed inputs
# into a different target, cost or duration.
static func _valid_effect(eff: Dictionary) -> bool:
	if not eff.get("op") is String or eff.op not in EFFECT_FIELDS:
		return false
	for key in eff:
		if key != "op" and key not in EFFECT_FIELDS[eff.op]:
			return false
		var value = eff[key]
		match key:
			"at", "amount", "damage", "turns", "delta", "minutes", "radius":
				if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(value) or absf(value) > 2147483647 or int(value) != value:
					return false
				if key not in ["at", "delta"] and value <= 0:
					return false
			"aggressors":
				if not value is Array or value.size() > 32 or not value.all(func(id): return id is String):
					return false
			"public", "indoors":
				if not value is bool:
					return false
			"bonuses":
				if not value is Dictionary:
					return false
			_:
				if not value is String or "\n" in value or "\r" in value or value.length() > 400:
					return false
	return true

static func _reject(reason: String, rejected := []) -> Dictionary:
	return {"ok": false, "error": reason, "summary": "", "applied": [], "rejected": rejected,
		"checks": [], "all_passed": false}

static func execute_turn_plan(s: Dictionary, actor_id: String, plan: Variant, rng: RandomNumberGenerator) -> Dictionary:
	if not plan is Dictionary or actor_id not in s.actors or not _local_actor(s, actor_id, s.actors[actor_id].site_id):
		return _reject("invalid_plan")
	for key in plan:
		if key not in ["intent", "clarification", "checks", "effects", "on_success", "on_failure"]:
			return _reject("unknown_plan_field")
	if not plan.get("intent", "") is String:
		return _reject("invalid_intent")
	var clar = plan.get("clarification")
	if clar != null:
		if not clar is Dictionary or not clar.get("question") is String or clar.question.strip_edges().is_empty() or not clar.get("options") is Array or clar.options.size() not in [2, 3, 4]:
			return _reject("invalid_clarification")
		return {"ok": true, "clarification": {"question": clar.question.left(240), "options": clar.options.duplicate(true)}}

	var checks = plan.get("checks", [])
	if not checks is Array or checks.size() > 3 or not checks.all(func(c): return c is Dictionary):
		return _reject("malformed_checks")
	var effects = plan.get("effects", [])
	if not effects is Array or effects.size() > MAX_EFFECTS_PER_TURN:
		return _reject("invalid_effects")
	for key in ["on_success", "on_failure"]:
		var branch = plan.get(key, [])
		if not branch is Array or effects.size() + branch.size() > MAX_EFFECTS_PER_TURN:
			return _reject("invalid_branch")
		if checks.is_empty() and not branch.is_empty():
			return _reject("missing_check")
		for effect in branch:
			if not effect is Dictionary or not _valid_effect(effect):
				return _reject("malformed_branch")
	if checks.is_empty() and effects.is_empty():
		return _reject("empty_plan")

	# Checks can cause mishap damage and earlier effects can enable later ones.
	# Resolve both against a staged world and RNG so rejected plans leave neither changed.
	var staged := s.duplicate(true)
	var dice := RandomNumberGenerator.new()
	dice.seed = rng.seed
	dice.state = rng.state
	var checks_out := []
	var all_passed := true
	var lines := PackedStringArray()
	for check in checks:
		var result := _resolve_check(staged, actor_id, check, dice)
		if not result.get("valid", false):
			return _reject(result.error)
		checks_out.append(result)
		lines.append(result.report)
		all_passed = all_passed and result.success

	var queue: Array = effects.duplicate()
	queue.append_array(plan.get("on_success" if all_passed else "on_failure", []))
	var applied := []
	var rejected := []
	for eff in queue:
		if not eff is Dictionary or not _valid_effect(eff):
			rejected.append({"effect": eff, "reason": "malformed_effect"})
			continue
		var res := apply_effect(staged, actor_id, eff, not checks.is_empty() and all_passed)
		if not res.get("ok", false):
			rejected.append({"effect": eff, "reason": res.get("reason", "rejected")})
			continue
		applied.append(res)
		if not res.text.is_empty():
			lines.append(res.text)
	if not rejected.is_empty():
		return _reject("effect_rejected", rejected)
	s.clear()
	s.merge(staged)
	rng.state = dice.state
	return {
		"ok": true,
		"intent": plan.get("intent", "action"),
		"checks": checks_out,
		"all_passed": all_passed,
		"applied": applied,
		"rejected": [],
		"summary": " ".join(lines) if lines.size() > 0 else "No public change."
	}
