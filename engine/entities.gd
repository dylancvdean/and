extends RefCounted

# Unified v5 Entity, Actor, Prop, Portal, Surface & Inventory Engine.
# Every creature (PC, companion, camp companion, NPC, monster), object,
# container, corpse, portal, and item instance lives in one consistent schema.

const Items = preload("res://rules/items.gd")
const Classes = preload("res://rules/srd_classes.gd")

const MAX_ACTIVE_PARTY = 4
const CONTROLS = ["player", "companion", "npc"]
const DISPOSITIONS = ["allied", "friendly", "neutral", "wary", "hostile"]
const PROP_TAGS = [
	"container", "lockable", "destructible", "flammable",
	"light_source", "readable", "trap", "climbable", "door", "furniture", "corpse"
]
const PORTAL_KINDS = ["door", "gate", "stairs", "trapdoor", "road", "passage"]
const SURFACES = ["water", "oil", "fire", "ice", "acid", "poison_cloud", "web", "darkness", "fog"]

static func next_id(s: Dictionary, prefix: String) -> String:
	var n := int(s.get("next_id", 1))
	s.next_id = n + 1
	return "%s_%04d" % [prefix, n]

static func empty_equipment() -> Dictionary:
	var eq := {}
	for slot in Items.SLOTS:
		eq[slot] = ""
	return eq

static func spawn_item(s: Dictionary, catalog_id: String, overrides := {}) -> String:
	var iid := next_id(s, "item")
	var inst := Items.create_instance(iid, catalog_id, overrides)
	if inst.is_empty():
		return ""
	s.items[iid] = inst
	return iid

static func create_actor(s: Dictionary, spec: Dictionary) -> String:
	var class_id: String = str(spec.get("class_id", "fighter"))
	var species_id: String = str(spec.get("species_id", "human"))
	var bg_id: String = str(spec.get("background_id", "soldier"))
	var level := maxi(1, int(spec.get("level", 1)))
	var base_abilities: Dictionary = spec.get("abilities", {"str": 14, "dex": 12, "con": 14, "int": 10, "wis": 12, "cha": 10})
	var sheet: Dictionary = spec.get("sheet", {})
	if sheet.is_empty():
		sheet = Classes.create_sheet(class_id, species_id, bg_id, base_abilities, level)
	if sheet.is_empty():
		return ""
	var control: String = str(spec.get("control", "npc"))
	if control not in CONTROLS:
		return ""
	var disposition: String = str(spec.get("disposition", "allied" if control != "npc" else "neutral"))
	if disposition not in DISPOSITIONS:
		return ""
	var aid: String = str(spec.get("id", ""))
	if aid.is_empty():
		aid = next_id(s, "actor")
	if aid in s.actors:
		return ""
	var bg_gold := int(Classes.BACKGROUNDS.get(bg_id, {}).get("gold_gp", 10))
	var actor := {
		"id": aid,
		"name": str(spec.get("name", "Traveler")).strip_edges().left(48),
		"species": species_id,
		"control": control,
		"seat": str(spec.get("seat", "")),
		"faction_id": str(spec.get("faction_id", "party" if control != "npc" else "neutral")),
		"disposition": disposition,
		"site_id": str(spec.get("site_id", s.get("active_site", ""))),
		"at": int(spec.get("at", 56)),
		"facing": clampi(int(spec.get("facing", 0)), 0, 5),
		"alive": true,
		"downed": false,
		"in_camp": false,
		"bio": str(spec.get("bio", "")).strip_edges().left(240),
		"appearance": spec.get("appearance", {"sprite": "%s_%s" % [species_id, class_id], "tint": "ffffff", "portrait": ""}).duplicate(true),
		"voice": str(spec.get("voice", "profile1")),
		"sheet": sheet,
		"equipment": empty_equipment(),
		"inventory": [],
		"gold_gp": int(spec.get("gold_gp", bg_gold)),
		"merchant": spec.get("merchant", null),
		"schedule": spec.get("schedule", []).duplicate(true),
		"ai_profile": str(spec.get("ai_profile", "balanced"))
	}
	s.actors[aid] = actor
	if bool(spec.get("equip_starting", true)) and class_id in Classes.CLASSES:
		var gear: Dictionary = Classes.CLASSES[class_id].get("starting_gear", {})
		for slot in gear:
			if slot == "inventory":
				for cid in gear.inventory:
					var iid := spawn_item(s, str(cid))
					if iid:
						actor.inventory.append(iid)
			elif slot in Items.SLOTS:
				var iid := spawn_item(s, str(gear[slot]))
				if iid:
					actor.inventory.append(iid)
					equip_item(s, aid, iid, slot)
	return aid

static func add_to_party(s: Dictionary, actor_id: String) -> String:
	if actor_id not in s.actors:
		return ""
	if actor_id in s.party_ids:
		return "party"
	if actor_id in s.camp_ids:
		return "camp"
	var actor: Dictionary = s.actors[actor_id]
	if s.party_ids.size() < MAX_ACTIVE_PARTY:
		s.party_ids.append(actor_id)
		actor.in_camp = false
		return "party"
	s.camp_ids.append(actor_id)
	actor.in_camp = true
	actor.at = -1
	return "camp"

static func recruit_npc(s: Dictionary, npc_id: String) -> String:
	if npc_id not in s.actors:
		return ""
	var actor: Dictionary = s.actors[npc_id]
	if not actor.alive or actor.control != "npc":
		return ""
	actor.control = "companion"
	actor.faction_id = "party"
	actor.disposition = "allied"
	return add_to_party(s, npc_id)

static func swap_camp_member(s: Dictionary, party_actor_id: String, camp_actor_id: String) -> bool:
	if party_actor_id not in s.party_ids or camp_actor_id not in s.camp_ids:
		return false
	var out_actor: Dictionary = s.actors[party_actor_id]
	var in_actor: Dictionary = s.actors[camp_actor_id]
	if not in_actor.alive:
		return false
	var idx: int = s.party_ids.find(party_actor_id)
	var cidx: int = s.camp_ids.find(camp_actor_id)
	s.party_ids[idx] = camp_actor_id
	s.camp_ids[cidx] = party_actor_id
	in_actor.in_camp = false
	in_actor.site_id = out_actor.site_id
	in_actor.at = out_actor.at
	out_actor.in_camp = true
	out_actor.at = -1
	return true

static func equip_item(s: Dictionary, actor_id: String, inst_id: String, slot := "") -> bool:
	if actor_id not in s.actors or inst_id not in s.items:
		return false
	var actor: Dictionary = s.actors[actor_id]
	if inst_id not in actor.inventory:
		return false
	var inst: Dictionary = s.items[inst_id]
	if slot.is_empty():
		slot = str(Items.template(inst).get("slot", ""))
	if not Items.valid_slot_for(inst, slot):
		return false
	# Handle two-handed weapon conflicts between main_hand and off_hand
	if slot == "main_hand" and Items.is_two_handed(inst) and not str(actor.equipment.off_hand).is_empty():
		unequip_item(s, actor_id, "off_hand")
	elif slot == "off_hand" and not str(actor.equipment.main_hand).is_empty():
		var mh_id: String = str(actor.equipment.main_hand)
		if mh_id in s.items and Items.is_two_handed(s.items[mh_id]):
			unequip_item(s, actor_id, "main_hand")
	var prev: String = str(actor.equipment[slot])
	if not prev.is_empty():
		actor.inventory.append(prev)
	actor.inventory.erase(inst_id)
	actor.equipment[slot] = inst_id
	return true

static func unequip_item(s: Dictionary, actor_id: String, slot: String) -> bool:
	if actor_id not in s.actors or slot not in Items.SLOTS:
		return false
	var actor: Dictionary = s.actors[actor_id]
	var prev: String = str(actor.equipment.get(slot, ""))
	if prev.is_empty():
		return false
	actor.equipment[slot] = ""
	if prev not in actor.inventory:
		actor.inventory.append(prev)
	return true

static func give_item(s: Dictionary, actor_id: String, inst_id: String) -> bool:
	if actor_id not in s.actors or inst_id not in s.items:
		return false
	var actor: Dictionary = s.actors[actor_id]
	if inst_id in actor.inventory or inst_id in actor.equipment.values():
		return false
	actor.inventory.append(inst_id)
	return true

static func transfer_item(s: Dictionary, from_actor_id: String, to_actor_id: String, inst_id: String) -> bool:
	if from_actor_id not in s.actors or to_actor_id not in s.actors or from_actor_id == to_actor_id:
		return false
	var src: Dictionary = s.actors[from_actor_id]
	if inst_id not in src.inventory:
		return false
	src.inventory.erase(inst_id)
	s.actors[to_actor_id].inventory.append(inst_id)
	return true

static func add_prop(s: Dictionary, site_id: String, spec: Dictionary) -> String:
	if site_id not in s.sites:
		return ""
	var site: Dictionary = s.sites[site_id]
	var pid: String = str(spec.get("id", ""))
	if pid.is_empty():
		pid = next_id(s, "prop")
	if pid in site.props:
		return ""
	var prop := {
		"id": pid,
		"kind": str(spec.get("kind", "chest")),
		"label": str(spec.get("label", "Chest")).strip_edges().left(48),
		"at": int(spec.get("at", 0)),
		"tags": spec.get("tags", ["container"]).duplicate(),
		"hp": int(spec.get("hp", 10)),
		"max_hp": int(spec.get("max_hp", 10)),
		"ac": int(spec.get("ac", 12)),
		"locked_dc": maxi(0, int(spec.get("locked_dc", 0))),
		"key_id": str(spec.get("key_id", "")),
		"trap_dc": maxi(0, int(spec.get("trap_dc", 0))),
		"trap_effect": str(spec.get("trap_effect", "")),
		"lit": bool(spec.get("lit", false)),
		"open": bool(spec.get("open", int(spec.get("locked_dc", 0)) == 0)),
		"broken": bool(spec.get("broken", false)),
		"contents": spec.get("contents", []).duplicate(),
		"gold_gp": maxi(0, int(spec.get("gold_gp", 0))),
		"text": str(spec.get("text", "")),
		"owner_faction": str(spec.get("owner_faction", ""))
	}
	site.props[pid] = prop
	return pid

static func add_portal(s: Dictionary, site_id: String, spec: Dictionary) -> String:
	if site_id not in s.sites:
		return ""
	var site: Dictionary = s.sites[site_id]
	var pid: String = str(spec.get("id", ""))
	if pid.is_empty():
		pid = next_id(s, "portal")
	if pid in site.portals:
		return ""
	var kind: String = str(spec.get("kind", "door"))
	if kind not in PORTAL_KINDS:
		return ""
	var portal := {
		"id": pid,
		"label": str(spec.get("label", "Door")).strip_edges().left(48),
		"at": int(spec.get("at", 0)),
		"to_site": str(spec.get("to_site", "")),
		"to_tile": int(spec.get("to_tile", 0)),
		"locked_dc": maxi(0, int(spec.get("locked_dc", 0))),
		"key_id": str(spec.get("key_id", "")),
		"hidden_dc": maxi(0, int(spec.get("hidden_dc", 0))),
		"discovered": bool(spec.get("discovered", int(spec.get("hidden_dc", 0)) == 0)),
		"kind": kind
	}
	site.portals[pid] = portal
	return pid

static func kill_actor(s: Dictionary, actor_id: String) -> String:
	if actor_id not in s.actors:
		return ""
	var actor: Dictionary = s.actors[actor_id]
	if not actor.alive:
		return ""
	actor.alive = false
	actor.downed = false
	actor.sheet.hp = 0
	var site_id: String = str(actor.site_id)
	if site_id not in s.sites or int(actor.at) < 0:
		return ""
	var loot := []
	for slot in Items.SLOTS:
		var iid: String = str(actor.equipment.get(slot, ""))
		if not iid.is_empty():
			loot.append(iid)
			actor.equipment[slot] = ""
	for iid in actor.inventory:
		loot.append(iid)
	actor.inventory.clear()
	var gold := int(actor.gold_gp)
	actor.gold_gp = 0
	return add_prop(s, site_id, {
		"id": "corpse_" + actor_id,
		"kind": "corpse",
		"label": "%s's remains" % actor.name,
		"at": int(actor.at),
		"tags": ["container", "corpse"],
		"open": true,
		"locked_dc": 0,
		"contents": loot,
		"gold_gp": gold
	})

static func unlock_prop(s: Dictionary, site_id: String, prop_id: String) -> bool:
	if site_id not in s.sites or prop_id not in s.sites[site_id].props:
		return false
	var prop: Dictionary = s.sites[site_id].props[prop_id]
	prop.locked_dc = 0
	prop.open = true
	return true

static func loot_item(s: Dictionary, actor_id: String, site_id: String, prop_id: String, inst_id: String) -> bool:
	if actor_id not in s.actors or site_id not in s.sites or prop_id not in s.sites[site_id].props:
		return false
	var actor: Dictionary = s.actors[actor_id]
	var prop: Dictionary = s.sites[site_id].props[prop_id]
	if not actor.alive or int(prop.locked_dc) > 0 or not prop.open:
		return false
	if inst_id not in prop.contents or inst_id not in s.items:
		return false
	prop.contents.erase(inst_id)
	actor.inventory.append(inst_id)
	return true

static func loot_all(s: Dictionary, actor_id: String, site_id: String, prop_id: String) -> Dictionary:
	if actor_id not in s.actors or site_id not in s.sites or prop_id not in s.sites[site_id].props:
		return {}
	var actor: Dictionary = s.actors[actor_id]
	var prop: Dictionary = s.sites[site_id].props[prop_id]
	if not actor.alive or int(prop.locked_dc) > 0 or not prop.open:
		return {}
	var taken_items: Array = prop.contents.duplicate()
	for iid in taken_items:
		actor.inventory.append(iid)
	prop.contents.clear()
	var taken_gold := int(prop.gold_gp)
	actor.gold_gp = int(actor.gold_gp) + taken_gold
	prop.gold_gp = 0
	return {"items": taken_items, "gold_gp": taken_gold}

static func buy_price(inst: Dictionary, merchant: Dictionary) -> int:
	var markup := float(merchant.get("markup", 1.0))
	return maxi(1, roundi(float(inst.get("value_gp", 1)) * int(inst.get("qty", 1)) * markup))

static func sell_price(inst: Dictionary) -> int:
	return maxi(1, floori(float(inst.get("value_gp", 1)) * int(inst.get("qty", 1)) * 0.5))

static func buy_item(s: Dictionary, buyer_id: String, merchant_id: String, inst_id: String) -> Dictionary:
	if buyer_id not in s.actors or merchant_id not in s.actors or inst_id not in s.items:
		return {"error": "invalid_target"}
	var buyer: Dictionary = s.actors[buyer_id]
	var seller: Dictionary = s.actors[merchant_id]
	if not buyer.alive or not seller.alive or not seller.get("merchant") is Dictionary:
		return {"error": "not_merchant"}
	if seller.disposition == "hostile":
		return {"error": "hostile"}
	if inst_id not in seller.inventory:
		return {"error": "not_in_stock"}
	var price := buy_price(s.items[inst_id], seller.merchant)
	if int(buyer.gold_gp) < price:
		return {"error": "insufficient_gold", "cost": price}
	buyer.gold_gp = int(buyer.gold_gp) - price
	seller.gold_gp = int(seller.gold_gp) + price
	seller.inventory.erase(inst_id)
	buyer.inventory.append(inst_id)
	return {"ok": true, "item_id": inst_id, "cost_gp": price}

static func sell_item(s: Dictionary, seller_id: String, merchant_id: String, inst_id: String) -> Dictionary:
	if seller_id not in s.actors or merchant_id not in s.actors or inst_id not in s.items:
		return {"error": "invalid_target"}
	var pc: Dictionary = s.actors[seller_id]
	var merchant: Dictionary = s.actors[merchant_id]
	if not pc.alive or not merchant.alive or not merchant.get("merchant") is Dictionary:
		return {"error": "not_merchant"}
	if merchant.disposition == "hostile":
		return {"error": "hostile"}
	if inst_id not in pc.inventory:
		return {"error": "not_carried"}
	var payout := sell_price(s.items[inst_id])
	if int(merchant.gold_gp) < payout:
		return {"error": "merchant_low_gold", "payout": payout}
	merchant.gold_gp = int(merchant.gold_gp) - payout
	pc.gold_gp = int(pc.gold_gp) + payout
	pc.inventory.erase(inst_id)
	merchant.inventory.append(inst_id)
	return {"ok": true, "item_id": inst_id, "payout_gp": payout}

static func actors_at_site(s: Dictionary, site_id: String, include_dead := false) -> Array:
	var out := []
	for aid in s.actors:
		var a: Dictionary = s.actors[aid]
		if a.site_id == site_id and not a.in_camp and (include_dead or a.alive):
			out.append(aid)
	out.sort()
	return out

static func valid_entities(s: Dictionary) -> bool:
	if not s.get("actors") is Dictionary or not s.get("items") is Dictionary or not s.get("sites") is Dictionary:
		return false
	if not s.get("party_ids") is Array or not s.get("camp_ids") is Array:
		return false
	if s.party_ids.size() > MAX_ACTIVE_PARTY:
		return false
	for aid in s.party_ids:
		if aid not in s.actors or aid in s.camp_ids or s.actors[aid].in_camp:
			return false
	for aid in s.camp_ids:
		if aid not in s.actors or not s.actors[aid].in_camp:
			return false
	# Validate every item instance and enforce single-owner uniqueness across actors & props
	for iid in s.items:
		var item = s.items[iid]
		if not item is Dictionary or item.get("id") != iid or item.get("catalog_id") not in Items.CATALOG:
			return false
		if int(item.get("qty", 0)) < 1 or int(item.get("value_gp", -1)) < 0:
			return false
	var owners := {}
	for aid in s.actors:
		var a = s.actors[aid]
		if not a is Dictionary or a.get("id") != aid or a.get("control") not in CONTROLS or a.get("disposition") not in DISPOSITIONS:
			return false
		if not a.get("equipment") is Dictionary or not a.get("inventory") is Array or int(a.get("gold_gp", -1)) < 0:
			return false
		for slot in Items.SLOTS:
			var iid: String = str(a.equipment.get(slot, ""))
			if iid.is_empty():
				continue
			if iid not in s.items or iid in owners or not Items.valid_slot_for(s.items[iid], slot):
				return false
			owners[iid] = "actor:" + aid
		for iid in a.inventory:
			if not iid is String or iid not in s.items or iid in owners:
				return false
			owners[iid] = "actor:" + aid
	for sid in s.sites:
		var site = s.sites[sid]
		if not site is Dictionary or not site.get("props") is Dictionary or not site.get("portals") is Dictionary or not site.get("surfaces") is Dictionary:
			return false
		for pid in site.props:
			var prop = site.props[pid]
			if not prop is Dictionary or prop.get("id") != pid or not prop.get("contents") is Array:
				return false
			for iid in prop.contents:
				if not iid is String or iid not in s.items or iid in owners:
					return false
				owners[iid] = "prop:" + sid + ":" + pid
		for pid in site.portals:
			var portal = site.portals[pid]
			if not portal is Dictionary or portal.get("id") != pid or portal.get("kind") not in PORTAL_KINDS:
				return false
	return true
