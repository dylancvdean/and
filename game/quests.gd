extends RefCounted

# Connected Quest, Clue, Key-Item & Gold Web for tabletop campaigns.
# Links tavern hooks -> named keys -> locked doors/vaults -> NPC confrontations,
# replacing generic arcade shard/banner pickups with coherent fantasy threads.

const Party = preload("res://game/party.gd")
const Stories = preload("res://game/stories.gd")
const People = preload("res://game/people.gd")

const WEBS = {
	"grove": {
		"title": "The Drowned King's Seal",
		"key_item": "Rusted Cellar Key",
		"evidence": "Aldric's Signet Letter",
		"leads": [
			{"id":"hook", "title":"Read the Bounty Board", "status":"active", "site":"court", "trigger":"notice_board",
			 "note":"A pinned writ in the tavern posts forty gold crowns for anyone who traces King Aldric's missing iron seal."},
			{"id":"scout", "title":"Tend the Wounded Scout", "status":"active", "site":"court", "trigger":"fallen",
			 "note":"A mud-caked road-scout nursing a gash by the hearth was the last soul to flee the Thornwood ford."},
			{"id":"cellar", "title":"Open the Cellar Trapdoor", "status":"locked", "site":"court", "trigger":"cellar_door",
			 "note":"Smugglers hid a waterlogged ledger beneath the taproom floorboards. The Rusted Cellar Key opens it cleanly."},
			{"id":"confront", "title":"Follow the Seal to the Crossroads", "status":"locked", "site":"quay", "trigger":"talk",
			 "note":"Carry Aldric's Signet Letter out to the Crossroads and press the locals about who broke the barrow seal."}
		]
	},
	"ember": {
		"title": "The Living Rune-Anvil",
		"key_item": "Brass Smelter Token",
		"evidence": "Sealed Guild Contract",
		"leads": [
			{"id":"hook", "title":"Read the Guild Notice Board", "status":"active", "site":"court", "trigger":"notice_board",
			 "note":"Guild factors posted a writ warning that the deep shafts beneath Khaz-Vorn have gone silent."},
			{"id":"scout", "title":"Question the Fallen Delver", "status":"active", "site":"court", "trigger":"fallen",
			 "note":"A soot-blackened delver dragged himself back to the taproom clutching a Brass Smelter Token."},
			{"id":"cellar", "title":"Unlock the Cellar Strongbox", "status":"locked", "site":"court", "trigger":"cellar_door",
			 "note":"The Brass Smelter Token opens the locked cellar hatch hiding Master Corvus's Sealed Guild Contract."},
			{"id":"confront", "title":"Confront the Forge-Tender", "status":"locked", "site":"quay", "trigger":"talk",
			 "note":"Bring the Sealed Guild Contract to the outer shafts and expose who hired sellswords to collapse the tunnel."}
		]
	},
	"frost": {
		"title": "Bells of the Hoarfrost Keep",
		"key_item": "Iron Watchtower Key",
		"evidence": "Frost-Stiff Watch Log",
		"leads": [
			{"id":"hook", "title":"Read the Watch Writ", "status":"active", "site":"court", "trigger":"notice_board",
			 "note":"A frozen dispatch pinned by the door warns that the mountain pass bells tolled thrice before the courier vanished."},
			{"id":"scout", "title":"Tend the Frostbitten Scout", "status":"active", "site":"court", "trigger":"fallen",
			 "note":"A shivering scout by the hearth still clutches the Iron Watchtower Key."},
			{"id":"cellar", "title":"Pry the Cellar Trapdoor", "status":"locked", "site":"court", "trigger":"cellar_door",
			 "note":"Use the Iron Watchtower Key on the taproom trapdoor to recover the hidden Frost-Stiff Watch Log."},
			{"id":"confront", "title":"Carry the Watch Log Outward", "status":"locked", "site":"quay", "trigger":"talk",
			 "note":"Take the Frost-Stiff Watch Log to the snowy road and confront whoever silenced the watchtower bells."}
		]
	}
}

const SHOP_ITEMS = {
	"ale": {"label":"Hot Stew & Ale", "cost":3, "desc":"Restores 4 HP to the company and clears Poisoned."},
	"draught": {"label":"Healing Draught", "cost":8, "desc":"Adds a Healing draught (2d4+2 HP) to your pack."},
	"oil": {"label":"Whetstone Oil", "cost":6, "desc":"Adds Whetstone oil (+2 weapon damage) to your pack."},
	"antitoxin": {"label":"Antitoxin", "cost":5, "desc":"Adds Antitoxin to your pack."},
	"rumor": {"label":"Buy a Round for Rumors", "cost":4, "desc":"Loosens tongues in the taproom, revealing a clue or key lead."}
}

static func ensure(s: Dictionary) -> Dictionary:
	if not s.has("story"):
		return {}
	if s.get("quests") is Dictionary and s.quests.has("leads"):
		return s.quests
	# Existing campaigns retain their ledger. Custom starts acquire leads from
	# actual campaign events via on_fact, without inheriting unrelated evidence.
	var tmpl: Dictionary = WEBS[s.story.biome] if Stories.is_authored(s.story) else {}
	var leads := []
	for item in tmpl.get("leads", []):
		leads.append(item.duplicate())
	s.quests = {
		"title": str(s.story.get("title", "")),
		"gold": 12,
		"keys": [],
		"evidence": [],
		"key_item": tmpl.get("key_item", ""),
		"evidence_item": tmpl.get("evidence", ""),
		"leads": leads
	}
	return s.quests

static func _set_lead(q: Dictionary, id: String, new_status: String):
	for lead in q.leads:
		if lead.id == id:
			lead.status = new_status
			return

static func _lead_status(q: Dictionary, id: String) -> String:
	for lead in q.leads:
		if lead.id == id:
			return str(lead.status)
	return ""

static func has_key(s: Dictionary) -> bool:
	var q := ensure(s)
	return not q.is_empty() and q.key_item in q.keys

static func has_evidence(s: Dictionary) -> bool:
	var q := ensure(s)
	return not q.is_empty() and q.evidence_item in q.evidence

static func on_site(s: Dictionary, kind: String, pc: Dictionary) -> String:
	var q := ensure(s)
	if q.is_empty() or not q.key_item or s.world.id != "court":
		return ""
	match kind:
		"notice_board":
			if _lead_status(q, "hook") != "done":
				_set_lead(q, "hook", "done")
				if _lead_status(q, "cellar") == "locked":
					_set_lead(q, "cellar", "active")
				q.gold = int(q.gold) + 5
				return " [Quest Updated: Read the writ (+5 gold crowns). New lead: investigate the Cellar Trapdoor or the Wounded Scout.]"
		"fallen":
			if _lead_status(q, "scout") != "done":
				_set_lead(q, "scout", "done")
				if q.key_item not in q.keys:
					q.keys.append(q.key_item)
				if _lead_status(q, "cellar") == "locked":
					_set_lead(q, "cellar", "active")
				return " [Quest Updated: Recovered %s! It fits the Cellar Trapdoor.]" % q.key_item
		"cellar_door", "locked":
			if s.world.id == "court" and _lead_status(q, "cellar") != "done":
				_set_lead(q, "cellar", "done")
				if q.evidence_item not in q.evidence:
					q.evidence.append(q.evidence_item)
				_set_lead(q, "confront", "active")
				q.gold = int(q.gold) + 15
				if pc:
					Party.grant_xp(pc, 40)
				return " [Quest Updated: Recovered %s and 15 gold crowns (+40 XP)! Carry this evidence out to the Crossroads.]" % q.evidence_item
	return ""

static func on_talk(s: Dictionary, site_id: String, pc: Dictionary, action := "", npc_id := "") -> String:
	var q := ensure(s)
	if q.is_empty() or not q.key_item or not npc_id or People.current(s, site_id) != npc_id:
		return ""
	# Accept explicit requests only. A greeting, conditional or description of a
	# possible future handoff must never silently finish a quest.
	var line := action.strip_edges().to_lower().rstrip(".!").trim_prefix("i ")
	var request := line.trim_suffix("?").trim_prefix("please ")
	var wants_key := false
	for name in ["key", "cellar key", q.key_item.to_lower()]:
		for prefix in ["ask for the ", "give me the ", "may i have the ", "can i have the "]:
			if request == prefix + name:
				wants_key = true
	if wants_key and site_id == "court" and q.key_item not in q.keys and _lead_status(q, "hook") == "done":
		q.keys.append(q.key_item)
		if _lead_status(q, "cellar") == "locked":
			_set_lead(q, "cellar", "active")
		return " [Key Received: %s]" % q.key_item
	var presented := false
	for verb in ["show ", "present ", "hand over "]:
		if line.begins_with(verb) and line.trim_prefix(verb).trim_prefix("you ").trim_prefix("the ") in ["evidence", q.evidence_item.to_lower()]:
			presented = true
	if not presented:
		return ""
	var confrontation := _lead(q, "confront")
	if confrontation.get("site") == site_id and confrontation.get("status") == "active" and has_evidence(s):
		_set_lead(q, "confront", "done")
		q.gold = int(q.gold) + 25
		if pc:
			Party.grant_xp(pc, 60)
		return " [Quest Completed: Presented %s! Earned 25 gold crowns and 60 XP.]" % q.evidence_item
	return ""

static func barter(s: Dictionary, actor: String, item_id: String, discount := 0) -> String:
	var q := ensure(s)
	if q.is_empty() or item_id not in SHOP_ITEMS or actor not in s.party:
		return ""
	if item_id == "rumor" and not q.key_item:
		return "Nobody offers a lead. No gold spent."
	var item: Dictionary = SHOP_ITEMS[item_id]
	var cost: int = maxi(1, int(item.cost) - discount)
	if int(q.gold) < cost:
		return "Not enough gold crowns (%d/%d gold)." % [int(q.gold), cost]
	q.gold = int(q.gold) - cost
	match item_id:
		"ale":
			for member in Party.local(s).values():
				member.hp = mini(member.max_hp, member.hp + 4)
				if "Poisoned" in member.conditions:
					member.conditions.erase("Poisoned")
			return "You buy hot stew and dark ale for %d gold crowns (%d gold left). The company recovers up to 4 HP." % [cost, int(q.gold)]
		"draught", "oil", "antitoxin":
			var label: String = {"draught":"Healing draught","oil":Party.OIL,"antitoxin":Party.ANTITOXIN}[item_id]
			Party.give_supply(s,actor,label)
			return "You buy %s for %d gold crowns (%d gold left)." % [label,cost,int(q.gold)]
		"rumor":
			if q.key_item not in q.keys:
				q.keys.append(q.key_item)
				if _lead_status(q, "cellar") == "locked":
					_set_lead(q, "cellar", "active")
				return "A round of ale loosens tongues (%d gold left). A dockhand slips you the %s and nods toward the Cellar Trapdoor." % [int(q.gold), q.key_item]
			return "A round of ale loosens tongues (%d gold left). Patrons mutter that the real trail leads out past the tavern door toward the Crossroads." % int(q.gold)
	return ""

static func _lead(q: Dictionary, id: String) -> Dictionary:
	for lead in q.leads:
		if lead.id == id:
			return lead
	return {}

# Ledger consumer: durable world facts open, close or redirect leads.
static func on_fact(s: Dictionary, fact: Dictionary, ctx: Dictionary) -> String:
	var q := ensure(s)
	if q.is_empty():
		return ""
	match fact.kind:
		"killed":
			var blood := "blood_" + str(fact.faction)
			if fact.faction and _lead_status(q, blood) != "active":
				var lead := _lead(q, blood)
				if lead.is_empty():
					if not _make_room(q):
						return ""
					lead = {"id":blood, "trigger":"amends"}
					q.leads.append(lead)
				lead.merge({"title":"Answer for %s" % ctx.target_name, "status":"active", "site":fact.site,
					"note":"%s want blood-price for %s. Pay amends (/amends) where they gather, or expect hostility." % [ctx.faction_name, ctx.target_name]}, true)
				return "[Quest Updated: %s demand answers for %s.]" % [ctx.faction_name, ctx.target_name]
		"amends":
			if _lead_status(q, "blood_" + str(fact.faction)) == "active":
				_set_lead(q, "blood_" + str(fact.faction), "done")
				return "[Quest Updated: Blood-price paid.]"
		"agenda":
			if fact.faction == "threat" and _lead_status(q, "threat_" + str(fact.site)) == "" and _make_room(q):
				q.leads.append({"id":"threat_" + str(fact.site), "title":"Break the threat at %s" % ctx.site_name,
					"status":"active", "site":fact.site, "trigger":"victory",
					"note":"Travelers say %s gather at %s while it stands unguarded." % [ctx.faction_name, ctx.site_name]})
		"victory":
			if _lead_status(q, "threat_" + str(fact.site)) == "active":
				_set_lead(q, "threat_" + str(fact.site), "done")
				q.gold = int(q.gold) + 10
				return "[Quest Updated: The threat at %s is broken (+10 gold crowns).]" % ctx.site_name
	return ""

# Ledger leads may retire the oldest finished ledger lead when the log is full.
static func _make_room(q: Dictionary) -> bool:
	if q.leads.size() < 16:
		return true
	for i in q.leads.size():
		var old: Dictionary = q.leads[i]
		if old.status in ["done","failed"] and (str(old.id).begins_with("blood_") or str(old.id).begins_with("threat_") or old.has("condition")):
			q.leads.remove_at(i)
			return true
	return false

static func blood_owed(s: Dictionary, site: String) -> Array:
	var q := ensure(s)
	var out := []
	for lead in q.get("leads", []):
		if str(lead.id).begins_with("blood_") and lead.status == "active" and lead.site == site:
			out.append(str(lead.id).trim_prefix("blood_"))
	return out

static func brief(s: Dictionary) -> String:
	var q := ensure(s)
	if q.is_empty():
		return ""
	var active := PackedStringArray()
	for lead in q.leads:
		if lead.status == "active":
			active.append(str(lead.title) + " (" + str(lead.note) + ")")
	var parts := PackedStringArray()
	if active.size() > 0:
		parts.append("Active leads: " + "; ".join(active.slice(0, 2)))
	if q.keys.size() > 0:
		parts.append("Party keys: " + ", ".join(q.keys))
	if q.evidence.size() > 0:
		parts.append("Party evidence: " + ", ".join(q.evidence))
	parts.append("Party purse: %d gold crowns" % int(q.gold))
	return " | ".join(parts)

static func public_view(s: Dictionary) -> Dictionary:
	var q := ensure(s)
	if q.is_empty():
		return {}
	return q.duplicate(true)

# A lead follows an actual unresolved condition. No scripted completion verb
# or repeatable reward is needed. The same reducer handles offscreen changes.
static func condition(s: Dictionary, key: String, title: String, note: String, active: bool, site: String, failed := false) -> String:
	if not s.has("story"):
		return ""
	var q := ensure(s)
	var lead := _lead(q,key)
	var status := "failed" if failed else ("active" if active else "done")
	if not lead:
		if not active or not _make_room(q):
			return ""
		lead = {"id":key,"site":site,"condition":true,"trigger":"world","title":title,"note":note}
		q.leads.append(lead)
	if lead.get("status") == status:
		return ""
	lead.status = status
	return {"failed":"Lead failed: ","active":"New lead: ","done":"Resolved: "}[status] + str(lead.title) + "."
