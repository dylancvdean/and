extends RefCounted

# Runtime reducers and projections for the hex campaign. Party and resident
# records own character state. Only item ownership and equipment live in
# loadouts. Rules sheets are short-lived inputs, never saved actor mirrors.

const Party = preload("res://game/party.gd")
const Items = preload("res://rules/items.gd")
const SRDClasses = preload("res://rules/srd_classes.gd")
const SRDSpells = preload("res://rules/srd_spells.gd")
const Effects = preload("res://game/effects.gd")
const Schedules = preload("res://game/schedules.gd")
const Crime = preload("res://game/crime.gd")
const Dialogue = preload("res://game/dialogue.gd")
const CompanionAI = preload("res://game/companion_ai.gd")
const Combat = preload("res://game/combat.gd")
const LongMemory = preload("res://engine/long_memory.gd")
const World = preload("res://game/world.gd")
const Residents = preload("res://game/residents.gd")
const Quests = preload("res://game/quests.gd")
const Chronicle = preload("res://game/chronicle.gd")
const Grid = preload("res://game/board.gd")

const CLASS_STARTER_GEAR = {
	"fighter": ["longsword", "chain_mail", "shield", "potion_of_healing"],
	"wizard": ["quarterstaff", "dagger", "potion_of_healing"],
	"cleric": ["mace", "scale_mail", "shield", "potion_of_healing"],
	"ranger": ["longbow", "shortsword", "studded_leather", "potion_of_healing"],
	"paladin": ["longsword", "chain_mail", "shield", "potion_of_healing"],
	"rogue": ["rapier", "dagger", "leather_armor", "thieves_tools", "potion_of_healing"],
	"barbarian": ["greataxe", "handaxe", "potion_of_healing"],
	"bard": ["rapier", "leather_armor", "potion_of_healing"],
	"druid": ["quarterstaff", "leather_armor", "potion_of_healing"],
	"monk": ["shortsword", "dagger", "potion_of_healing"],
	"sorcerer": ["dagger", "potion_of_healing"],
	"warlock": ["dagger", "leather_armor", "potion_of_healing"]
}

const ROLE_STOCK = {
	"tinker": ["torch", "oil_flask", "hempen_rope", "crowbar", "camp_supplies", "thieves_tools", "travelers_cloak"],
	"peddler": ["torch", "oil_flask", "hempen_rope", "camp_supplies", "travelers_boots", "travelers_cloak", "healers_kit"],
	"merchant": ["torch", "oil_flask", "hempen_rope", "camp_supplies", "healers_kit", "potion_of_healing", "travelers_cloak"],
	"smith": ["dagger", "handaxe", "shortsword", "longsword", "shield", "iron_helm", "leather_armor"],
	"guard": ["dagger", "shortsword", "shield", "torch", "hempen_rope", "camp_supplies"],
	"knight": ["dagger", "longsword", "shield", "iron_helm", "camp_supplies", "healers_kit"],
	"apothec": ["healers_kit", "potion_of_healing", "antitoxin", "oil_flask", "alchemists_fire", "camp_supplies"],
	"herb": ["healers_kit", "potion_of_healing", "antitoxin", "camp_supplies", "torch"],
	"default": ["torch", "hempen_rope", "oil_flask", "camp_supplies", "dagger", "travelers_boots", "healers_kit"]
}

const DEFAULT_SPELLS = {
	"wizard": ["fire_bolt", "ray_of_frost", "light", "mage_hand", "magic_missile", "shield", "burning_hands", "grease", "misty_step", "web", "fireball"],
	"cleric": ["sacred_flame", "guidance", "light", "cure_wounds", "healing_word", "bless", "guiding_bolt"],
	"ranger": ["goodberry", "hunters_mark", "pass_without_trace", "cure_wounds"],
	"paladin": ["cure_wounds", "bless", "shield_of_faith", "smite"],
	"bard": ["vicious_mockery", "healing_word", "faerie_fire", "invisibility"],
	"druid": ["produce_flame", "guidance", "goodberry", "entangle", "healing_word"],
	"sorcerer": ["fire_bolt", "light", "burning_hands", "shield", "misty_step", "fireball"],
	"warlock": ["eldritch_blast", "hex", "misty_step"]
}

const SURFACE_SPELLS = {
	"fire_bolt":"fire", "burning_hands":"fire", "fireball":"fire", "produce_flame":"fire",
	"grease":"oil", "web":"web", "entangle":"web", "ray_of_frost":"ice", "acid_splash":"acid"
}

static func exploration_spells(pc: Dictionary) -> Array:
	var cls := _srd_class_for(pc.role)
	var available := []
	for sid in DEFAULT_SPELLS.get(cls,[]):
		var spell := SRDSpells.get_spell(sid)
		if cls not in spell.get("classes",[]) or spell.tier > 4:
			continue
		if spell.tier > 0 and Party.Character.slot_count(pc,spell.tier) <= 0:
			continue
		if sid in SURFACE_SPELLS or spell.get("utility") in ["invisibility","guidance","light"] or (spell.mode == "heal" and pc.hp < pc.max_hp):
			available.append(sid)
	return available

static func _srd_bg(raw: String) -> String:
	var low := raw.to_lower().replace(" ", "_")
	return low if low in SRDClasses.BACKGROUNDS else "outlander"

static func _srd_class_for(role: String) -> String:
	var low := role.to_lower()
	if low in SRDClasses.CLASSES:
		return low
	return str(Party.ROLE_TO_SRD.get(role, "fighter"))


const ROOT_DEFAULTS = {
	"items": {}, "loadouts": {}, "camp_supplies": 80, "short_rests_today": 0,
	"trade_log": {}, "bounties": {}, "active_confrontation": {}, "companion_bonds": {},
	"npc_dossiers": {}, "schedule_phases": {}, "next_id": 1
}

static func migrate(s: Dictionary) -> bool:
	var old = s.get("v5", {})
	if not old is Dictionary or not old.get("actors", {}) is Dictionary or not old.get("sites", {}) is Dictionary:
		return false
	for key in ROOT_DEFAULTS:
		if not s.has(key):
			s[key] = old.get(key, ROOT_DEFAULTS[key])
			if s[key] is Dictionary:
				s[key] = s[key].duplicate(true)
	if not s.loadouts is Dictionary or not old.get("chronicle",{}) is Dictionary or not old.get("dossiers",{}) is Dictionary:
		return false
	if not s.has("memory"):
		s.memory = {"chronicle":old.get("chronicle", {"facts":[], "next":1})}
		if old.has("dossiers"):
			s.memory.dossiers = old.dossiers
		LongMemory.ensure(s.memory)
	if not s.has("clock_minutes"):
		s.clock_minutes = old.get("clock_minutes", 480 + int(s.turn) * 10)
		s.clock_turn = old.get("clock_turn",s.turn)
	for id in old.get("actors",{}):
		var a = old.actors[id]
		if not a is Dictionary:
			return false
		var gear := {"inventory":a.get("inventory",[]),"equipment":a.get("equipment",{})}
		if a.has("stock"):
			gear.stock = a.stock
		if id != "host" or not s.has("quests"):
			gear.gold_gp = a.get("gold_gp",0)
		s.loadouts[id] = gear
	for id in old.get("sites",{}):
		if not old.sites[id] is Dictionary:
			return false
		if id in s.world.places:
			for key in ["surfaces","lighting","props","portals"]:
				if old.sites[id].get(key,{}):
					s.world.places[id][key] = old.sites[id][key]
	s.erase("v5")
	s.version = 5
	normalize_equipment(s)
	return valid(s)

# Older saves could equip one instance twice or hold a shield with a greatsword.
# Keep the primary weapon and leave any conflicting gear in its owner's pack.
static func normalize_equipment(s: Dictionary) -> void:
	if not s.get("loadouts") is Dictionary or not s.get("items") is Dictionary:
		return
	for gear in s.loadouts.values():
		if not gear is Dictionary or not gear.get("equipment") is Dictionary:
			continue
		var eq: Dictionary = gear.equipment
		var main = s.items.get(eq.get("main_hand",""),{})
		if not main is Dictionary:
			continue
		var seen := {}
		for slot in Items.SLOTS:
			if slot not in eq:
				continue
			var iid = eq[slot]
			if not iid is String or not s.items.get(iid) is Dictionary:
				continue
			if iid in seen or (slot == "off_hand" and Items.is_two_handed(main)):
				eq.erase(slot)
			else:
				seen[iid] = true

static func valid(s: Dictionary) -> bool:
	if s.has("v5") or not s.get("memory") is Dictionary or not s.memory.get("chronicle") is Dictionary:
		return false
	for key in ROOT_DEFAULTS:
		if typeof(s.get(key)) != typeof(ROOT_DEFAULTS[key]):
			return false
	for key in ["clock_minutes","clock_turn","camp_supplies","short_rests_today","next_id"]:
		if not s.get(key) is int or s[key] < 0:
			return false
	if not s.memory.get("dossiers") is Dictionary or not s.memory.chronicle.get("facts") is Array or not s.memory.chronicle.get("archived_pages") is Array:
		return false
	for iid in s.items:
		var item = s.items[iid]
		if not item is Dictionary or item.get("id") != iid or not item.get("name") is String or item.get("catalog_id") not in Items.CATALOG:
			return false
		if not item.get("qty") is int or item.qty < 1 or not item.get("value_gp") is int or item.value_gp < 0:
			return false
	for index in [s.memory.get("observed",{}),s.memory.chronicle.get("current",{}),s.get("stolen",{})]:
		if not index is Dictionary:
			return false
		for key in index:
			if not key is String or (not index[key] is String and not index[key] is int):
				return false
	for iid in s.get("stolen",{}):
		if not s.stolen[iid] is String or iid not in s.items:
			return false
	var c: Dictionary = s.active_confrontation
	if c:
		if c.get("culprit_id") not in s.party or c.get("site_id") not in s.world.places:
			return false
		if not c.get("witness_id") is String or not c.get("victim_id") is String or not c.get("stolen_item_id") is String:
			return false
		if c.get("fine_gp") not in [10,20] or not c.get("tried",false) is bool or not s.bounties.get(c.site_id) is int:
			return false
	if not s.get("bodies",{}) is Dictionary:
		return false
	for body in s.get("bodies",{}).values():
		if not body is Dictionary or body.get("role") not in Party.ROLES or not body.get("max_hp") is int or not body.get("hp") is int:
			return false
		if body.hp < 1 or body.hp > body.max_hp or not body.get("conditions") is Array:
			return false
		for condition in body.conditions:
			if condition not in Party.CONDITIONS:
				return false
	var owned := {}
	for id in s.loadouts:
		var gear = s.loadouts[id]
		if not gear is Dictionary or not gear.get("inventory") is Array or not gear.get("equipment") is Dictionary or not gear.get("stock",[]) is Array:
			return false
		if not gear.get("gold_gp",0) is int or gear.get("gold_gp",0) < 0:
			return false
		for iid in gear.inventory + gear.get("stock",[]):
			if not iid is String or iid in owned or not s.items.get(iid) is Dictionary:
				return false
			owned[iid] = id
		var equipped := {}
		for slot in gear.equipment:
			var iid = gear.equipment[slot]
			if not slot is String or iid in equipped or iid not in gear.inventory or not Items.valid_slot_for(s.items[iid],slot):
				return false
			equipped[iid] = true
		if gear.equipment.has("off_hand") and Items.is_two_handed(s.items.get(gear.equipment.get("main_hand",""),{})):
			return false
	return true

# Identity survives changes of post. During an encounter combat owns current HP.
static func prepare_people(s: Dictionary) -> void:
	if not s.has("residents") or not s.has("world"):
		return
	if not s.has("bodies"):
		s.bodies = {}
	var recruited := {}
	for member in s.party.values():
		if member.has("person_id"):
			recruited[member.person_id] = true
	for id in s.residents:
		if id not in recruited and Chronicle.alive(s,id):
			_body(s,id,s.residents[id])
	for cast in s.get("site_cast",{}).values():
		for npc in cast:
			_body(s,npc.id,npc)

static func _body(s: Dictionary, id: String, npc: Dictionary) -> void:
	if id in s.bodies:
		return
	var role := Residents.recruit_class(npc.role)
	var pc := Party.create("Resident",role,true)
	s.bodies[id] = {"role":role,"hp":pc.hp,"max_hp":pc.max_hp,"conditions":[]}
	if id not in s.loadouts:
		s.loadouts[id] = {"inventory":[],"equipment":{},"gold_gp":12}

static func prepare(s: Dictionary) -> void:
	prepare_people(s)
	for id in s.party:
		if id in s.loadouts:
			continue
		var cls := _srd_class_for(s.party[id].role)
		var actor := {"inventory":[],"equipment":{}}
		if id != "host" or not s.has("story"):
			actor.gold_gp = 25 if id == "host" else 10
		for cat_id in CLASS_STARTER_GEAR.get(cls, ["dagger", "potion_healing"]):
			if cat_id in Items.CATALOG:
				var iid := "%s_%s" % [id, cat_id]
				var inst := Items.create_instance(iid, cat_id)
				if not inst.is_empty():
					s.items[iid] = inst
					actor.inventory.append(iid)
					var tmpl := Items.template(inst)
					var default_slot := str(tmpl.get("slot", ""))
					if not default_slot.is_empty() and default_slot not in actor.equipment and Items.valid_slot_for(inst, default_slot):
						actor.equipment[default_slot] = iid

		s.loadouts[id] = actor
	for id in s.party:
		Party.import_supplies(s,id)

static func change_starter(s: Dictionary, id: String, previous_role: String) -> void:
	if s.turn == 0 and id in s.loadouts and previous_role != s.party[id].role:
		var previous: Dictionary = s.loadouts[id]
		var retained: Array = previous.inventory.duplicate()
		for catalog_id in CLASS_STARTER_GEAR.get(_srd_class_for(previous_role), []):
			var iid := "%s_%s" % [id,catalog_id]
			if iid in retained:
				retained.erase(iid)
				s.items.erase(iid)
		s.loadouts.erase(id)
		prepare(s)
		s.loadouts[id].inventory.append_array(retained)
		if previous.has("gold_gp"):
			s.loadouts[id].gold_gp = previous.gold_gp
	else:
		prepare(s)

static func rules_view(s: Dictionary) -> Dictionary:
	prepare(s)
	var minutes := World.elapsed_minutes(s)
	var view := {
		"version":5, "turn":s.turn, "active_site":s.world.id, "scene":s.scene,
		"clock":{"day":1 + minutes / 1440,"hour":(minutes / 60) % 24,"minute":minutes % 60},
		"actors":{}, "sites":{}, "party_ids":s.party.keys(), "camp_ids":[],
		"chronicle":s.memory.chronicle,"dossiers":s.memory.dossiers
	}
	for key in ROOT_DEFAULTS:
		if key != "loadouts":
			view[key] = s[key]
	var site: Dictionary = s.world.places[s.world.id]
	var bp: Dictionary = s.scene.get("blueprint",{})
	var here := {"id":s.world.id, "name":s.scene.name, "indoors":bp.get("indoors",s.scene.get("interior",false))}
	for key in ["surfaces","lighting","props","portals"]:
		here[key] = site.get(key,"torch" if key == "lighting" else {})
	view.sites[s.world.id] = here
	for id in s.party:
		var pc: Dictionary = s.party[id]
		var site_id: String = pc.get("site",s.world.id)
		var cls := _srd_class_for(str(pc.get("role", "Guardian")))
		var lvl := maxi(1, int(pc.get("level", 1)))
		var sheet := SRDClasses.create_sheet(cls, "human", _srd_bg(str(pc.get("background", "outlander"))), {}, lvl)
		sheet.hp = int(pc.get("hp", sheet.max_hp))
		sheet.max_hp = maxi(int(pc.get("max_hp", sheet.max_hp)), sheet.hp)
		sheet.spells = exploration_spells(pc) if not s.combat and pc.hp > 0 else []
		sheet.spellcasting.prepared = Party.prepared(pc).duplicate()
		var actor := {
			"id": id,
			"name": str(pc.get("name", "Adventurer")),
			"alive": int(pc.get("hp", 1)) > 0,
			"control": "player" if not bool(pc.get("ai", false)) else "companion",
			"autopilot": bool(pc.get("ai", false)),
			"site": site_id,
			"site_id": site_id, "in_camp":false,
			"hex": int(pc.get("at", 0)),
			"at": int(pc.get("at", 0)),
			"species": "human",
			"class_id": cls,
			"sheet": sheet,
			"gold_gp": int(s.get("quests", {}).get("gold", 25)) if id == "host" else 10,
			"equipment": {},
			"inventory": [],
			"conditions": pc.get("conditions", []).duplicate(),
			"disposition": "ally",
			"rapport": 0
		}

		actor.merge(s.loadouts[id],true)
		sheet.conditions = pc.conditions.duplicate()
		sheet.spellcasting.concentration = pc.get("concentration","")
		sheet.abilities = pc.abilities.duplicate()
		sheet.proficiencies.skills = pc.skills.duplicate()
		sheet.proficiencies.saves = pc.saves.duplicate()
		sheet.level = pc.level
		sheet.classes[0].level = pc.level
		sheet.xp = pc.xp
		for die in sheet.hit_dice:
			sheet.hit_dice[die] = pc.hit_dice
		var slots: Dictionary = sheet.spellcasting.slots
		slots.clear()
		for tier in range(1, 5):
			var capacity: int = pc.max_slots if tier == 1 else Party.Character.higher_capacity(pc.level,pc.role)[tier-2]
			if capacity > 0:
				slots[str(tier)] = {"max": capacity, "cur": Party.Character.slot_count(pc,tier)}

		view.actors[id] = actor
	var cur_site: String = s.world.id
	for npc in Residents.public_view(s,"host"):
		var nid: String = npc.id
		var body: Dictionary = s.bodies[nid]
		var cls := _srd_class_for(body.role)
		var nsheet := SRDClasses.create_sheet(cls,"human","guild_artisan",{},1)
		var pc := Party.create("Resident",body.role,true)
		nsheet.abilities = pc.abilities
		nsheet.proficiencies.skills = pc.skills
		nsheet.hp = body.hp
		nsheet.max_hp = body.max_hp
		nsheet.conditions = body.conditions.duplicate()
		view.actors[nid] = {
			"id": nid,
			"name": str(npc.name),
			"alive": true,
			"role": str(npc.role),
			"control": "npc",
			"site": cur_site,
			"site_id": cur_site, "in_camp":false,
			"hex": int(npc.at),
			"at": int(npc.at),
			"species": "human",
			"class_id": cls,
			"sheet": nsheet,
			"gold_gp": 12,
			"equipment": {},
			"inventory": [],
			"conditions": body.conditions.duplicate(),
			"disposition": "friendly" if int(npc.get("rapport", 0)) > 0 else ("hostile" if int(npc.get("rapport", 0)) < 0 else "neutral"),
			"rapport": int(npc.get("rapport", 0))
		}

		if nid not in s.loadouts:
			s.loadouts[nid] = {"inventory":[],"equipment":{},"gold_gp":12}
		view.actors[nid].merge(s.loadouts[nid],true)
	return view

static func _commit_inventory(s: Dictionary, view: Dictionary) -> void:
	s.items = view.items
	for id in view.actors:
		var a: Dictionary = view.actors[id]
		var gear: Dictionary = s.loadouts[id]
		gear.inventory = a.inventory
		gear.equipment = a.equipment
		if a.has("stock"):
			gear.stock = a.stock
		if id == "host" and s.has("quests"):
			s.quests.gold = a.gold_gp
			gear.erase("gold_gp")
		else:
			gear.gold_gp = a.gold_gp

static func equip_item(s: Dictionary, actor_id: String, item_id: String, slot := "") -> String:
	var view := rules_view(s)
	if actor_id not in view.actors or item_id not in view.items:
		return ""
	var actor: Dictionary = view.actors[actor_id]
	if item_id not in actor.inventory:
		return ""
	var inst: Dictionary = view.items[item_id]
	var target_slot := slot
	if target_slot.is_empty():
		target_slot = str(Items.template(inst).get("slot", ""))
	if target_slot.is_empty() or not Items.valid_slot_for(inst, target_slot):
		return ""
	if target_slot == "off_hand" and Items.is_two_handed(s.items.get(actor.equipment.get("main_hand",""),{})):
		return ""
	var previous = actor.equipment.find_key(item_id)
	if previous != null:
		actor.equipment.erase(previous)
	if target_slot == "main_hand" and Items.is_two_handed(inst):
		actor.equipment.erase("off_hand")
	actor.equipment[target_slot] = item_id
	var ac := Party.defense(s,actor_id)
	return "%s equips %s (%s, AC %d)." % [actor.name, str(inst.name), target_slot.replace("_", " "), ac]

static func unequip_item(s: Dictionary, actor_id: String, item_id: String) -> String:
	var equipment: Dictionary = s.loadouts[actor_id].equipment
	var slot = equipment.find_key(item_id)
	if slot == null:
		return ""
	equipment.erase(slot)
	return "%s stows %s (AC %d)." % [s.party[actor_id].name,s.items[item_id].name,Party.defense(s,actor_id)]

static func set_autopilot(s: Dictionary, actor_id: String, enabled: bool) -> String:
	var view := rules_view(s)
	if actor_id not in view.actors:
		return ""
	view.actors[actor_id].autopilot = enabled
	if actor_id in s.party and actor_id != "host":
		s.party[actor_id].ai = enabled
	return "%s combat AI autopilot %s." % [str(view.actors[actor_id].name), "enabled" if enabled else "disabled"]

static func pack_view(s: Dictionary, id: String) -> Array:
	return Residents.pack_view(s, id)

static func class_view(s: Dictionary, id: String) -> String:
	var role := str(s.party[id].role)
	return "%s (%s)" % [role, _srd_class_for(role).capitalize()]

static func set_srd_class(s: Dictionary, actor_id: String, class_id: String) -> String:
	var cls := class_id.to_lower()
	var role = Party.ROLE_TO_SRD.find_key(cls)
	if not role or actor_id not in s.party or s.combat:
		return ""
	# Rebuild the actual role only at creation, before XP, wounds or spent resources.
	var pc: Dictionary = s.party[actor_id]
	if s.turn != 0 or pc.xp != 0 or pc.hp != pc.max_hp or pc.get("person_id", ""):
		return ""
	var updated := pc.duplicate(true)
	updated.role = role
	Party._add_sheet(updated)
	if updated.has("build"):
		updated.build.spells = Party.SPELLBOOK.get(role, []).slice(0, 2)
		updated.abilities = Party.build_scores(role, updated.build)
		if not updated.abilities:
			return ""
	updated.erase("spells")
	updated.max_hp = Party.health(role, 1, updated.abilities, updated.get("build", {}).get("gear", ""))
	updated.hp = updated.max_hp
	s.party[actor_id] = updated
	change_starter(s,actor_id,pc.role)
	return "%s adopts the %s class (%s)." % [updated.name, cls.capitalize(), role]

# ---- M2: Composable Effect Grammar ----

static func run_effects(s: Dictionary, actor_id: String, plan: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	# Only transfers are authorized by the current intent contract.
	if plan.keys() != ["effects"] or not plan.effects is Array:
		return {"ok":false,"receipt":""}
	for effect in plan.effects:
		if not effect is Dictionary or effect.get("from") != actor_id or effect.get("op") not in ["transfer_gold","transfer_item"]:
			return {"ok":false,"receipt":""}
	var view := rules_view(s)
	view.turn = int(s.turn) + 1
	var res := Effects.execute_turn_plan(view, actor_id, plan, rng)
	if res.get("ok", false):
		_commit_inventory(s, view)
	return {"ok": res.get("ok", false), "receipt": str(res.get("summary", "")), "raw": res}

# ---- M3: Schedules, Inline Dialogue Checks, Crime Loop & Companions ----

static func tick_schedules(s: Dictionary) -> void:
	prepare(s)
	if s.active_confrontation or s.combat or not s.has("story") or not s.has("site_cast"):
		return
	var phase: String = World.phase(s).id
	var site_id := str(s.world.id)
	var cast: Array = s.site_cast.get(site_id, [])
	if cast.is_empty():
		return
	var scene := World.scene_at(s, site_id)
	if scene.is_empty():
		return
	# Gently shift ambient NPCs 1 walkable step on phase transitions (never onto PC or keeper).
	var phases: Dictionary = s.schedule_phases
	if phases.get(site_id) == phase:
		return
	phases[site_id] = phase
	var busy := {int(scene.get("keeper", -1)): true, int(s.get("at", -1)): true}
	for pc in s.party.values():
		if str(pc.get("site", site_id)) == site_id:
			busy[int(pc.at)] = true
	for npc in cast:
		busy[int(npc.at)] = true
	for npc in cast:
		var dists := Grid.distances(scene, int(npc.at), [], 1)
		for tile in dists:
			var t := int(tile)
			if int(dists[tile]) == 1 and t not in busy and Grid.occupiable(scene, t):
				busy.erase(int(npc.at))
				npc.at = t
				busy[t] = true
				break

static func open_dialogue(s: Dictionary, actor_id: String, npc_id: String, models = null) -> Dictionary:
	var view := rules_view(s)
	if actor_id not in view.actors or npc_id not in view.actors:
		return {}
	var opened := await Dialogue.start_dialogue(view, actor_id, npc_id, models)
	if opened.is_empty():
		return {}
	# Enrich with NPC display details for DialogueStage.
	var npc_actor: Dictionary = view.actors[npc_id]
	opened.npc_id = npc_id
	opened.npc_name = str(npc_actor.name)
	opened.disposition = str(npc_actor.get("disposition", "neutral"))
	opened.rapport = int(npc_actor.get("rapport", 0))
	return opened

static func dialogue_check(s: Dictionary, actor_id: String, npc_id: String, skill: String, dc: int, line: String, rng: RandomNumberGenerator, models = null) -> Dictionary:
	var view := rules_view(s)
	if actor_id not in view.actors or npc_id not in view.actors:
		return {}
	if not can_interact(s, actor_id, npc_id) or skill not in ["persuasion","intimidation","deception","insight","performance"]:
		return {}
	var actor: Dictionary = view.actors[actor_id]
	# Legacy command carries a suggested DC. Only host-owned state sets the actual DC.
	dc = 13 - int(_local_npc(s, actor_id, npc_id).rapport)
	var roll := Party.Character.check(s.party[actor_id], skill, dc, rng)
	var passed := bool(roll.success)
	var check_text := "%s %s — %s." % [actor.name, roll.report, "Success" if passed else "Failure"]
	var reply := await Residents.talk(s, actor_id, npc_id, line, models, {"report":check_text, "passed":passed})
	if reply.is_empty():
		return {}
	var moral_tag := "intimidate" if skill.to_lower() == "intimidation" else ("deceive" if skill.to_lower() == "deception" else "persuade")
	view.turn = int(s.turn) + 1
	var interjections := await CompanionAI.interject(view, actor_id, line + " " + reply, moral_tag, models)
	LongMemory.record_fact(view, "dialogue", "%s tried %s on %s (%s): %s" % [actor.name, skill, Residents.display_name(s, npc_id), "passed" if passed else "failed", line], {"site": str(s.world.id), "actors": [actor_id, npc_id],"source":"reported speech"})
	return {"check": check_text, "reply": reply, "passed": passed, "interjections": interjections}

static func report_crime(s: Dictionary, actor: String, kind: String, tile: int, victim: String, stolen := "", settled := false) -> String:
	if s.combat or s.active_confrontation or actor not in s.party:
		return ""
	var view := rules_view(s)
	var witnesses := Crime.detect_witnesses(view,actor,tile,6,func(a,b): return a == b or Grid.line_of_sight(s.scene,a,b))
	if "Hidden" in s.party[actor].conditions:
		s.party[actor].conditions.erase("Hidden")
		if kind == "theft" and stolen:
			return ""
	if witnesses.is_empty():
		return ""
	var witness: String = witnesses[0]
	var fine := 10 if kind == "theft" else 20
	s.active_confrontation = {"site_id":s.world.id,"culprit_id":actor,"victim_id":victim,
		"witness_id":witness,"all_witnesses":witnesses,"crime":kind,"fine_gp":fine,"stolen_item_id":stolen}
	var key: String = s.world.id
	s.bounties[key] = int(s.bounties.get(key,0)) + fine
	for id in witnesses:
		var person: Dictionary = s.residents.get(id,Residents.find_cast(s,key,id))
		if person:
			if not person.has("bonds"):
				person.bonds = {}
			person.bonds[actor] = maxi(-3,int(person.bonds.get(actor,0))-1)
	var text := "%s witnessed %s committing %s. Fine of %d gold. Choose /crime pay, persuade, surrender or fight." % [view.actors[witness].name,s.party[actor].name,kind,fine]
	LongMemory.record_fact({"turn":s.turn if settled else s.turn+1,"chronicle":s.memory.chronicle,"dossiers":s.memory.dossiers},
		"crime",text.get_slice(" Choose",0),{"site":key,"actors":[actor]+witnesses,"source":"witness"})
	return text

static func resolve_crime(s: Dictionary, actor: String, choice: String, rng: RandomNumberGenerator) -> String:
	var c: Dictionary = s.active_confrontation
	if not c or c.culprit_id != actor or c.site_id != s.world.id or s.combat:
		return ""
	var witness := {}
	for npc in Residents.public_view(s,actor):
		if npc.id == c.witness_id:
			witness = npc
	var text := ""
	var owed: int = s.bounties.get(c.site_id,0)
	var paid := 0
	match choice:
		"pay","pay_fine","bribe":
			var view := rules_view(s)
			var payer: Dictionary = view.actors[actor]
			if payer.gold_gp < owed:
				return ""
			payer.gold_gp -= owed
			if witness:
				view.actors[c.witness_id].gold_gp += owed
			_commit_inventory(s,view)
			paid = owed
			text = "%s pays %d gold." % [payer.name,paid]
		"persuade","talk":
			if not witness or c.get("tried",false):
				return ""
			var roll := Party.check(s.party[actor],"persuasion",15,rng)
			if not roll.success:
				c.tried = true
				return "The witness refuses. %s. Pay, surrender or fight." % roll.report
			paid = c.fine_gp
			text = "The witness accepts your explanation. " + roll.report
		"surrender":
			var iid: String = c.stolen_item_id
			if iid and iid in s.loadouts[actor].inventory and c.victim_id in s.loadouts:
				var gear: Dictionary = s.loadouts[actor]
				gear.inventory.erase(iid)
				for slot in gear.equipment.keys():
					if gear.equipment[slot] == iid:
						gear.equipment.erase(slot)
				s.loadouts[c.victim_id].stock.append(iid)
				text = "Returned %s. " % s.items[iid].name
			paid = c.fine_gp
			s.clock_minutes = World.elapsed_minutes(s) + 480
			s.clock_turn = s.turn + 1
			text += "You surrender and lose eight hours in custody."
		"fight":
			if not witness:
				return ""
			text = Party.confront(s,witness,rng)
			if not text:
				return ""
		_:
			return ""
	s.bounties[c.site_id] = maxi(0,owed-paid)
	s.active_confrontation = {}
	return text

# ---- M4: Tactical 5e Spells, Surfaces, Stealth & Rests ----

static func cast_spell(s: Dictionary, actor_id: String, spell_id: String, target_hex: int, rng: RandomNumberGenerator) -> String:
	var view := rules_view(s)
	var sid := spell_id.to_lower().strip_edges()
	var spell := SRDSpells.get_spell(sid)
	if spell.is_empty() or actor_id not in view.actors:
		return ""
	var site_id := str(s.world.id)
	var actor: Dictionary = view.actors[actor_id]
	var hex := target_hex if target_hex >= 0 else int(actor.hex)
	if s.combat or not actor.alive or sid not in actor.sheet.spells or actor.class_id not in spell.get("classes", []):
		return ""
	if not Grid.line_of_sight(s.scene, actor.at, hex) or Grid.hex_distance(s.scene, actor.at, hex) > spell.range_hex:
		return ""
	var pc: Dictionary = s.party[actor_id]
	var tier := int(spell.tier)
	if tier > 0 and (tier > 4 or Party.Character.slot_count(pc, tier) <= 0):
		return ""
	if spell.mode == "utility":
		if spell.get("utility") not in ["invisibility","guidance","light"] or hex != actor.at:
			return ""
		var util := Combat.cast_utility_spell(view, actor_id, sid, {"hex": hex})
		if not util.get("ok", false):
			return ""
		pc.conditions = actor.sheet.conditions.duplicate()
		pc.concentration = actor.sheet.spellcasting.concentration
		if tier > 0:
			Party.Character.spend_slot(pc,tier)
		s.next_id = view.next_id
		s.world.places[site_id].props = view.sites[site_id].props
		return "%s casts %s." % [actor.name, spell.name]
	var surface_kind: String = SURFACE_SPELLS.get(sid,"")
	var outcome := ""
	if not surface_kind.is_empty():
		var result := Combat.apply_surface(view, site_id, hex, surface_kind, 3, rng, false)
		if not result.ok:
			return ""
		s.world.places[site_id].surfaces = view.sites[site_id].surfaces
		s.world.places[site_id].surfaces[str(hex)].created = s.turn + 1
		outcome = "%s casts %s at hex %d, leaving a %s surface." % [actor.name, spell.name, hex, view.sites[site_id].surfaces[str(hex)].kind]
		if result.combo == "explosion":
			outcome += " The explosion ignites the area."
			outcome += blast(s,actor_id,hex,result.damage,rng)
	elif spell.mode == "heal" and hex == actor.at and pc.hp < pc.max_hp:
		var bonus := Party.Character.modifier(pc.abilities, str(actor.sheet.spellcasting.ability))
		var rolled := Party.Rules.roll(rng, spell.heal_dice[0], spell.heal_dice[1]) + bonus
		var heal := clampi(rolled, 0, pc.max_hp - pc.hp)
		pc.hp += heal
		outcome = "%s casts %s and restores %d HP." % [actor.name, spell.name, heal]
	else:
		return ""
	if tier > 0:
		Party.Character.spend_slot(pc, tier)
	prepare(s)
	return outcome

static func hide_actor(s: Dictionary, actor_id: String, rng: RandomNumberGenerator) -> String:
	var view := rules_view(s)
	if s.combat or "Hidden" in s.party[actor_id].conditions:
		return ""
	var res := Combat.attempt_hide(view, actor_id, rng)
	if res.ok:
		var pc: Dictionary = s.party[actor_id]
		pc.conditions = view.actors[actor_id].sheet.conditions.duplicate()
		if pc.get("concentration") == "guidance" and "Guided" not in pc.conditions:
			pc.erase("concentration")
	if not res.ok:
		return "Too brightly lit to hide." if res.error == "bright_light" else ""
	return "%s attempts to hide (%s) — %s." % [s.party[actor_id].name, res.report, "Hidden!" if res.hidden else "Spotted."]

# ---- M5: Long-Horizon Memory ----

static func record_turn_memory(s: Dictionary, actor_id: String, entry: String) -> void:
	var lines := entry.split("\n", false)
	if lines.size() == 1 and lines[0].begins_with("Table: Walk to tile "):
		return
	var clean := entry.replace("\n", " ").strip_edges().left(240)
	if clean.is_empty():
		return
	var site_id := str(s.world.id) if s.has("world") else "court"
	LongMemory.record_fact({"turn":s.turn,"chronicle":s.memory.chronicle,"dossiers":s.memory.dossiers}, "turn", clean, {"site": site_id, "actors": [actor_id]})

static func recalled_memory_block(s: Dictionary, query_text: String, actor_id := "host") -> String:
	if not s.has("memory"):
		return ""
	var site_id := str(s.world.id) if s.has("world") else "court"
	return LongMemory.format_recalled_block(s.memory, query_text, {"site": site_id, "actors": [actor_id]}, 4)

# ---- M1/M3: Lazy NPC Stock & Authoritative Trading ----

static func _local_npc(s: Dictionary, actor_id: String, npc_id: String) -> Dictionary:
	if s.combat or actor_id not in s.party or s.party[actor_id].site != s.world.id:
		return {}
	for npc in Residents.public_view(s, actor_id):
		if npc.id == npc_id and int(npc.at) == int(s.party[actor_id].at):
			return npc
	return {}

static func can_interact(s: Dictionary, actor_id: String, npc_id: String) -> bool:
	return not _local_npc(s, actor_id, npc_id).is_empty()

static func _stock_catalog_for(role: String) -> Array:
	var low := role.to_lower()
	for key in ROLE_STOCK:
		if key != "default" and key in low:
			return ROLE_STOCK[key]
	return ROLE_STOCK["default"]

static func ensure_npc_stock(s: Dictionary, npc_id: String) -> Array:
	var view := rules_view(s)
	if npc_id not in view.actors:
		return []
	var npc: Dictionary = view.actors[npc_id]
	if npc.has("stock") and npc.stock is Array:
		return npc.stock
	var stock := []
	var role := str(npc.get("role", ""))
	for cat_id in _stock_catalog_for(role):
		if cat_id in Items.CATALOG:
			var iid := "ware_%s_%s" % [npc_id.replace(":", "_"), cat_id]
			if iid not in view.items:
				var inst := Items.create_instance(iid, cat_id)
				if not inst.is_empty():
					view.items[iid] = inst
					stock.append(iid)
	npc.stock = stock
	s.loadouts[npc_id].stock = stock
	return stock

static func _buy_price(inst: Dictionary, rapport: int) -> int:
	var base := maxi(1, int(Items.template(inst).get("value_gp", 5)))
	if rapport >= 1:
		return maxi(1, int(round(base * 0.9)))
	if rapport < 0:
		return maxi(1, int(round(base * 1.15)))
	return base

static func _sell_price(inst: Dictionary) -> int:
	return maxi(1, int(floor(float(Items.template(inst).get("value_gp", 2)) * 0.5)))

static func buy_item(s: Dictionary, actor_id: String, npc_id: String, item_id: String) -> String:
	if not can_interact(s, actor_id, npc_id):
		return ""
	ensure_npc_stock(s, npc_id)
	var view := rules_view(s)
	if actor_id not in view.actors or npc_id not in view.actors or item_id not in view.items:
		return ""
	var buyer: Dictionary = view.actors[actor_id]
	var seller: Dictionary = view.actors[npc_id]
	var stock: Array = seller.get("stock", [])
	if item_id not in stock:
		return ""
	var inst: Dictionary = view.items[item_id]
	var price := _buy_price(inst, int(_local_npc(s, actor_id, npc_id).rapport))
	if int(buyer.get("gold_gp", 0)) < price:
		return "%s does not have enough gold (%d needed, %d carried)." % [buyer.name, price, int(buyer.get("gold_gp", 0))]
	buyer.gold_gp = int(buyer.get("gold_gp", 0)) - price
	seller.gold_gp = int(seller.get("gold_gp", 0)) + price
	stock.erase(item_id)
	buyer.inventory.append(item_id)
	_record_trade(view, npc_id, actor_id, "bought %s (%d gp)" % [str(inst.name), price])
	_commit_inventory(s, view)
	s.open_trade_npc = npc_id
	view.turn = int(s.turn) + 1
	LongMemory.record_fact(view, "trade", "%s bought %s from %s for %d gp." % [buyer.name, str(inst.name), seller.name, price], {"site": str(s.world.id), "actors": [actor_id, npc_id]})
	return "%s buys %s from %s for %d gold crown%s." % [buyer.name, str(inst.name), seller.name, price, "" if price == 1 else "s"]

static func sell_item(s: Dictionary, actor_id: String, npc_id: String, item_id: String) -> String:
	if not can_interact(s, actor_id, npc_id):
		return ""
	ensure_npc_stock(s, npc_id)
	var view := rules_view(s)
	if actor_id not in view.actors or npc_id not in view.actors or item_id not in view.items:
		return ""
	var seller_pc: Dictionary = view.actors[actor_id]
	var merchant: Dictionary = view.actors[npc_id]
	if item_id not in seller_pc.get("inventory", []):
		return ""
	var inst: Dictionary = view.items[item_id]
	var val := _sell_price(inst)
	if merchant.gold_gp < val:
		return "%s cannot afford this item." % merchant.name
	merchant.gold_gp -= val
	# Unequip if currently worn.
	var eq: Dictionary = seller_pc.get("equipment", {})
	for slot in eq.keys():
		if str(eq[slot]) == item_id:
			eq.erase(slot)
	seller_pc.inventory.erase(item_id)
	merchant.stock.append(item_id)
	seller_pc.gold_gp = int(seller_pc.get("gold_gp", 0)) + val
	_record_trade(view, npc_id, actor_id, "sold %s (%d gp)" % [str(inst.name), val])
	_commit_inventory(s, view)
	s.open_trade_npc = npc_id
	view.turn = int(s.turn) + 1
	LongMemory.record_fact(view, "trade", "%s sold %s to %s for %d gp." % [seller_pc.name, str(inst.name), merchant.name, val], {"site": str(s.world.id), "actors": [actor_id, npc_id]})
	return "%s sells %s to %s for %d gold crown%s." % [seller_pc.name, str(inst.name), merchant.name, val, "" if val == 1 else "s"]

static func _record_trade(view: Dictionary, npc_id: String, actor_id: String, note: String) -> void:
	if not view.has("trade_log") or not view.trade_log is Dictionary:
		view.trade_log = {}
	var key := "%s::%s" % [npc_id, actor_id]
	var entries: Array = view.trade_log.get(key, [])
	entries.append(note)
	if entries.size() > 4:
		entries = entries.slice(-4)
	view.trade_log[key] = entries

static func recent_trades(s: Dictionary, npc_id: String, actor_id: String) -> Array:
	if not s.has("memory"):
		return []
	var key := "%s::%s" % [npc_id, actor_id]
	return s.get("trade_log", {}).get(key, []).duplicate()

static func trade_view(s: Dictionary, actor_id: String, npc_id: String) -> Dictionary:
	var view := rules_view(s)
	if actor_id not in view.actors or npc_id not in view.actors:
		return {}
	var stock_ids := ensure_npc_stock(s, npc_id)
	var buyer: Dictionary = view.actors[actor_id]
	var npc: Dictionary = view.actors[npc_id]
	var local := _local_npc(s, actor_id, npc_id)
	if not local:
		return {}
	var rapport := int(local.rapport)
	var wares := []
	for iid in stock_ids:
		if iid in view.items:
			var inst: Dictionary = view.items[iid]
			wares.append({
				"id": iid, "name": str(inst.name), "category": str(Items.template(inst).get("category", "gear")),
				"weight": float(inst.get("weight", 1.0)), "price": _buy_price(inst, rapport)
			})
	var pack := []
	for iid in buyer.get("inventory", []):
		if iid in view.items:
			var inst: Dictionary = view.items[iid]
			pack.append({
				"id": iid, "name": str(inst.name), "category": str(Items.template(inst).get("category", "gear")),
				"weight": float(inst.get("weight", 1.0)), "price": _sell_price(inst)
			})
	return {
		"npc_id": npc_id, "npc_name": str(npc.name), "npc_role": str(npc.get("role", "Local")),
		"gold_gp": int(buyer.get("gold_gp", 0)), "wares": wares, "pack": pack
	}

# ---- M6: Unified Snapshot Projection for PaperDoll, Hex board, LoomTree & Surfaces ----

static func project_snapshot(state: Dictionary, actor_id: String) -> Dictionary:
	# Stock generation may add entries. Leave the campaign and its history untouched.
	var s := state.duplicate()
	s.bodies = state.get("bodies",{}).duplicate(true)
	s.party = state.party.duplicate(true)
	s.loadouts = state.loadouts.duplicate(true)
	s.items = state.items.duplicate(true)
	var view := rules_view(s)
	var site_id := str(s.world.id) if s.has("world") else "court"
	var actors_out := {}
	for aid in view.actors:
		var a: Dictionary = view.actors[aid].duplicate(true)
		a.ac = Party.defense(s,aid) if aid in s.party else Party.STATS[s.bodies[aid].role].ac
		if aid in s.party:
			a.weapon = Party.current_weapon(s,aid)
			a.pack = pack_view(s,aid)
			a.usable_items = Party.usable_items(s,aid)
			a.worn = s.party[aid].equipment.duplicate()
			for iid in a.equipment.values():
				a.worn.append(view.items[iid].name)
		a.carry_weight = Items.carry_weight(a, view.items)
		a.carry_capacity = Items.carry_capacity(a)
		a.encumbered = Items.is_encumbered(a, view.items)
		actors_out[aid] = a
	var local_site: Dictionary = view.sites[site_id].duplicate(true)
	# Include Loom tree metadata when available.
	var loom_tree_data := {}
	if s.has("loom_history") and s.loom_history is Dictionary:
		var lh: Dictionary = s.loom_history
		var nodes_summary := {}
		for nid in lh.get("nodes", {}):
			var n: Dictionary = lh.nodes[nid]
			var st: Dictionary = n.get("state", {})
			var j: Array = st.get("journal", [])
			nodes_summary[nid] = {
				"parent": str(n.get("parent", "")),
				"turn": int(st.get("turn", 0)),
				"summary": str(j.back()).get_slice("\n", 0).left(42) if not j.is_empty() else "Branch"
			}
		loom_tree_data = {"head": str(lh.get("head", "")), "order": lh.get("order", []).duplicate(), "nodes": nodes_summary}
	var trade_npc: String = str(s.get("open_trade_npc", ""))
	var trade_data := trade_view(s, actor_id, trade_npc) if trade_npc and not s.active_confrontation and not s.combat else {}
	return {
		"site": local_site,
		"actors": actors_out,
		"items": view.items.duplicate(true),
		"surfaces": local_site.get("surfaces", {}).duplicate(true),
		"camp_supplies": Party.supplies(s),
		"in_combat": not s.combat.is_empty(),
		"short_rests_left": maxi(0, Combat.MAX_SHORT_RESTS - s.short_rests_today),
		"bounty": int(view.get("bounties", {}).get(site_id, 0)),
		"confrontation": view.get("active_confrontation", {}).duplicate(true),
		"loom_tree": loom_tree_data,
		"trade": trade_data
	}

static func blast(s: Dictionary, actor_id: String, hex: int, damage: int, rng: RandomNumberGenerator) -> String:
	var outcome := ""
	# Like exploration falls, hazards outside initiative leave at least 1 HP.
	for id in Party.local(s):
		var target: Dictionary = s.party[id]
		if target.at != hex or target.hp <= 0:
			continue
		var loss := mini(damage,target.hp - 1)
		target.hp -= loss
		outcome += " %s loses %d HP." % [target.name,loss]
		if Party.loses_concentration(target,loss,rng):
			outcome += " %s loses concentration." % target.name
	for npc in Residents.public_view(s,actor_id):
		if npc.at == hex:
			var body: Dictionary = s.bodies[npc.id]
			var loss := mini(damage,body.hp-1)
			body.hp -= loss
			outcome += " %s loses %d HP." % [npc.name,loss]
			outcome += " " + report_crime(s,actor_id,"assault",hex,npc.id)
	for unit in Party._units(s) if s.combat else []:
		if unit.at == hex:
			var loss := mini(unit.hp,damage)
			unit.hp -= loss
			outcome += " %s loses %d HP." % [unit.name,loss]
	return outcome

static func remember(s: Dictionary, subject: String, text: String, actors: Array, site: String) -> void:
	var memory := {"turn":s.turn,"chronicle":s.memory.chronicle,"dossiers":s.memory.dossiers}
	LongMemory.record_fact(memory,"state",text,{"source":"engine","subject":subject,"actors":actors,"site":site})

static func settle_world(s: Dictionary, before: Dictionary, actor: String) -> String:
	var notes := PackedStringArray()
	var site: String = s.world.id
	prepare(s)
	for fact in s.chronicle.facts:
		if fact.id < before.get("next_fact",s.chronicle.next) or fact.kind not in ["harmed","killed"]:
			continue
		if actor in fact.actors and fact.site == site and s.has("story"):
			var alert := report_crime(s,actor,"assault" if fact.kind == "harmed" else "murder",s.scene.keeper,fact.target,"",true)
			if alert:
				notes.append(alert)
	for place_id in s.world.places:
		var surfaces: Dictionary = s.world.places[place_id].get("surfaces",{})
		for key in surfaces.keys():
			var surf: Dictionary = surfaces[key]
			if surf.get("created",-1) == s.turn:
				continue
			if place_id == site and surf.kind == "fire" and not s.combat:
				for id in Party.local(s):
					var pc: Dictionary = s.party[id]
					if str(pc.at) == key and (before.site != site or before.get("positions",{}).get(id) != pc.at):
						var loss := clampi(pc.hp-1,0,2)
						pc.hp -= loss
						notes.append("%s loses %d HP entering fire." % [pc.name,loss])
			surf.turns_left = int(surf.get("turns_left",1)) - 1
			if surf.turns_left <= 0:
				surfaces.erase(key)
				if place_id == site:
					notes.append("%s at hex %s dissipates." % [str(surf.kind).capitalize(),key])
	for npc in Residents.public_view(s,actor):
		var body: Dictionary = s.bodies[npc.id]
		var wounded: bool = body.hp < body.max_hp
		var note := Quests.condition(s,"care_"+npc.id,"Tend to "+npc.name,"Restore their health with aid or a healing item.",wounded,site)
		if note:
			notes.append(note)
	var recruits := {}
	for id in s.party:
		if s.party[id].get("person_id",""):
			recruits[s.party[id].person_id] = id
	for lead in s.get("quests",{}).get("leads",[]):
		if lead.get("condition",false) and lead.id.begins_with("care_") and lead.status == "active":
			var id: String = lead.id.trim_prefix("care_")
			if id not in s.bodies:
				if id in recruits:
					var member: Dictionary = s.party[recruits[id]]
					if member.hp < member.max_hp:
						continue
				notes.append(Quests.condition(s,lead.id,"","",false,lead.site,id not in recruits))
	for iid in s.get("stolen",{}).keys():
		var owner: String = s.stolen[iid]
		var gear: Dictionary = s.loadouts.get(recruits.get(owner,owner),{})
		var lost: bool = iid not in s.items or gear.is_empty() or (owner not in s.bodies and owner not in recruits)
		var outstanding: bool = not lost and iid not in gear.get("stock",[]) and iid not in gear.inventory
		var title := "Return %s to %s" % [s.items.get(iid,{}).get("name","goods"),Residents.display_name(s,owner)]
		var note := Quests.condition(s,"return_"+iid,title,"Restore the missing property to its owner.",outstanding,site,lost)
		if note:
			notes.append(note)
		if not outstanding:
			s.stolen.erase(iid)
	return " ".join(notes)

static func track_changes(s: Dictionary) -> void:
	# Index only observed facts. Private merchant inventories never enter recall.
	var observed := {}
	for id in s.party:
		var pc: Dictionary = s.party[id]
		for iid in s.loadouts[id].inventory:
			observed["item/"+iid] = ["%s holds %s." % [pc.name,s.items[iid].name],[id],pc.get("site",s.world.id)]
	for npc in Residents.public_view(s,"host"):
		var body: Dictionary = s.bodies[npc.id]
		observed["person/"+npc.id] = ["%s has %d/%d HP." % [npc.name,body.hp,body.max_hp],[npc.id],s.world.id]
	if s.combat.has("resident"):
		var opponent: String = s.combat.resident
		observed["person/"+opponent] = ["%s has %d/%d HP." % [s.combat.name,s.combat.hp,s.combat.max_hp],[opponent],s.world.id]
	for lead in s.get("quests",{}).get("leads",[]):
		observed["lead/"+lead.id] = ["%s (%s)." % [lead.title,lead.status],[],lead.site]
	for key in s.world.places[s.world.id].get("surfaces",{}):
		observed["surface/"+s.world.id+"/"+key] = ["%s at hex %s." % [s.world.places[s.world.id].surfaces[key].kind,key],[],s.world.id]
	var previous: Dictionary = s.memory.get("observed",{})
	for key in previous.keys():
		if key in observed:
			continue
		if key.begins_with("person/") and key.trim_prefix("person/") in s.bodies:
			continue
		if key.begins_with("surface/") and key.get_slice("/",2) in s.world.places.get(key.get_slice("/",1),{}).get("surfaces",{}):
			continue
		s.memory.chronicle.get("current",{}).erase(key)
		previous.erase(key)
	for key in observed:
		var value: Array = observed[key]
		if previous.get(key) != value[0]:
			remember(s,key,value[0],value[1],value[2])
			previous[key] = value[0]
	s.memory.observed = previous
