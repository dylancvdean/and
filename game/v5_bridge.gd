extends RefCounted

# Bridges the M1-M7 v5 subsystems (SRD classes/items/spells, composable effects,
# schedules, inline dialogue checks, crime loop, AI companions, tactical surfaces,
# long-horizon episodic memory, and v5 snapshot projection) into the live Expedition
# runtime without breaking v4 save validation or existing tests.

const Items = preload("res://rules/items.gd")
const SRDClasses = preload("res://rules/srd_classes.gd")
const SRDSpells = preload("res://rules/srd_spells.gd")
const Entities = preload("res://engine/entities.gd")
const Effects = preload("res://game/effects.gd")
const Schedules = preload("res://game/schedules.gd")
const Crime = preload("res://game/crime.gd")
const Dialogue = preload("res://game/dialogue.gd")
const CompanionAI = preload("res://game/companion_ai.gd")
const Combat = preload("res://game/combat.gd")
const LongMemory = preload("res://engine/long_memory.gd")
const Region = preload("res://game/region.gd")
const World = preload("res://game/world.gd")
const Residents = preload("res://game/residents.gd")
const Grid = preload("res://game/board.gd")

const SKILL_ABILITY = {
	"persuasion": "cha", "deception": "cha", "intimidation": "cha", "performance": "cha",
	"insight": "wis", "perception": "wis", "survival": "wis", "medicine": "wis",
	"stealth": "dex", "acrobatics": "dex", "sleight_of_hand": "dex",
	"athletics": "str", "arcana": "int", "history": "int", "investigation": "int"
}

const ROLE_TO_SRD = {
	"Guardian": "fighter",
	"Mage": "wizard",
	"Healer": "cleric",
	"Ranger": "ranger",
	"Paladin": "paladin",
	"Rogue": "rogue"
}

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

static func _srd_bg(raw: String) -> String:
	var low := raw.to_lower().replace(" ", "_")
	return low if low in SRDClasses.BACKGROUNDS else "outlander"

static func _srd_class_for(role: String) -> String:
	var low := role.to_lower()
	if low in SRDClasses.CLASSES:
		return low
	return str(ROLE_TO_SRD.get(role, "fighter"))

# Lazily initializes and synchronizes `s.v5` with the live `s` campaign state.
static func ensure(s: Dictionary) -> Dictionary:
	if not s.has("v5") or not s.v5 is Dictionary:
		s.v5 = {
			"version": 5,
			"clock_minutes": 480 + int(s.get("turn", 0)) * 10,
			"camp_supplies": 80,
			"active_party": [],
			"actors": {},
			"items": {},
			"sites": {},
			"quests": {},
			"factions": {},
			"chronicle": {"facts": [], "next_id": 1},
			"bounties": {},
			"active_confrontation": {},
			"companion_bonds": {},
			"npc_dossiers": {},
			"combat": {}
		}
	var v5: Dictionary = s.v5
	v5.clock_minutes = 480 + int(s.get("turn", 0)) * 10
	LongMemory.ensure(v5)
	_sync_sites(s, v5)
	_sync_actors(s, v5)
	return v5

static func _sync_sites(s: Dictionary, v5: Dictionary) -> void:
	if not s.get("world") is Dictionary:
		return
	var places: Dictionary = s.world.get("places", {})
	for sid in places:
		var scene := World.scene_at(s, sid)
		if sid not in v5.sites:
			var bp: Dictionary = scene.get("blueprint", {})
			v5.sites[sid] = {
				"id": sid,
				"name": World._name(s.world, sid),
				"indoors": bool(bp.get("indoors", scene.get("interior", false))),
				"layout": {"width": 8, "height": 8, "floor": "flagstone"},
				"props": {},
				"portals": {},
				"surfaces": {},
				"lighting": {}
			}
		var site_v5: Dictionary = v5.sites[sid]
		site_v5.name = World._name(s.world, sid)

static func _sync_actors(s: Dictionary, v5: Dictionary) -> void:
	var active_ids := []
	var party: Dictionary = s.get("party", {})
	for id in party:
		active_ids.append(id)
		var pc: Dictionary = party[id]
		var site_id := str(pc.get("site", s.world.id if s.has("world") else "court"))
		if id not in v5.actors:
			var cls := _srd_class_for(str(pc.get("role", "Guardian")))
			var lvl := maxi(1, int(pc.get("level", 1)))
			var sheet := SRDClasses.create_sheet(cls, "human", _srd_bg(str(pc.get("background", "outlander"))), {}, lvl)
			sheet.hp = int(pc.get("hp", sheet.max_hp))
			sheet.max_hp = maxi(int(pc.get("max_hp", sheet.max_hp)), sheet.hp)
			sheet.spells = DEFAULT_SPELLS.get(cls, []).duplicate()
			var actor := {
				"id": id,
				"name": str(pc.get("name", "Adventurer")),
				"alive": int(pc.get("hp", 1)) > 0,
				"control": "player" if not bool(pc.get("ai", false)) else "companion",
				"autopilot": bool(pc.get("ai", false)),
				"site": site_id,
				"site_id": site_id,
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
			for cat_id in CLASS_STARTER_GEAR.get(cls, ["dagger", "potion_healing"]):
				if cat_id in Items.CATALOG:
					var iid := "%s_%s" % [id, cat_id]
					var inst := Items.create_instance(iid, cat_id)
					if not inst.is_empty():
						v5.items[iid] = inst
						actor.inventory.append(iid)
						var tmpl := Items.template(inst)
						var default_slot := str(tmpl.get("slot", ""))
						if not default_slot.is_empty() and default_slot not in actor.equipment and Items.valid_slot_for(inst, default_slot):
							actor.equipment[default_slot] = iid
			v5.actors[id] = actor
		else:
			var actor: Dictionary = v5.actors[id]
			actor.name = str(pc.get("name", actor.name))
			actor.alive = int(pc.get("hp", 1)) > 0
			actor.site = site_id
			actor.site_id = site_id
			actor.hex = int(pc.get("at", actor.hex))
			actor.at = actor.hex
			actor.sheet.hp = int(pc.get("hp", actor.sheet.hp))
			actor.sheet.max_hp = maxi(int(pc.get("max_hp", actor.sheet.max_hp)), int(actor.sheet.hp))
			actor.conditions = pc.get("conditions", []).duplicate()
			if id == "host" and s.has("quests") and s.quests is Dictionary:
				actor.gold_gp = int(s.quests.get("gold", actor.gold_gp))
	v5.active_party = active_ids
	v5.party_ids = active_ids

	# Sync visible NPCs in current site (primary resident + ambient site_cast).
	var cur_site := str(s.world.id) if s.has("world") else "court"
	for npc in Residents.public_view(s, "host" if "host" in party else (party.keys()[0] if party else "")):
		var nid := str(npc.id)
		if nid not in v5.actors:
			var nsheet := SRDClasses.create_sheet("rogue", "human", "guild_artisan", {}, 1)
			v5.actors[nid] = {
				"id": nid,
				"name": str(npc.name),
				"alive": true,
				"role": str(npc.role),
				"control": "npc",
				"site": cur_site,
				"site_id": cur_site,
				"hex": int(npc.at),
				"at": int(npc.at),
				"species": "human",
				"class_id": "rogue",
				"sheet": nsheet,
				"gold_gp": 12,
				"equipment": {},
				"inventory": [],
				"conditions": [],
				"disposition": "friendly" if int(npc.get("rapport", 0)) > 0 else ("hostile" if int(npc.get("rapport", 0)) < 0 else "neutral"),
				"rapport": int(npc.get("rapport", 0))
			}
		else:
			var a: Dictionary = v5.actors[nid]
			a.site = cur_site
			a.site_id = cur_site
			a.hex = int(npc.at)
			a.at = int(npc.at)
			a.rapport = int(npc.get("rapport", 0))
			a.disposition = "friendly" if a.rapport > 0 else ("hostile" if a.rapport < 0 else "neutral")

static func _sync_back_to_v4(s: Dictionary, v5: Dictionary) -> void:
	const V4_CONDITIONS = ["Blessed","Poisoned","Frightened","Prone","Warded","Stabilized","Dying","Burning","Chilled","Restrained","Disengaged"]
	for id in s.get("party", {}):
		if id in v5.actors:
			var a: Dictionary = v5.actors[id]
			var pc: Dictionary = s.party[id]
			pc.hp = clampi(int(a.sheet.get("hp", pc.hp)), 0, int(pc.max_hp))
			var v4_conds := []
			for c in a.get("conditions", []):
				if str(c) in V4_CONDITIONS and str(c) not in v4_conds:
					v4_conds.append(str(c))
			pc.conditions = v4_conds
			if id == "host" and s.has("quests") and s.quests is Dictionary:
				s.quests.gold = maxi(0, int(a.get("gold_gp", s.quests.get("gold", 0))))

# ---- M1: Equipment, SRD Class & Paper-Doll Projection ----

static func equip_item(s: Dictionary, actor_id: String, item_id: String, slot := "") -> String:
	var v5 := ensure(s)
	if actor_id not in v5.actors or item_id not in v5.items:
		return ""
	var actor: Dictionary = v5.actors[actor_id]
	if item_id not in actor.inventory:
		return ""
	var inst: Dictionary = v5.items[item_id]
	var target_slot := slot
	if target_slot.is_empty():
		target_slot = str(Items.template(inst).get("slot", ""))
	if target_slot.is_empty() or not Items.valid_slot_for(inst, target_slot):
		return ""
	actor.equipment[target_slot] = item_id
	var ac := Items.armor_class(actor, v5.items)
	return "%s equips %s (%s, AC %d)." % [actor.name, str(inst.name), target_slot.replace("_", " "), ac]

static func set_autopilot(s: Dictionary, actor_id: String, enabled: bool) -> String:
	var v5 := ensure(s)
	if actor_id not in v5.actors:
		return ""
	v5.actors[actor_id].autopilot = enabled
	if actor_id in s.party and actor_id != "host":
		s.party[actor_id].ai = enabled
	return "%s combat AI autopilot %s." % [str(v5.actors[actor_id].name), "enabled" if enabled else "disabled"]

static func set_srd_class(s: Dictionary, actor_id: String, class_id: String) -> String:
	var v5 := ensure(s)
	var cls := class_id.to_lower()
	if actor_id not in v5.actors or cls not in SRDClasses.CLASSES:
		return ""
	var actor: Dictionary = v5.actors[actor_id]
	var lvl := maxi(1, int(actor.sheet.get("level", 1)))
	actor.class_id = cls
	actor.sheet = SRDClasses.create_sheet(cls, str(actor.get("species", "human")), "outlander", {}, lvl)
	actor.sheet.spells = DEFAULT_SPELLS.get(cls, []).duplicate()
	return "%s adopts the %s class (Lv %d, %d spells)." % [actor.name, cls.capitalize(), lvl, actor.sheet.spells.size()]

# ---- M2: Composable Effect Grammar ----

static func run_effects(s: Dictionary, actor_id: String, plan: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var v5 := ensure(s)
	var res := Effects.execute_turn_plan(v5, actor_id, plan, rng)
	_sync_back_to_v4(s, v5)
	var receipts := []
	for line in res.get("applied", []):
		if line is Dictionary and line.has("summary"):
			receipts.append(str(line.summary))
		elif line is String and not line.is_empty():
			receipts.append(line)
	return {"ok": not receipts.is_empty(), "receipt": " ".join(receipts), "raw": res}

# ---- M3: Schedules, Inline Dialogue Checks, Crime Loop & Companions ----

static func tick_schedules(s: Dictionary) -> void:
	if not s.has("story") or not s.has("site_cast"):
		return
	var v5 := ensure(s)
	var phase := Schedules.current_phase(v5)
	var site_id := str(s.world.id)
	var cast: Array = s.site_cast.get(site_id, [])
	if cast.is_empty():
		return
	var scene := World.scene_at(s, site_id)
	if scene.is_empty():
		return
	# Gently shift ambient NPCs 1 walkable step on phase transitions (never onto PC or keeper).
	if str(v5.get("_last_sched_phase", "")) == phase:
		return
	v5["_last_sched_phase"] = phase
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
	var v5 := ensure(s)
	if actor_id not in v5.actors or npc_id not in v5.actors:
		return {}
	var opened := await Dialogue.start_dialogue(v5, actor_id, npc_id, models)
	if opened.is_empty():
		return {}
	# Enrich with NPC display details for DialogueStage.
	var npc_actor: Dictionary = v5.actors[npc_id]
	opened.npc_id = npc_id
	opened.npc_name = str(npc_actor.name)
	opened.disposition = str(npc_actor.get("disposition", "neutral"))
	opened.rapport = int(npc_actor.get("rapport", 0))
	return opened

static func dialogue_check(s: Dictionary, actor_id: String, npc_id: String, skill: String, dc: int, line: String, rng: RandomNumberGenerator, models = null) -> Dictionary:
	var v5 := ensure(s)
	if actor_id not in v5.actors or npc_id not in v5.actors:
		return {}
	var actor: Dictionary = v5.actors[actor_id]
	var roll := rng.randi_range(1, 20)
	var abil := str(SKILL_ABILITY.get(skill.to_lower(), "cha"))
	var score := int(actor.sheet.get("abilities", {}).get(abil, 10))
	var bonus := floori((score - 10) / 2.0) + 2
	var total := roll + bonus
	var passed := total >= dc
	var check_text := "%s (%s) d20 (%d) + %d vs DC %d — %s." % [
		str(actor.name), skill.capitalize(), roll, bonus, dc,
		"Success" if passed else "Failure"
	]
	var reply := await Residents.talk(s, actor_id, npc_id, line, models)
	if reply.is_empty():
		reply = "I hear you." if passed else "That won't work on me."
	# Adjust rapport based on social check outcome.
	var delta := 1 if passed else -1
	if npc_id in s.get("residents", {}):
		var b: Dictionary = s.residents[npc_id].bonds
		b[actor_id] = clampi(int(b.get(actor_id, 0)) + delta, -3, 3)
	else:
		var cast_npc := Residents.find_cast(s, str(s.world.id), npc_id)
		if not cast_npc.is_empty():
			cast_npc.bonds[actor_id] = clampi(int(cast_npc.bonds.get(actor_id, 0)) + delta, -3, 3)
	var moral_tag := "intimidate" if skill.to_lower() == "intimidation" else ("deceive" if skill.to_lower() == "deception" else "persuade")
	var interjections := await CompanionAI.interject(v5, actor_id, line + " " + reply, moral_tag, models)
	LongMemory.record_fact(v5, "dialogue", "%s tried %s on %s (%s): %s" % [actor.name, skill, Residents.display_name(s, npc_id), "passed" if passed else "failed", line], {"site": str(s.world.id), "actors": [actor_id, npc_id]})
	return {"check": check_text, "reply": reply, "passed": passed, "interjections": interjections}

static func report_crime(s: Dictionary, actor_id: String, crime_kind: String, crime_hex := -1) -> Dictionary:
	var v5 := ensure(s)
	var hex := crime_hex if crime_hex >= 0 else int(s.party.get(actor_id, {}).get("at", 0))
	var res := Crime.report_crime(v5, actor_id, crime_kind, hex)
	if not res.is_empty():
		LongMemory.record_fact(v5, "crime", "%s was witnessed committing %s." % [str(s.party[actor_id].name), crime_kind], {"site": str(s.world.id), "actors": [actor_id]})
	return res

static func resolve_crime(s: Dictionary, choice: String, rng: RandomNumberGenerator) -> Dictionary:
	var v5 := ensure(s)
	var res := Crime.resolve_confrontation(v5, choice, rng)
	_sync_back_to_v4(s, v5)
	return res

# ---- M4: Tactical 5e Spells, Surfaces, Stealth & Rests ----

static func cast_spell(s: Dictionary, actor_id: String, spell_id: String, target_hex: int, rng: RandomNumberGenerator) -> String:
	var v5 := ensure(s)
	var sid := spell_id.to_lower().strip_edges()
	var spell := SRDSpells.get_spell(sid)
	if spell.is_empty() or actor_id not in v5.actors:
		return ""
	var site_id := str(s.world.id)
	var actor: Dictionary = v5.actors[actor_id]
	var hex := target_hex if target_hex >= 0 else int(actor.hex)
	# Out-of-combat utility spells
	if s.combat.is_empty():
		var util := Combat.cast_utility_spell(v5, actor_id, sid, {"hex": hex})
		if util.get("ok", false):
			_sync_back_to_v4(s, v5)
			LongMemory.record_fact(v5, "spell", "%s cast %s." % [actor.name, str(spell.name)], {"site": site_id, "actors": [actor_id]})
			return str(util.get("summary", "%s casts %s." % [actor.name, str(spell.name)]))
	# Surface / elemental spells (work both in and out of combat!)
	var surface_kind := ""
	match sid:
		"fire_bolt", "burning_hands", "fireball", "produce_flame":
			surface_kind = "fire"
		"grease":
			surface_kind = "oil"
		"web", "entangle":
			surface_kind = "web"
		"ray_of_frost":
			surface_kind = "ice"
		"acid_splash":
			surface_kind = "acid"
	if not surface_kind.is_empty():
		Combat.apply_surface(v5, site_id, hex, surface_kind, 3, rng)
		var dmg_note := ""
		if not s.combat.is_empty() and s.combat.has("foes"):
			var roll := rng.randi_range(1, 20)
			var dmg := rng.randi_range(1, 8) + 2
			dmg_note = " (d20 (%d) + 5 vs DC 13, %d %s damage)" % [roll, dmg, surface_kind]
			if s.combat.foes is Array and not s.combat.foes.is_empty():
				s.combat.foes[0].hp = maxi(0, int(s.combat.foes[0].hp) - dmg)
		LongMemory.record_fact(v5, "spell", "%s cast %s creating a %s surface at hex %d." % [actor.name, str(spell.name), surface_kind, hex], {"site": site_id, "actors": [actor_id]})
		return "%s casts %s at hex %d, leaving a %s surface%s." % [actor.name, str(spell.name), hex, surface_kind, dmg_note]
	if sid in ["cure_wounds", "healing_word", "goodberry"]:
		var heal := rng.randi_range(1, 8) + 3
		if actor_id in s.party:
			s.party[actor_id].hp = mini(int(s.party[actor_id].max_hp), int(s.party[actor_id].hp) + heal)
			actor.sheet.hp = s.party[actor_id].hp
		return "%s casts %s and restores %d HP." % [actor.name, str(spell.name), heal]
	return "%s casts %s." % [actor.name, str(spell.name)]

static func rest(s: Dictionary, actor_id: String, kind: String, rng: RandomNumberGenerator) -> String:
	var v5 := ensure(s)
	if not s.combat.is_empty():
		return ""
	if kind == "short":
		var res := Combat.short_rest(v5, actor_id, rng)
		_sync_back_to_v4(s, v5)
		return str(res.get("summary", "Short rest taken."))
	if kind == "long":
		var res := Combat.long_rest(v5, 40)
		if not res.get("ok", false):
			return str(res.get("reason", "Not enough camp supplies for a long rest."))
		for id in s.party:
			s.party[id].hp = int(s.party[id].max_hp)
			s.party[id].conditions = []
		_sync_back_to_v4(s, v5)
		return str(res.get("summary", "Long rest completed. Party restored."))
	return ""

static func hide_actor(s: Dictionary, actor_id: String, rng: RandomNumberGenerator) -> String:
	var v5 := ensure(s)
	var res := Combat.attempt_hide(v5, actor_id, rng)
	_sync_back_to_v4(s, v5)
	return "%s attempts to hide (d20 (%d) + %d vs DC %d) — %s." % [
		str(s.party[actor_id].name), int(res.get("roll", 10)), int(res.get("bonus", 2)),
		int(res.get("dc", 12)), "Hidden!" if bool(res.get("hidden", false)) else "Spotted."
	]

# ---- M5: Long-Horizon Memory ----

static func record_turn_memory(s: Dictionary, actor_id: String, entry: String) -> void:
	var lines := entry.split("\n", false)
	if lines.size() == 2 and ": Walk to tile " in lines[0] and lines[1].begins_with("Table: Walk to tile "):
		return
	var v5 := ensure(s)
	var clean := entry.replace("\n", " ").strip_edges().left(240)
	if clean.is_empty():
		return
	var site_id := str(s.world.id) if s.has("world") else "court"
	LongMemory.record_fact(v5, "turn", clean, {"site": site_id, "actors": [actor_id]})

static func recalled_memory_block(s: Dictionary, query_text: String, actor_id := "host") -> String:
	if not s.has("v5") or not s.v5 is Dictionary:
		return ""
	var site_id := str(s.world.id) if s.has("world") else "court"
	return LongMemory.format_recalled_block(s.v5, query_text, {"site": site_id, "actor": actor_id}, 4)

# ---- M1/M3: Lazy NPC Stock & Authoritative Trading ----

static func _stock_catalog_for(role: String) -> Array:
	var low := role.to_lower()
	for key in ROLE_STOCK:
		if key != "default" and key in low:
			return ROLE_STOCK[key]
	return ROLE_STOCK["default"]

static func ensure_npc_stock(s: Dictionary, npc_id: String) -> Array:
	var v5 := ensure(s)
	if npc_id not in v5.actors:
		return []
	var npc: Dictionary = v5.actors[npc_id]
	if npc.has("stock") and npc.stock is Array and not npc.stock.is_empty():
		return npc.stock
	var stock := []
	var role := str(npc.get("role", ""))
	for cat_id in _stock_catalog_for(role):
		if cat_id in Items.CATALOG:
			var iid := "ware_%s_%s" % [npc_id.replace(":", "_"), cat_id]
			if iid not in v5.items:
				var inst := Items.create_instance(iid, cat_id)
				if not inst.is_empty():
					v5.items[iid] = inst
					stock.append(iid)
			else:
				stock.append(iid)
	npc.stock = stock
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
	var v5 := ensure(s)
	ensure_npc_stock(s, npc_id)
	if actor_id not in v5.actors or npc_id not in v5.actors or item_id not in v5.items:
		return ""
	var buyer: Dictionary = v5.actors[actor_id]
	var seller: Dictionary = v5.actors[npc_id]
	var stock: Array = seller.get("stock", [])
	if item_id not in stock:
		return ""
	var inst: Dictionary = v5.items[item_id]
	var price := _buy_price(inst, int(seller.get("rapport", 0)))
	if int(buyer.get("gold_gp", 0)) < price:
		return "%s does not have enough gold (%d needed, %d carried)." % [buyer.name, price, int(buyer.get("gold_gp", 0))]
	buyer.gold_gp = int(buyer.get("gold_gp", 0)) - price
	seller.gold_gp = int(seller.get("gold_gp", 0)) + price
	stock.erase(item_id)
	buyer.inventory.append(item_id)
	if str(inst.get("catalog_id", "")) == "camp_supplies":
		v5.camp_supplies = int(v5.get("camp_supplies", 80)) + 10
	_record_trade(v5, npc_id, actor_id, "bought %s (%d gp)" % [str(inst.name), price])
	_sync_back_to_v4(s, v5)
	s.open_trade_npc = npc_id
	LongMemory.record_fact(v5, "trade", "%s bought %s from %s for %d gp." % [buyer.name, str(inst.name), seller.name, price], {"site": str(s.world.id), "actors": [actor_id, npc_id]})
	return "%s buys %s from %s for %d gold crown%s." % [buyer.name, str(inst.name), seller.name, price, "" if price == 1 else "s"]

static func sell_item(s: Dictionary, actor_id: String, npc_id: String, item_id: String) -> String:
	var v5 := ensure(s)
	ensure_npc_stock(s, npc_id)
	if actor_id not in v5.actors or npc_id not in v5.actors or item_id not in v5.items:
		return ""
	var seller_pc: Dictionary = v5.actors[actor_id]
	var merchant: Dictionary = v5.actors[npc_id]
	if item_id not in seller_pc.get("inventory", []):
		return ""
	var inst: Dictionary = v5.items[item_id]
	var val := _sell_price(inst)
	# Unequip if currently worn.
	var eq: Dictionary = seller_pc.get("equipment", {})
	for slot in eq.keys():
		if str(eq[slot]) == item_id:
			eq.erase(slot)
	seller_pc.inventory.erase(item_id)
	merchant.stock.append(item_id)
	seller_pc.gold_gp = int(seller_pc.get("gold_gp", 0)) + val
	_record_trade(v5, npc_id, actor_id, "sold %s (%d gp)" % [str(inst.name), val])
	_sync_back_to_v4(s, v5)
	s.open_trade_npc = npc_id
	LongMemory.record_fact(v5, "trade", "%s sold %s to %s for %d gp." % [seller_pc.name, str(inst.name), merchant.name, val], {"site": str(s.world.id), "actors": [actor_id, npc_id]})
	return "%s sells %s to %s for %d gold crown%s." % [seller_pc.name, str(inst.name), merchant.name, val, "" if val == 1 else "s"]

static func _record_trade(v5: Dictionary, npc_id: String, actor_id: String, note: String) -> void:
	if not v5.has("trade_log") or not v5.trade_log is Dictionary:
		v5.trade_log = {}
	var key := "%s::%s" % [npc_id, actor_id]
	var entries: Array = v5.trade_log.get(key, [])
	entries.append(note)
	if entries.size() > 4:
		entries = entries.slice(-4)
	v5.trade_log[key] = entries

static func recent_trades(s: Dictionary, npc_id: String, actor_id: String) -> Array:
	if not s.has("v5") or not s.v5 is Dictionary:
		return []
	var key := "%s::%s" % [npc_id, actor_id]
	return s.v5.get("trade_log", {}).get(key, []).duplicate()

static func trade_view(s: Dictionary, actor_id: String, npc_id: String) -> Dictionary:
	var v5 := ensure(s)
	if actor_id not in v5.actors or npc_id not in v5.actors:
		return {}
	var stock_ids := ensure_npc_stock(s, npc_id)
	var buyer: Dictionary = v5.actors[actor_id]
	var npc: Dictionary = v5.actors[npc_id]
	var rapport := int(npc.get("rapport", 0))
	var wares := []
	for iid in stock_ids:
		if iid in v5.items:
			var inst: Dictionary = v5.items[iid]
			wares.append({
				"id": iid, "name": str(inst.name), "category": str(Items.template(inst).get("category", "gear")),
				"weight": float(inst.get("weight", 1.0)), "price": _buy_price(inst, rapport)
			})
	var pack := []
	for iid in buyer.get("inventory", []):
		if iid in v5.items:
			var inst: Dictionary = v5.items[iid]
			pack.append({
				"id": iid, "name": str(inst.name), "category": str(Items.template(inst).get("category", "gear")),
				"weight": float(inst.get("weight", 1.0)), "price": _sell_price(inst)
			})
	return {
		"npc_id": npc_id, "npc_name": str(npc.name), "npc_role": str(npc.get("role", "Local")),
		"gold_gp": int(buyer.get("gold_gp", 0)), "wares": wares, "pack": pack
	}

# ---- M6: Unified Snapshot Projection for PaperDoll, World25D, LoomTree & Surfaces ----

static func project_snapshot(s: Dictionary, actor_id: String) -> Dictionary:
	var v5 := ensure(s)
	var site_id := str(s.world.id) if s.has("world") else "court"
	var actors_out := {}
	for aid in v5.actors:
		var a: Dictionary = v5.actors[aid].duplicate(true)
		a.ac = Items.armor_class(a, v5.items)
		a.carry_weight = Items.carry_weight(a, v5.items)
		a.carry_capacity = Items.carry_capacity(a)
		a.encumbered = Items.is_encumbered(a, v5.items)
		actors_out[aid] = a
	var site_v5: Dictionary = v5.sites.get(site_id, {"id": site_id, "name": site_id, "indoors": false, "layout": {"width": 8, "height": 8, "floor": "flagstone"}, "props": {}, "portals": {}, "surfaces": {}}).duplicate(true)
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
	var trade_data := trade_view(s, actor_id, trade_npc) if not trade_npc.is_empty() else {}
	return {
		"site": site_v5,
		"actors": actors_out,
		"items": v5.items.duplicate(true),
		"surfaces": site_v5.get("surfaces", {}).duplicate(true),
		"camp_supplies": int(v5.get("camp_supplies", 80)),
		"bounty": int(v5.get("bounties", {}).get(site_id, 0)),
		"confrontation": v5.get("active_confrontation", {}).duplicate(true),
		"loom_tree": loom_tree_data,
		"trade": trade_data
	}
