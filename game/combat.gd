extends RefCounted

# Full Tactical 5e Combat, Action Economy, Stealth/Surprise, Elemental Surfaces,
# Out-of-Combat Spellcasting & Campaign Rest Economy.

const Grid = preload("res://game/board.gd")
const Rules = preload("res://rules/fifth.gd")
const Character = preload("res://rules/fifth_character.gd")
const Items = preload("res://rules/items.gd")
const Spells = preload("res://rules/srd_spells.gd")
const Entities = preload("res://engine/entities.gd")
const Effects = preload("res://game/effects.gd")
const Schedules = preload("res://game/schedules.gd")

const HEX_FEET = 5
const MAX_SHORT_RESTS = 2
const LONG_REST_COST = 40

static func _hex_dist(a: int, b: int, scene := {}) -> int:
	if scene:
		return Grid.hex_distance(scene,a,b)
	var ax := a % 16
	var ay := int(a / 16)
	var bx := b % 16
	var by := int(b / 16)
	return maxi(absi(ax - bx), absi(ay - by))

static func _hexes_in_radius(center: int, radius: int) -> Array:
	var out := []
	var cx := center % 16
	var cy := int(center / 16)
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var nx := cx + dx
			var ny := cy + dy
			if nx >= 0 and nx < 16 and ny >= 0 and ny < 16:
				out.append(ny * 16 + nx)
	return out

# --- Lighting & Stealth ---

static func hex_lighting(s: Dictionary, site_id: String, hex: int) -> String:
	if site_id not in s.sites:
		return "bright"
	var site: Dictionary = s.sites[site_id]
	var surf: Dictionary = site.surfaces.get(str(hex), {})
	if surf.get("kind") == "darkness":
		return "darkness"
	# Check nearby lit light_source props or fire surfaces
	for pid in site.props:
		var p: Dictionary = site.props[pid]
		if p.get("lit", false) and _hex_dist(int(p.at), hex, s.get("scene",{})) <= 4:
			return "bright"
	for shex in site.surfaces:
		if site.surfaces[shex].get("kind") == "fire" and _hex_dist(int(shex), hex, s.get("scene",{})) <= 3:
			return "bright"
	if site.get("indoors", false):
		return "dim" if site.get("lighting", "torch") in ["torch", "hearth"] else "darkness"
	var hour := int(s.get("clock", {}).get("hour", 12))
	if hour >= 7 and hour < 19:
		return "bright"
	if hour in [6, 19, 20]:
		return "dim"
	return "darkness"

static func attempt_hide(s: Dictionary, actor_id: String, rng: RandomNumberGenerator) -> Dictionary:
	if actor_id not in s.actors or not s.actors[actor_id].alive:
		return {"ok": false, "error": "invalid_actor"}
	var actor: Dictionary = s.actors[actor_id]
	var light := hex_lighting(s, str(actor.site_id), int(actor.at))
	if light == "bright" and "Invisible" not in actor.sheet.conditions:
		return {"ok": false, "error": "bright_light"}
	# Compute highest enemy Passive Perception at site
	var passive := 10
	for aid in Entities.actors_at_site(s, str(actor.site_id), false):
		if aid == actor_id or aid in s.party_ids:
			continue
		var opp: Dictionary = s.actors[aid]
		var wis_mod := Character.modifier(opp.sheet.abilities, "wis")
		var prof := Character.proficiency(int(opp.sheet.level)) if "perception" in opp.sheet.proficiencies.skills else 0
		passive = maxi(passive, 10 + wis_mod + prof)
	var sh := Effects._sheet_for_check(actor)
	var roll := Character.check(sh, "stealth", passive, rng)
	if roll.success and "Hidden" not in actor.sheet.conditions:
		actor.sheet.conditions.append("Hidden")
	return {"ok": true, "hidden": roll.success, "dc": passive, "report": roll.report}

# --- Elemental Surfaces & Combos ---

static func apply_surface(s: Dictionary, site_id: String, hex: int, kind: String, turns := 3, rng: RandomNumberGenerator = null, resolve_damage := true) -> Dictionary:
	if site_id not in s.sites or kind not in Entities.SURFACES:
		return {"ok": false}
	var site: Dictionary = s.sites[site_id]
	var key := str(hex)
	var existing: String = str(site.surfaces.get(key, {}).get("kind", ""))
	var combo := ""
	var dmg := 0
	var local_rng := rng if rng else RandomNumberGenerator.new()

	if kind == "fire" and existing in ["oil", "web"]:
		combo = "explosion"
		site.surfaces[key] = {"kind": "fire", "turns_left": maxi(turns, 3)}
		dmg = Rules.roll(local_rng, 2, 6)
		if resolve_damage:
			for aid in Entities.actors_at_site(s, site_id, false):
				if int(s.actors[aid].at) == hex:
					_deal_damage(s, aid, dmg, local_rng)
					if "Burning" not in s.actors[aid].sheet.conditions:
						s.actors[aid].sheet.conditions.append("Burning")
	elif kind == "water" and existing == "fire":
		combo = "steam"
		site.surfaces[key] = {"kind": "fog", "turns_left": 2}
	else:
		site.surfaces[key] = {"kind": kind, "turns_left": turns}
	return {"ok": true, "surface": site.surfaces[key].kind, "combo": combo, "damage": dmg}

static func trigger_element(s: Dictionary, site_id: String, hex: int, element: String, rng: RandomNumberGenerator) -> Dictionary:
	if site_id not in s.sites:
		return {"combo": ""}
	var site: Dictionary = s.sites[site_id]
	var existing: String = str(site.surfaces.get(str(hex), {}).get("kind", ""))
	if element == "fire" and existing in ["oil", "web"]:
		return apply_surface(s, site_id, hex, "fire", 3, rng)
	if element == "cold" and existing == "water":
		site.surfaces[str(hex)] = {"kind": "ice", "turns_left": 3}
		return {"ok": true, "surface": "ice", "combo": "freeze"}
	if element == "lightning" and existing == "water":
		var dmg := Rules.roll(rng, 2, 6)
		for aid in Entities.actors_at_site(s, site_id, false):
			if int(s.actors[aid].at) == hex:
				_deal_damage(s, aid, dmg, rng)
		return {"ok": true, "surface": "water", "combo": "electrified", "damage": dmg}
	return {"combo": ""}

# --- Damage & Concentration ---

static func _deal_damage(s: Dictionary, target_id: String, amount: int, rng: RandomNumberGenerator) -> Dictionary:
	if target_id not in s.actors or not s.actors[target_id].alive or amount <= 0:
		return {"damage": 0, "dropped_concentration": false, "killed": false}
	var target: Dictionary = s.actors[target_id]
	target.sheet.hp = maxi(0, int(target.sheet.hp) - amount)
	var dropped := false
	var conc: String = str(target.sheet.spellcasting.get("concentration", ""))
	if not conc.is_empty():
		if int(target.sheet.hp) == 0:
			_break_concentration(s, target_id)
			dropped = true
		else:
			var dc := maxi(10, floori(amount / 2.0))
			var save := Character.save(Effects._sheet_for_check(target), "con", dc, rng)
			if not save.success:
				_break_concentration(s, target_id)
				dropped = true
	var killed := false
	if int(target.sheet.hp) == 0:
		if target.control == "npc":
			Entities.kill_actor(s, target_id)
			killed = true
		else:
			target.downed = true
			if "Unconscious" not in target.sheet.conditions:
				target.sheet.conditions.append("Unconscious")
	return {"damage": amount, "dropped_concentration": dropped, "killed": killed}

static func _break_concentration(s: Dictionary, caster_id: String) -> void:
	if caster_id not in s.actors:
		return
	var caster: Dictionary = s.actors[caster_id]
	var prev: String = str(caster.sheet.spellcasting.get("concentration", ""))
	caster.sheet.spellcasting.concentration = ""
	if prev.is_empty():
		return
	var sp := Spells.get_spell(prev)
	var cond: String = str(sp.get("condition", ""))
	if not cond.is_empty():
		for aid in s.actors:
			if cond in s.actors[aid].sheet.conditions:
				s.actors[aid].sheet.conditions.erase(cond)

# --- Encounter Start, Action Economy & Autopilot ---

static func set_autopilot(s: Dictionary, companion_id: String, enabled: bool) -> bool:
	if companion_id not in s.actors or s.actors[companion_id].control != "companion":
		return false
	s.actors[companion_id].autopilot = enabled
	return true

static func _fresh_turn_state(actor: Dictionary) -> Dictionary:
	var spd := int(actor.sheet.speed)
	if "Chilled" in actor.sheet.conditions:
		spd = maxi(10, spd - 10)
	if Items.is_encumbered(actor, {}):
		spd = maxi(10, spd - 10)
	return {
		"movement_ft": spd,
		"action": 1,
		"bonus_action": 1,
		"reaction": 1,
		"free_interaction": 1,
		"ac_temp": 0,
		"dodging": false,
		"disengaged": false
	}

static func start_encounter(s: Dictionary, site_id: String, hostile_ids: Array, rng: RandomNumberGenerator, ambush_actor_id := "") -> Dictionary:
	if site_id not in s.sites:
		return {"ok": false, "error": "invalid_site"}
	var combatants := []
	for aid in s.party_ids:
		if aid in s.actors and s.actors[aid].alive and s.actors[aid].site_id == site_id:
			combatants.append(aid)
	for hid in hostile_ids:
		if hid in s.actors and s.actors[hid].alive and s.actors[hid].site_id == site_id and hid not in combatants:
			s.actors[hid].disposition = "hostile"
			combatants.append(hid)
	if combatants.size() < 2:
		return {"ok": false, "error": "insufficient_combatants"}

	var ambushed: bool = not ambush_actor_id.is_empty() and ambush_actor_id in s.actors and "Hidden" in s.actors[ambush_actor_id].sheet.conditions
	var rolled := []
	for aid in combatants:
		var dex_mod := Character.modifier(s.actors[aid].sheet.abilities, "dex")
		rolled.append({"id": aid, "init": Rules.roll(rng, 1, 20) + dex_mod})
		if ambushed and aid in hostile_ids and "Surprised" not in s.actors[aid].sheet.conditions:
			s.actors[aid].sheet.conditions.append("Surprised")
	rolled.sort_custom(func(a, b): return a.init > b.init if a.init != b.init else a.id < b.id)
	var order := []
	var turns := {}
	for r in rolled:
		order.append(r.id)
		turns[r.id] = _fresh_turn_state(s.actors[r.id])
	s.combat_active = {
		"site_id": site_id,
		"round": 1,
		"order": order,
		"index": 0,
		"hostiles": hostile_ids.duplicate(),
		"turns": turns
	}
	return {"ok": true, "order": order, "surprised": ambushed}

static func active_actor(s: Dictionary) -> String:
	var c: Dictionary = s.get("combat_active", {})
	if c.is_empty() or c.get("order", []).is_empty():
		return ""
	return str(c.order[int(c.index)])

static func end_turn(s: Dictionary) -> String:
	var c: Dictionary = s.get("combat_active", {})
	if c.is_empty():
		return ""
	var prev_id := active_actor(s)
	if prev_id in s.actors and "Surprised" in s.actors[prev_id].sheet.conditions:
		s.actors[prev_id].sheet.conditions.erase("Surprised")
	for _step in c.order.size():
		c.index = (int(c.index) + 1) % c.order.size()
		if int(c.index) == 0:
			c.round = int(c.round) + 1
		var nxt := active_actor(s)
		if nxt in s.actors and s.actors[nxt].alive:
			c.turns[nxt] = _fresh_turn_state(s.actors[nxt])
			return nxt
	return ""

# Split Movement: never ends the turn; provokes Opportunity Attacks when leaving hostile melee reach.
static func move_in_combat(s: Dictionary, actor_id: String, dest_hex: int, rng: RandomNumberGenerator) -> Dictionary:
	var c: Dictionary = s.get("combat_active", {})
	if c.is_empty() or active_actor(s) != actor_id:
		return {"ok": false, "error": "not_your_turn"}
	var actor: Dictionary = s.actors[actor_id]
	var t: Dictionary = c.turns[actor_id]
	var steps := _hex_dist(int(actor.at), dest_hex)
	var cost_ft := steps * HEX_FEET
	if cost_ft > int(t.movement_ft):
		return {"ok": false, "error": "insufficient_movement", "needed_ft": cost_ft, "remaining_ft": int(t.movement_ft)}
	var old_hex := int(actor.at)
	var oa_reports := []
	if not bool(t.disengaged):
		for other_id in c.order:
			if other_id == actor_id or not s.actors[other_id].alive:
				continue
			var is_enemy: bool = (actor_id in s.party_ids) != (other_id in s.party_ids)
			if not is_enemy:
				continue
			var ot: Dictionary = c.turns[other_id]
			if int(ot.reaction) > 0 and _hex_dist(int(s.actors[other_id].at), old_hex) <= 1 and _hex_dist(int(s.actors[other_id].at), dest_hex) > 1:
				ot.reaction = 0
				var oa := _perform_attack(s, other_id, actor_id, "main_hand", rng)
				oa_reports.append({"attacker": other_id, "result": oa})
	actor.at = dest_hex
	t.movement_ft = int(t.movement_ft) - cost_ft
	return {"ok": true, "at": dest_hex, "remaining_ft": int(t.movement_ft), "opportunity_attacks": oa_reports}

static func _perform_attack(s: Dictionary, attacker_id: String, target_id: String, slot: String, rng: RandomNumberGenerator) -> Dictionary:
	var attacker: Dictionary = s.actors[attacker_id]
	var target: Dictionary = s.actors[target_id]
	var prof := Items.attack_profile(attacker, s.items, slot)
	var adv: bool = "Hidden" in attacker.sheet.conditions or "Invisible" in attacker.sheet.conditions or "Prone" in target.sheet.conditions or "Paralyzed" in target.sheet.conditions
	var disadv: bool = "Poisoned" in attacker.sheet.conditions or "Frightened" in attacker.sheet.conditions
	var c: Dictionary = s.get("combat_active", {})
	if c and target_id in c.get("turns", {}) and bool(c.turns[target_id].get("dodging", false)):
		disadv = true
	var ac := Items.armor_class(target, s.items)
	if c and target_id in c.get("turns", {}):
		ac += int(c.turns[target_id].get("ac_temp", 0))
	var strike := Rules.strike(rng, prof.attack_bonus, ac, int(prof.dice[1]), prof.damage_bonus, disadv, adv, 0, 0, prof.dice[0])
	# Reaction: Shield (+5 AC) if target has reaction, knows Shield, has a tier-1 slot, and +5 turns hit into miss
	var shield_triggered := false
	if strike.hit and not strike.critical and c and target_id in c.get("turns", {}):
		var tt: Dictionary = c.turns[target_id]
		var slots: Dictionary = target.sheet.spellcasting.get("slots", {})
		if int(tt.reaction) > 0 and "shield" in target.sheet.spellcasting.get("prepared", []) and int(slots.get("1", {}).get("cur", 0)) > 0:
			var roll_total: int = int(strike.report.get_slice("(", 1).get_slice(")", 0)) + int(prof.attack_bonus)
			if roll_total < ac + 5:
				tt.reaction = 0
				tt.ac_temp = int(tt.ac_temp) + 5
				slots["1"].cur = int(slots["1"].cur) - 1
				strike.hit = false
				strike.damage = 0
				shield_triggered = true
	if "Hidden" in attacker.sheet.conditions:
		attacker.sheet.conditions.erase("Hidden")
	var dmg_res := {"damage": 0, "dropped_concentration": false, "killed": false}
	if strike.hit and int(strike.damage) > 0:
		dmg_res = _deal_damage(s, target_id, int(strike.damage), rng)
	return {
		"hit": strike.hit, "critical": strike.critical, "damage": dmg_res.damage,
		"shield_triggered": shield_triggered, "dropped_concentration": dmg_res.dropped_concentration,
		"killed": dmg_res.killed, "report": strike.report
	}

static func take_action(s: Dictionary, actor_id: String, op: String, params: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var c: Dictionary = s.get("combat_active", {})
	if c.is_empty() or active_actor(s) != actor_id:
		return {"ok": false, "error": "not_your_turn"}
	var actor: Dictionary = s.actors[actor_id]
	if "Surprised" in actor.sheet.conditions:
		return {"ok": false, "error": "surprised"}
	var t: Dictionary = c.turns[actor_id]

	match op:
		"attack":
			if int(t.action) <= 0:
				return {"ok": false, "error": "no_action"}
			var target_id: String = str(params.get("target_id", ""))
			if target_id not in s.actors or not s.actors[target_id].alive:
				return {"ok": false, "error": "invalid_target"}
			t.action = int(t.action) - 1
			var slot: String = str(params.get("slot", "main_hand"))
			var res := _perform_attack(s, actor_id, target_id, slot, rng)
			res.ok = true
			res.remaining_ft = int(t.movement_ft)
			return res

		"dash":
			if int(t.action) <= 0:
				return {"ok": false, "error": "no_action"}
			t.action = int(t.action) - 1
			t.movement_ft = int(t.movement_ft) + int(actor.sheet.speed)
			return {"ok": true, "remaining_ft": int(t.movement_ft)}

		"disengage":
			if int(t.action) <= 0:
				return {"ok": false, "error": "no_action"}
			t.action = int(t.action) - 1
			t.disengaged = true
			return {"ok": true}

		"dodge":
			if int(t.action) <= 0:
				return {"ok": false, "error": "no_action"}
			t.action = int(t.action) - 1
			t.dodging = true
			return {"ok": true}

		"hide":
			if int(t.action) <= 0:
				return {"ok": false, "error": "no_action"}
			t.action = int(t.action) - 1
			return attempt_hide(s, actor_id, rng)

		"shove":
			if int(t.action) <= 0:
				return {"ok": false, "error": "no_action"}
			var target_id: String = str(params.get("target_id", ""))
			if target_id not in s.actors or not s.actors[target_id].alive:
				return {"ok": false, "error": "invalid_target"}
			t.action = int(t.action) - 1
			var check := Effects._resolve_check(s, actor_id, {"kind": "contested", "skill": "athletics", "contested_by": target_id + ":athletics"}, rng)
			if check.success and "Prone" not in s.actors[target_id].sheet.conditions:
				s.actors[target_id].sheet.conditions.append("Prone")
			return {"ok": true, "success": check.success, "report": check.report}

		"cast_spell":
			return _cast_combat_spell(s, actor_id, str(params.get("spell_id", "")), params, rng)

		"stunt":
			var cost: String = str(params.get("cost", "action"))
			if cost not in ["action", "bonus_action"] or int(t[cost]) <= 0:
				return {"ok": false, "error": "no_" + cost}
			t[cost] = int(t[cost]) - 1
			var res := Effects.execute_turn_plan(s, actor_id, params.get("plan", {}), rng)
			# If the stunt ignited/created a fire surface onto an existing oil/web surface, resolve combo!
			if params.has("combo_hex") and params.has("combo_element"):
				var combo := trigger_element(s, str(actor.site_id), int(params.combo_hex), str(params.combo_element), rng)
				res.combo = combo
			return res

	return {"ok": false, "error": "unknown_action"}

static func _cast_combat_spell(s: Dictionary, caster_id: String, spell_id: String, params: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var sp := Spells.get_spell(spell_id)
	if sp.is_empty():
		return {"ok": false, "error": "unknown_spell"}
	var c: Dictionary = s.combat_active
	var t: Dictionary = c.turns[caster_id]
	var cost: String = str(sp.casting_time)
	if cost in ["action", "bonus_action"] and int(t[cost]) <= 0:
		return {"ok": false, "error": "no_" + cost}
	var caster: Dictionary = s.actors[caster_id]
	var tier := int(sp.tier)
	if tier > 0:
		var slot_rec: Dictionary = caster.sheet.spellcasting.slots.get(str(tier), {})
		if int(slot_rec.get("cur", 0)) <= 0:
			return {"ok": false, "error": "no_spell_slot"}
		slot_rec.cur = int(slot_rec.cur) - 1
	if cost in ["action", "bonus_action"]:
		t[cost] = int(t[cost]) - 1
	if bool(sp.get("concentration", false)):
		_break_concentration(s, caster_id)
		caster.sheet.spellcasting.concentration = spell_id

	var site_id: String = str(caster.site_id)
	var spell_ab: String = str(caster.sheet.spellcasting.get("ability", "int"))
	if spell_ab.is_empty():
		spell_ab = "int"
	var spell_mod := Character.modifier(caster.sheet.abilities, spell_ab)
	var spell_dc := 8 + Character.proficiency(int(caster.sheet.level)) + spell_mod
	var target_id: String = str(params.get("target_id", ""))
	var target_hex: int = int(params.get("target_hex", s.actors[target_id].at if target_id in s.actors else caster.at))

	match str(sp.mode):
		"heal":
			if target_id not in s.actors or not s.actors[target_id].alive:
				return {"ok": false, "error": "invalid_target"}
			var dice: Array = sp.heal_dice
			var amt := Rules.roll(rng, int(dice[0]), int(dice[1])) + (spell_mod if sp.get("add_spell_mod", false) else 0)
			var tgt: Dictionary = s.actors[target_id]
			tgt.sheet.hp = mini(int(tgt.sheet.max_hp), int(tgt.sheet.hp) + maxi(1, amt))
			tgt.downed = false
			tgt.sheet.conditions.erase("Unconscious")
			return {"ok": true, "spell": spell_id, "healed": amt}

		"surface":
			var affected_hexes := _hexes_in_radius(target_hex, int(sp.aoe_radius))
			var combos := []
			for hx in affected_hexes:
				var r := apply_surface(s, site_id, hx, str(sp.surface), 3, rng)
				if not str(r.get("combo", "")).is_empty():
					combos.append(r)
			return {"ok": true, "spell": spell_id, "surface": sp.surface, "hexes": affected_hexes.size(), "combos": combos}

		"attack", "save", "auto":
			var targets := []
			if str(sp.aoe) != "none":
				var hexes := _hexes_in_radius(target_hex, int(sp.aoe_radius))
				for aid in Entities.actors_at_site(s, site_id, false):
					if int(s.actors[aid].at) in hexes:
						targets.append(aid)
			elif target_id in s.actors and s.actors[target_id].alive:
				targets.append(target_id)
			var hits := []
			for tid in targets:
				var dmg := 0
				var applied_cond := ""
				if sp.has("damage_dice"):
					var dice: Array = sp.damage_dice
					dmg = Rules.roll(rng, int(dice[0]), int(dice[1])) + int(sp.get("damage_flat", 0))
				if sp.mode == "save":
					var sv := Character.save(Effects._sheet_for_check(s.actors[tid]), str(sp.save), spell_dc, rng)
					if sv.success:
						dmg = floori(dmg / 2.0) if sp.get("half_on_save", false) else 0
					elif sp.has("condition"):
						applied_cond = str(sp.condition)
						if applied_cond not in s.actors[tid].sheet.conditions:
							s.actors[tid].sheet.conditions.append(applied_cond)
				var dres := _deal_damage(s, tid, dmg, rng) if dmg > 0 else {"damage": 0, "dropped_concentration": false, "killed": false}
				hits.append({"target": tid, "damage": dres.damage, "condition": applied_cond, "dropped_concentration": dres.dropped_concentration})
			var combo := {}
			if sp.has("element"):
				combo = trigger_element(s, site_id, target_hex, str(sp.element), rng)
			return {"ok": true, "spell": spell_id, "hits": hits, "combo": combo}

	return {"ok": true, "spell": spell_id}

static func run_autopilot_turn(s: Dictionary, actor_id: String, rng: RandomNumberGenerator) -> Dictionary:
	var c: Dictionary = s.get("combat_active", {})
	if c.is_empty() or active_actor(s) != actor_id:
		return {"ok": false}
	var is_party: bool = actor_id in s.party_ids
	var target := ""
	for aid in c.order:
		if aid != actor_id and s.actors[aid].alive and ((aid in s.party_ids) != is_party):
			target = aid
			break
	if target.is_empty():
		return {"ok": true, "op": "pass"}
	var res := take_action(s, actor_id, "attack", {"target_id": target}, rng)
	end_turn(s)
	return {"ok": true, "op": "attack", "target": target, "result": res}

# --- Out-of-Combat Utility Spells ---

static func cast_utility_spell(s: Dictionary, caster_id: String, spell_id: String, params := {}) -> Dictionary:
	var sp := Spells.get_spell(spell_id)
	if sp.is_empty() or sp.get("mode") != "utility" or caster_id not in s.actors:
		return {"ok": false, "error": "not_utility_spell"}
	var caster: Dictionary = s.actors[caster_id]
	var tier := int(sp.tier)
	if tier > 0:
		var slot_rec: Dictionary = caster.sheet.spellcasting.slots.get(str(tier), {})
		if int(slot_rec.get("cur", 0)) <= 0:
			return {"ok": false, "error": "no_spell_slot"}
		slot_rec.cur = int(slot_rec.cur) - 1
	if bool(sp.get("concentration", false)):
		_break_concentration(s, caster_id)
		caster.sheet.spellcasting.concentration = spell_id

	var site_id: String = str(caster.site_id)
	match str(sp.utility):
		"unlock": # Knock
			var portal_id: String = str(params.get("portal_id", ""))
			var prop_id: String = str(params.get("prop_id", ""))
			if not portal_id.is_empty() and portal_id in s.sites[site_id].portals:
				s.sites[site_id].portals[portal_id].locked_dc = 0
				return {"ok": true, "unlocked": portal_id}
			if not prop_id.is_empty() and prop_id in s.sites[site_id].props:
				Entities.unlock_prop(s, site_id, prop_id)
				return {"ok": true, "unlocked": prop_id}
			return {"ok": false, "error": "no_lock_target"}
		"invisibility":
			var tid: String = str(params.get("target_id", caster_id))
			if tid not in s.actors:
				return {"ok": false, "error": "invalid_target"}
			if "Invisible" not in s.actors[tid].sheet.conditions:
				s.actors[tid].sheet.conditions.append("Invisible")
			return {"ok": true, "target": tid, "condition": "Invisible"}
		"guidance":
			var tid: String = str(params.get("target_id", caster_id))
			if tid not in s.actors:
				return {"ok": false, "error": "invalid_target"}
			if "Guided" not in s.actors[tid].sheet.conditions:
				s.actors[tid].sheet.conditions.append("Guided")
			return {"ok": true, "target": tid, "condition": "Guided"}
		"light":
			var pid := Entities.add_prop(s, site_id, {"kind": "light_orb", "label": "Arcane Light", "at": int(caster.at), "tags": ["light_source"], "lit": true})
			return {"ok": true, "prop_id": pid}
	return {"ok": true}

# --- Campaign Clock & Rest Economy ---

static func short_rest(s: Dictionary, actor_id: String, rng: RandomNumberGenerator) -> Dictionary:
	if actor_id not in s.actors or not s.actors[actor_id].alive:
		return {"ok": false, "error": "invalid_actor"}
	var used := int(s.get("short_rests_today", 0))
	if used >= MAX_SHORT_RESTS:
		return {"ok": false, "error": "short_rest_limit"}
	var actor: Dictionary = s.actors[actor_id]
	var healed := 0
	var hd: Dictionary = actor.sheet.hit_dice
	for die_key in hd:
		if int(hd[die_key]) > 0 and int(actor.sheet.hp) < int(actor.sheet.max_hp):
			hd[die_key] = int(hd[die_key]) - 1
			var sides := int(str(die_key).trim_prefix("d"))
			var con_mod := Character.modifier(actor.sheet.abilities, "con")
			var roll := maxi(1, Rules.roll(rng, 1, sides) + con_mod)
			var gain := mini(int(actor.sheet.max_hp) - int(actor.sheet.hp), roll)
			actor.sheet.hp = int(actor.sheet.hp) + gain
			healed += gain
			break
	s.short_rests_today = used + 1
	Effects._advance_clock(s, 60)
	Schedules.sync_schedules(s)
	return {"ok": true, "healed": healed, "clock": s.clock.duplicate()}

static func supply_total(s: Dictionary, holders := []) -> int:
	# Tally Camp Supplies across active party inventories
	var available := int(s.get("camp_supplies", 0))
	for aid in s.party_ids:
		if aid not in s.actors:
			continue
		for iid in s.actors[aid].inventory:
			var inst: Dictionary = s.items.get(iid, {})
			if inst.get("category") == "supply":
				var per := int(Items.template(inst).get("supply_value", 10))
				var total := per * int(inst.qty)
				available += total
				holders.append({"actor_id": aid, "item_id": iid, "per": per})
	return available

static func spend_supplies(s: Dictionary, supply_cost: int) -> bool:
	var holders := []
	var available := supply_total(s, holders)
	if available < supply_cost:
		return false
	var pooled := mini(supply_cost, int(s.get("camp_supplies", 0)))
	if pooled > 0:
		s.camp_supplies -= pooled
	var remaining := supply_cost - pooled
	for h in holders:
		if remaining <= 0:
			break
		var inst: Dictionary = s.items[h.item_id]
		var units_needed := ceili(float(remaining) / float(h.per))
		var take := mini(int(inst.qty), units_needed)
		remaining -= take * int(h.per)
		if take >= int(inst.qty):
			s.actors[h.actor_id].inventory.erase(h.item_id)
			s.items.erase(h.item_id)
		else:
			inst.qty = int(inst.qty) - take
	if remaining < 0:
		s.camp_supplies = int(s.get("camp_supplies",0)) - remaining
	return true

static func long_rest(s: Dictionary, supply_cost := LONG_REST_COST) -> Dictionary:
	if not spend_supplies(s,supply_cost):
		return {"ok":false,"error":"insufficient_supplies","available":supply_total(s),"needed":supply_cost}
	# Restore party & camp HP, spell slots, half Hit Dice, clear short-rest counter
	for aid in s.party_ids + s.camp_ids:
		if aid not in s.actors or not s.actors[aid].alive:
			continue
		var a: Dictionary = s.actors[aid]
		a.sheet.hp = int(a.sheet.max_hp)
		a.downed = false
		a.sheet.conditions.clear()
		a.sheet.spellcasting.concentration = ""
		for tier in a.sheet.spellcasting.slots:
			a.sheet.spellcasting.slots[tier].cur = int(a.sheet.spellcasting.slots[tier].max)
		for die_key in a.sheet.hit_dice:
			var lv := int(a.sheet.level)
			a.sheet.hit_dice[die_key] = mini(lv, int(a.sheet.hit_dice[die_key]) + maxi(1, floori(lv / 2.0)))
	s.short_rests_today = 0
	Effects._advance_clock(s, 480)
	var moved := Schedules.sync_schedules(s)
	return {"ok": true, "supplies_spent": supply_cost, "clock": s.clock.duplicate(), "schedules_moved": moved.size()}
