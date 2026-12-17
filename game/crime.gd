extends RefCounted

# Witness Detection, Stealth & Full BG3 Crime Confrontation Loop.
# Unseen crimes succeed silently. Witnessed crimes halt exploration and open
# a confrontation supporting: Talk (Persuasion/Deception/Intimidation),
# Bribe/Pay Fine, Surrender (Jail/Captivity + Jailbreak), or Fight (Grid Combat).

const Grid = preload("res://game/board.gd")
const Entities = preload("res://engine/entities.gd")
const Effects = preload("res://game/effects.gd")

const CRIME_DC = {
	"theft": "medium",      # DC 13
	"trespass": "easy",     # DC 10
	"vandalism": "medium",  # DC 13
	"assault": "hard",      # DC 16
	"murder": "very_hard"   # DC 20
}

static func _hex_dist(a: int, b: int) -> int:
	# Compact axial/grid fallback distance when full board geometry isn't attached
	var ax := a % 16
	var ay := int(a / 16)
	var bx := b % 16
	var by := int(b / 16)
	return maxi(absi(ax - bx), absi(ay - by))

static func detect_witnesses(s: Dictionary, culprit_id: String, crime_hex: int, radius := 6, los_fn := Callable()) -> Array:
	if culprit_id not in s.actors:
		return []
	var culprit: Dictionary = s.actors[culprit_id]
	var site_id: String = str(culprit.site_id)
	var hidden: bool = "Invisible" in culprit.sheet.conditions
	var witnesses := []
	for aid in Entities.actors_at_site(s, site_id, false):
		if aid == culprit_id or aid in s.party_ids:
			continue
		var npc: Dictionary = s.actors[aid]
		if npc.control != "npc":
			continue
		var distance := Grid.hex_distance(s.scene,npc.at,crime_hex) if s.has("scene") else _hex_dist(npc.at,crime_hex)
		if distance > radius:
			continue
		if hidden:
			continue
		if los_fn.is_valid() and not los_fn.call(int(npc.at), crime_hex):
			continue
		witnesses.append(aid)
	return witnesses

static func report_crime(
	s: Dictionary,
	culprit_id: String,
	crime_kind: String,
	crime_hex: int,
	options := {},
	los_fn := Callable()
) -> Dictionary:
	var radius: int = int(options.get("radius", 6))
	var witnesses := detect_witnesses(s, culprit_id, crime_hex, radius, los_fn)
	if witnesses.is_empty():
		# Unseen crime succeeds silently!
		return {"caught": false, "silent": true, "witnesses": []}
	var primary: String = witnesses[0]
	var fine_gp: int = maxi(5, int(options.get("fine_gp", 25)))
	var stolen_item: String = str(options.get("stolen_item_id", ""))
	var victim_id: String = str(options.get("victim_id", primary))
	s.confrontation = {
		"culprit_id": culprit_id,
		"witness_id": primary,
		"all_witnesses": witnesses,
		"victim_id": victim_id,
		"crime": crime_kind,
		"fine_gp": fine_gp,
		"stolen_item_id": stolen_item,
		"site_id": str(s.actors[culprit_id].site_id),
		"options": ["talk", "pay_fine", "bribe", "surrender", "fight"]
	}
	Effects.apply_effect(s, culprit_id, {"op": "alert_witnesses", "crime": crime_kind, "culprit": culprit_id})
	return {"caught": true, "silent": false, "confrontation": s.confrontation.duplicate(true)}

static func _allied_guards(s: Dictionary, witness_id: String) -> Array:
	var out := [witness_id]
	if witness_id not in s.actors:
		return out
	var w: Dictionary = s.actors[witness_id]
	var fac: String = str(w.faction_id)
	for aid in Entities.actors_at_site(s, str(w.site_id), false):
		if aid != witness_id and aid not in s.party_ids and s.actors[aid].control == "npc":
			if str(s.actors[aid].faction_id) == fac:
				out.append(aid)
	return out

static func resolve_confrontation(s: Dictionary, choice: String, rng: RandomNumberGenerator, skill := "persuasion", jail_spec := {}) -> Dictionary:
	if not s.get("confrontation") is Dictionary or s.confrontation.is_empty():
		return {"ok": false, "error": "no_confrontation"}
	var conf: Dictionary = s.confrontation
	var culprit_id: String = str(conf.culprit_id)
	var witness_id: String = str(conf.witness_id)
	var victim_id: String = str(conf.victim_id)
	var fine_gp: int = int(conf.fine_gp)
	var stolen_item: String = str(conf.stolen_item_id)
	var guards := _allied_guards(s, witness_id)

	match choice:
		"talk":
			var social := skill.to_lower() if skill.to_lower() in ["persuasion", "deception", "intimidation"] else "persuasion"
			var dc_tier: String = str(CRIME_DC.get(str(conf.crime), "medium"))
			var plan := {
				"intent": "confrontation_talk",
				"checks": [{"actor": culprit_id, "kind": "skill", "skill": social, "dc_tier": dc_tier}],
				"on_success": [{"op": "record_fact", "kind": "confrontation_cleared", "summary": "%s talked their way out of %s." % [s.actors[culprit_id].name, conf.crime]}],
				"on_failure": [
					{"op": "shift_disposition", "actor": witness_id, "delta": -2},
					{"op": "start_combat", "aggressors": guards}
				]
			}
			var res := Effects.execute_turn_plan(s, culprit_id, plan, rng)
			s.erase("confrontation")
			return {"ok": true, "branch": "talk", "passed": res.all_passed, "execution": res}

		"pay_fine":
			if int(s.actors[culprit_id].gold_gp) < fine_gp:
				return {"ok": false, "error": "insufficient_gold", "needed": fine_gp}
			var ops := [{"op": "transfer_gold", "from": culprit_id, "to": witness_id, "amount": fine_gp}]
			if not stolen_item.is_empty() and stolen_item in s.actors[culprit_id].inventory and victim_id in s.actors:
				ops.append({"op": "transfer_item", "item_id": stolen_item, "from": culprit_id, "to": victim_id})
			ops.append({"op": "record_fact", "kind": "fine_paid", "summary": "%s paid a %d gp fine for %s." % [s.actors[culprit_id].name, fine_gp, conf.crime]})
			var res := Effects.execute_turn_plan(s, culprit_id, {"intent": "pay_fine", "effects": ops}, rng)
			s.erase("confrontation")
			return {"ok": true, "branch": "pay_fine", "execution": res}

		"bribe":
			var bribe_cost: int = maxi(10, roundi(fine_gp * 1.2))
			if int(s.actors[culprit_id].gold_gp) < bribe_cost:
				return {"ok": false, "error": "insufficient_gold", "needed": bribe_cost}
			var ops := [
				{"op": "transfer_gold", "from": culprit_id, "to": witness_id, "amount": bribe_cost},
				{"op": "record_fact", "kind": "bribe", "public": false, "summary": "%s bribed %s (%d gp) to look away." % [s.actors[culprit_id].name, s.actors[witness_id].name, bribe_cost]}
			]
			var res := Effects.execute_turn_plan(s, culprit_id, {"intent": "bribe", "effects": ops}, rng)
			s.erase("confrontation")
			return {"ok": true, "branch": "bribe", "execution": res}

		"surrender":
			# Confine culprit in local gaol/cellar cell with a real locked door for jailbreak gameplay!
			var jail_site: String = str(jail_spec.get("site_id", conf.site_id))
			if jail_site not in s.sites:
				jail_site = Entities.next_id(s, "site")
				s.sites[jail_site] = {
					"id": jail_site, "name": "Local Gaol", "description": "Damp stone cells behind iron bars.",
					"prefab": "prison_cells", "indoors": true, "biome": "temperate", "lighting": "torch",
					"props": {}, "portals": {}, "surfaces": {}, "seen": []
				}
			var cell_hex: int = int(jail_spec.get("cell_hex", 1))
			var culprit: Dictionary = s.actors[culprit_id]
			culprit.site_id = jail_site
			culprit.at = cell_hex
			culprit.captive = true
			# Return stolen item & confiscate equipped main_hand into an evidence chest outside the cell
			if not stolen_item.is_empty() and stolen_item in culprit.inventory and victim_id in s.actors:
				Entities.transfer_item(s, culprit_id, victim_id, stolen_item)
			var confiscated := []
			var mh: String = str(culprit.equipment.get("main_hand", ""))
			if not mh.is_empty():
				Entities.unequip_item(s, culprit_id, "main_hand")
				culprit.inventory.erase(mh)
				confiscated.append(mh)
			var evidence_id := Entities.add_prop(s, jail_site, {
				"kind": "chest", "label": "Evidence Chest", "at": cell_hex + 2,
				"tags": ["container", "lockable"], "locked_dc": 13, "open": false, "contents": confiscated
			})
			var cell_door := Entities.add_portal(s, jail_site, {
				"label": "Iron Cell Door", "at": cell_hex + 1, "to_site": str(conf.site_id),
				"to_tile": 0, "kind": "door", "locked_dc": 14, "discovered": true
			})
			s.erase("confrontation")
			return {
				"ok": true, "branch": "surrender", "jail_site": jail_site,
				"cell_door": cell_door, "evidence_chest": evidence_id
			}

		"fight":
			var res := Effects.execute_turn_plan(s, culprit_id, {
				"intent": "refuse_arrest",
				"effects": [{"op": "start_combat", "aggressors": guards}]
			}, rng)
			s.erase("confrontation")
			return {"ok": true, "branch": "fight", "execution": res}

	return {"ok": false, "error": "invalid_choice"}
