extends SceneTree

const Campaign = preload("res://tests/rules_fixture.gd")
const Entities = preload("res://engine/entities.gd")
const Items = preload("res://rules/items.gd")
const Classes = preload("res://rules/srd_classes.gd")

func _initialize():
	assert(_test_srd_classes_and_items())
	assert(_test_multi_actor_scene())
	assert(_test_paper_doll_and_derived_math())
	assert(_test_corpse_and_container_looting())
	assert(_test_real_merchant_trade())
	assert(_test_camp_roster_swap())
	assert(_test_zero_legacy_and_privacy())
	print("PASS m1_entities")
	quit()

func _test_srd_classes_and_items() -> bool:
	# All 12 SRD classes produce valid sheets up to level 12
	assert(Classes.CLASSES.size() == 12)
	for cid in Classes.CLASSES:
		var sheet := Classes.create_sheet(cid, "human", "soldier", {"str": 14, "dex": 12, "con": 14, "int": 12, "wis": 12, "cha": 12}, 12)
		assert(not sheet.is_empty())
		assert(sheet.level == 12)
		assert(sheet.max_hp > 0)
	return true

func _test_multi_actor_scene() -> bool:
	var s := Campaign.new_campaign("The Gilded Stag")
	var tavern := Campaign.add_site(s, {"name": "The Gilded Stag Taproom", "prefab": "tavern_hearth", "indoors": true, "lighting": "hearth"})
	# 4 active party members
	var p1 := Entities.create_actor(s, {"name": "Rowan", "class_id": "fighter", "species_id": "human", "background_id": "soldier", "control": "player", "seat": "host", "site_id": tavern, "at": 10})
	var p2 := Entities.create_actor(s, {"name": "Lyra", "class_id": "wizard", "species_id": "elf", "background_id": "sage", "control": "companion", "site_id": tavern, "at": 11})
	var p3 := Entities.create_actor(s, {"name": "Bram", "class_id": "cleric", "species_id": "dwarf", "background_id": "acolyte", "control": "companion", "site_id": tavern, "at": 12})
	var p4 := Entities.create_actor(s, {"name": "Vex", "class_id": "rogue", "species_id": "halfling", "background_id": "criminal", "control": "companion", "site_id": tavern, "at": 13})
	for pid in [p1, p2, p3, p4]:
		assert(Entities.add_to_party(s, pid) == "party")
	# 4 distinct NPCs simultaneously in the same site
	var innkeep := Entities.create_actor(s, {"name": "Maren", "class_id": "bard", "species_id": "human", "background_id": "guild_artisan", "control": "npc", "disposition": "friendly", "site_id": tavern, "at": 20, "gold_gp": 80, "merchant": {"markup": 1.0}})
	var guard := Entities.create_actor(s, {"name": "Watchman Tor", "class_id": "fighter", "species_id": "half_orc", "background_id": "soldier", "control": "npc", "disposition": "neutral", "site_id": tavern, "at": 21})
	var patron := Entities.create_actor(s, {"name": "Old Corvus", "class_id": "warlock", "species_id": "tiefling", "background_id": "noble", "control": "npc", "disposition": "wary", "site_id": tavern, "at": 22})
	var thug := Entities.create_actor(s, {"name": "Knife-Ear Dace", "class_id": "rogue", "species_id": "half_elf", "background_id": "criminal", "control": "npc", "disposition": "hostile", "site_id": tavern, "at": 23})
	assert(Entities.actors_at_site(s, tavern).size() == 8)
	assert(s.actors[innkeep].disposition == "friendly")
	assert(s.actors[guard].disposition == "neutral")
	assert(s.actors[patron].disposition == "wary")
	assert(s.actors[thug].disposition == "hostile")
	assert(Campaign.valid(s))
	return true

func _test_paper_doll_and_derived_math() -> bool:
	var s := Campaign.new_campaign("Math Verification")
	var site := Campaign.add_site(s, {"name": "Training Yard"})
	# Fighter with STR 16 (+3), DEX 16 (+3) after species
	var hero := Entities.create_actor(s, {
		"name": "Alden", "class_id": "fighter", "species_id": "human", "background_id": "soldier",
		"abilities": {"str": 15, "dex": 15, "con": 13, "int": 9, "wis": 9, "cha": 9},
		"control": "player", "site_id": site, "at": 1, "equip_starting": false
	})
	# Unarmored AC = 10 + 3 DEX = 13
	assert(Items.armor_class(s.actors[hero], s.items) == 13)
	# Equip Chain Mail (16) + Shield (+2) = 18 AC
	var cm := Entities.spawn_item(s, "chain_mail")
	var sh := Entities.spawn_item(s, "shield")
	Entities.give_item(s, hero, cm)
	Entities.give_item(s, hero, sh)
	assert(Entities.equip_item(s, hero, cm, "armor"))
	assert(Entities.equip_item(s, hero, sh, "off_hand"))
	assert(Items.armor_class(s.actors[hero], s.items) == 18)
	# Cloak of Protection (+1 AC) -> 19 AC
	var cloak := Entities.spawn_item(s, "cloak_of_protection")
	Entities.give_item(s, hero, cloak)
	assert(Entities.equip_item(s, hero, cloak, "cloak"))
	assert(Items.armor_class(s.actors[hero], s.items) == 19)
	# Rapier uses DEX when DEX > STR; Longsword uses STR
	var rogue := Entities.create_actor(s, {
		"name": "Kael", "class_id": "rogue", "species_id": "elf", "background_id": "criminal",
		"abilities": {"str": 10, "dex": 16, "con": 12, "int": 12, "wis": 10, "cha": 10},
		"control": "companion", "site_id": site, "at": 2, "equip_starting": false
	})
	var rapier := Entities.spawn_item(s, "rapier")
	var longsword := Entities.spawn_item(s, "longsword")
	Entities.give_item(s, rogue, rapier)
	Entities.give_item(s, rogue, longsword)
	assert(Entities.equip_item(s, rogue, rapier, "main_hand"))
	var rap_prof := Items.attack_profile(s.actors[rogue], s.items, "main_hand")
	assert(rap_prof.ability == "dex" and rap_prof.attack_bonus == 6) # +4 DEX (18) + 2 prof
	assert(Entities.equip_item(s, rogue, longsword, "main_hand"))
	var ls_prof := Items.attack_profile(s.actors[rogue], s.items, "main_hand")
	assert(ls_prof.ability == "str" and ls_prof.attack_bonus == 2) # +0 STR (10) + 2 prof
	# Equipping two-handed Greatsword auto-unequips off_hand Shield
	var gs := Entities.spawn_item(s, "greatsword")
	Entities.give_item(s, hero, gs)
	assert(Entities.equip_item(s, hero, gs, "main_hand"))
	assert(s.actors[hero].equipment.off_hand == "")
	assert(sh in s.actors[hero].inventory)
	# Weight cap = STR * 15 lb (16 * 15 = 240 lb)
	assert(not Items.is_encumbered(s.actors[hero], s.items))
	for i in 4:
		var plate := Entities.spawn_item(s, "plate_armor") # 65 lb each -> +260 lb
		Entities.give_item(s, hero, plate)
	assert(Items.is_encumbered(s.actors[hero], s.items))
	assert(Campaign.valid(s))
	return true

func _test_corpse_and_container_looting() -> bool:
	var s := Campaign.new_campaign("Loot Test")
	var crypt := Campaign.add_site(s, {"name": "Sunken Crypt"})
	var hero := Entities.create_actor(s, {"name": "Rowan", "class_id": "fighter", "control": "player", "site_id": crypt, "at": 5, "gold_gp": 10})
	var bandit := Entities.create_actor(s, {"name": "Bandit Captain", "class_id": "rogue", "control": "npc", "disposition": "hostile", "site_id": crypt, "at": 6, "gold_gp": 35})
	var bandit_rapier: String = s.actors[bandit].equipment.main_hand
	assert(not bandit_rapier.is_empty())
	# Killing the bandit leaves their real gear & gold on a lootable corpse
	var corpse_id := Entities.kill_actor(s, bandit)
	assert(not corpse_id.is_empty())
	assert(not s.actors[bandit].alive)
	assert(bandit_rapier in s.sites[crypt].props[corpse_id].contents)
	var haul := Entities.loot_all(s, hero, crypt, corpse_id)
	assert(bandit_rapier in haul.items and haul.gold_gp == 35)
	assert(bandit_rapier in s.actors[hero].inventory)
	assert(s.actors[hero].gold_gp == 45)
	# Locked chest blocks looting until unlocked, then transfers exact item without duplication
	var gem_ring := Entities.spawn_item(s, "ring_of_protection")
	var chest_id := Entities.add_prop(s, crypt, {
		"kind": "chest", "label": "Iron Strongbox", "at": 7,
		"tags": ["container", "lockable"], "locked_dc": 15, "open": false,
		"contents": [gem_ring], "gold_gp": 50
	})
	assert(Entities.loot_all(s, hero, crypt, chest_id).is_empty())
	assert(Entities.unlock_prop(s, crypt, chest_id))
	var chest_haul := Entities.loot_all(s, hero, crypt, chest_id)
	assert(gem_ring in chest_haul.items and chest_haul.gold_gp == 50)
	assert(gem_ring in s.actors[hero].inventory)
	assert(s.actors[hero].gold_gp == 95)
	assert(Campaign.valid(s))
	return true

func _test_real_merchant_trade() -> bool:
	var s := Campaign.new_campaign("Market Day")
	var market := Campaign.add_site(s, {"name": "Highgate Bazaar"})
	var buyer := Entities.create_actor(s, {"name": "Rowan", "class_id": "fighter", "control": "player", "site_id": market, "at": 3, "gold_gp": 100})
	var vendor := Entities.create_actor(s, {"name": "Hilda", "class_id": "bard", "control": "npc", "disposition": "friendly", "site_id": market, "at": 4, "gold_gp": 200, "merchant": {"markup": 1.0}})
	var potion := Entities.spawn_item(s, "potion_of_healing")
	Entities.give_item(s, vendor, potion)
	# Buy moves exact instance & transfers GP
	var buy_res := Entities.buy_item(s, buyer, vendor, potion)
	assert(buy_res.get("ok", false))
	assert(potion in s.actors[buyer].inventory and potion not in s.actors[vendor].inventory)
	assert(s.actors[buyer].gold_gp == 50 and s.actors[vendor].gold_gp == 250)
	# Sell moves exact instance back at 50% value (25 gp)
	var sell_res := Entities.sell_item(s, buyer, vendor, potion)
	assert(sell_res.get("ok", false) and sell_res.payout_gp == 25)
	assert(potion in s.actors[vendor].inventory and potion not in s.actors[buyer].inventory)
	assert(s.actors[buyer].gold_gp == 75 and s.actors[vendor].gold_gp == 225)
	# Hostile merchant refuses trade
	s.actors[vendor].disposition = "hostile"
	var refused := Entities.buy_item(s, buyer, vendor, potion)
	assert(refused.get("error") == "hostile")
	assert(Campaign.valid(s))
	return true

func _test_camp_roster_swap() -> bool:
	var s := Campaign.new_campaign("Full Company")
	var road := Campaign.add_site(s, {"name": "North Road"})
	for i in 4:
		var aid := Entities.create_actor(s, {"name": "Hero %d" % i, "class_id": "fighter", "control": "player" if i == 0 else "companion", "site_id": road, "at": 10 + i})
		assert(Entities.add_to_party(s, aid) == "party")
	# Recruiting a 5th NPC places them in camp_ids with all stats & gear intact
	var npc := Entities.create_actor(s, {"name": "Sera", "class_id": "paladin", "species_id": "tiefling", "level": 3, "control": "npc", "site_id": road, "at": 20, "gold_gp": 77})
	var npc_weapon: String = s.actors[npc].equipment.main_hand
	assert(Entities.recruit_npc(s, npc) == "camp")
	assert(npc in s.camp_ids and s.actors[npc].in_camp and s.actors[npc].control == "companion")
	# Swap Sera into active party in place of Hero 3
	var outgoing: String = s.party_ids[3]
	var out_hex: int = s.actors[outgoing].at
	assert(Entities.swap_camp_member(s, outgoing, npc))
	assert(npc in s.party_ids and outgoing in s.camp_ids)
	assert(not s.actors[npc].in_camp and s.actors[npc].at == out_hex and s.actors[npc].site_id == road)
	assert(s.actors[npc].sheet.level == 3 and s.actors[npc].gold_gp == 77 and s.actors[npc].equipment.main_hand == npc_weapon)
	assert(Campaign.valid(s))
	return true

func _test_zero_legacy_and_privacy() -> bool:
	var s := Campaign.new_campaign("Ash & Iron", {}, "stream_async")
	s.secrets.notes = "The Baron murdered the rightful heir."
	var hall := Campaign.add_site(s, {"name": "Ashkeep Hall", "indoors": true})
	var hero := Entities.create_actor(s, {"name": "Rowan", "class_id": "wizard", "control": "player", "site_id": hall, "at": 5})
	Entities.add_to_party(s, hero)
	# Hidden portal + locked chest must not leak in public snapshot
	var secret_door := Entities.add_portal(s, hall, {"label": "Vault Passage", "at": 9, "kind": "door", "hidden_dc": 16, "discovered": false})
	var hidden_loot := Entities.spawn_item(s, "iron_key", {"name": "Baron's Vault Key"})
	var locked_box := Entities.add_prop(s, hall, {"kind": "chest", "label": "Baron's Coffer", "at": 8, "locked_dc": 16, "open": false, "contents": [hidden_loot], "gold_gp": 120})
	var snap := Campaign.snapshot(s, hero)
	assert(not snap.has("secrets"))
	assert(secret_door not in snap.site.portals)
	assert(snap.site.props[locked_box].contents.is_empty())
	assert(snap.site.props[locked_box].gold_gp == 0)
	# JSON round-trip & zero Lantern Reach legacy keys
	var raw := JSON.stringify(s)
	for forbidden in ["\"court\"", "\"quay\"", "\"archive\"", "\"fen\"", "\"pearl\"", "\"shore\"", "\"survey\""]:
		assert(forbidden not in raw)
	var parsed: Dictionary = JSON.parse_string(raw)
	assert(Campaign.valid(parsed))
	return true
