extends RefCounted

# Connected Quest, Clue, Key-Item & Gold Web for tabletop campaigns.
# Links tavern hooks -> named keys -> locked doors/vaults -> NPC confrontations,
# replacing generic arcade shard/banner pickups with coherent fantasy threads.

const Party = preload("res://game/party.gd")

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
	var biome: String = str(s.story.get("biome", "grove"))
	var tmpl: Dictionary = WEBS.get(biome, WEBS.grove)
	var leads := []
	for item in tmpl.leads:
		leads.append(item.duplicate())
	s.quests = {
		"title": str(s.story.get("title", tmpl.title)),
		"gold": 12,
		"keys": [],
		"evidence": [],
		"key_item": tmpl.key_item,
		"evidence_item": tmpl.evidence,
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
	if q.is_empty():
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

static func on_talk(s: Dictionary, site_id: String, pc: Dictionary) -> String:
	var q := ensure(s)
	if q.is_empty():
		return ""
	if site_id == "court" and q.key_item not in q.keys and _lead_status(q, "hook") == "done":
		q.keys.append(q.key_item)
		if _lead_status(q, "cellar") == "locked":
			_set_lead(q, "cellar", "active")
		return " [Key Received: %s]" % q.key_item
	if site_id != "court" and has_evidence(s) and _lead_status(q, "confront") != "done":
		_set_lead(q, "confront", "done")
		q.gold = int(q.gold) + 25
		if pc:
			Party.grant_xp(pc, 60)
		return " [Quest Completed: Presented %s! Earned 25 gold crowns and 60 XP.]" % q.evidence_item
	return ""

static func barter(s: Dictionary, actor: String, item_id: String) -> String:
	var q := ensure(s)
	if q.is_empty() or item_id not in SHOP_ITEMS:
		return ""
	var item: Dictionary = SHOP_ITEMS[item_id]
	var cost: int = int(item.cost)
	if int(q.gold) < cost:
		return "Not enough gold crowns (%d/%d gold)." % [int(q.gold), cost]
	q.gold = int(q.gold) - cost
	var pc: Dictionary = s.party[actor] if actor in s.party else {}
	match item_id:
		"ale":
			for member in Party.local(s).values():
				member.hp = mini(member.max_hp, member.hp + 4)
				if "Poisoned" in member.conditions:
					member.conditions.erase("Poisoned")
			return "You buy hot stew and dark ale for %d gold crowns (%d gold left). The company recovers up to 4 HP." % [cost, int(q.gold)]
		"draught":
			if pc:
				pc.inventory.append("Healing draught")
			return "You buy a Healing draught for %d gold crowns (%d gold left)." % [cost, int(q.gold)]
		"oil":
			if pc:
				pc.inventory.append(Party.OIL)
			return "You buy Whetstone oil for %d gold crowns (%d gold left)." % [cost, int(q.gold)]
		"antitoxin":
			if pc:
				pc.inventory.append(Party.ANTITOXIN)
			return "You buy Antitoxin for %d gold crowns (%d gold left)." % [cost, int(q.gold)]
		"rumor":
			if q.key_item not in q.keys:
				q.keys.append(q.key_item)
				if _lead_status(q, "cellar") == "locked":
					_set_lead(q, "cellar", "active")
				return "A round of ale loosens tongues (%d gold left). A dockhand slips you the %s and nods toward the Cellar Trapdoor." % [int(q.gold), q.key_item]
			return "A round of ale loosens tongues (%d gold left). Patrons mutter that the real trail leads out past the tavern door toward the Crossroads." % int(q.gold)
	return ""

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
		parts.append("Keys held: " + ", ".join(q.keys))
	if q.evidence.size() > 0:
		parts.append("Evidence held: " + ", ".join(q.evidence))
	parts.append("Gold: %d crowns" % int(q.gold))
	return " | ".join(parts)

static func public_view(s: Dictionary) -> Dictionary:
	var q := ensure(s)
	if q.is_empty():
		return {}
	return q.duplicate(true)
