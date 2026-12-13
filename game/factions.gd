extends RefCounted

# Lightweight factions: each has a public name, a goal, a standing toward the
# company, a power rating, an agenda clock advanced by the offscreen scheduler,
# its home sites and its resident members. Only the host shifts standing.

const IDS = ["folk","guild","rival","threat"]
const LIMIT = 5
const HOSTILE = -3
const ALLIED = 3
const AGENDA = 4
const RIVALS = {"guild":["rival"],"rival":["guild"],"folk":[],"threat":[]}
const THREATS = {"grove":"The Drowned Vanguard","ember":"The Ember Maw","frost":"The Frostbound Dead"}
const THREAT_GOALS = {
	"grove":"Drag the living into the barrow mire.",
	"ember":"Wake the slag-fires beneath the caldera.",
	"frost":"Bury the pass under ice and silence."
}
# Lantern Reach core residents and their home sites.
const HOMES = {"keeper":"court","pilot":"quay","archivist":"archive","tender":"fen"}

static func _home(id: String) -> String:
	return HOMES.get(id, id)

static func create(s: Dictionary) -> Dictionary:
	var out := {}
	if s.has("story"):
		var sites: Dictionary = s.story.sites
		var biome: String = str(s.story.get("biome","grove"))
		out.folk = {"name":"Folk of %s" % sites.court.name, "goal":str(sites.court.goal),
			"members":["keeper","pilot"], "sites":["court","quay"]}
		out.guild = {"name":"%s's circle" % sites.archive.npc, "goal":str(sites.archive.goal),
			"members":["archivist"], "sites":["archive"]}
		out.rival = {"name":"%s's band" % sites.fen.npc, "goal":str(sites.fen.goal),
			"members":["tender"], "sites":["fen"]}
		out.threat = {"name":THREATS.get(biome, THREATS.grove), "goal":THREAT_GOALS.get(biome, THREAT_GOALS.grove),
			"members":[], "sites":[]}
	else:
		var region: Dictionary = s.world.region
		out.folk = {"name":"Ferry folk", "goal":"See families and trade cross the water safely.",
			"members":["keeper"], "sites":["court"]}
		out.guild = {"name":str(region.guild).replace("\n"," ").strip_edges(), "goal":"Keep the ferry channel open for every crew.",
			"members":["pilot","tender"], "sites":["quay","fen"]}
		out.rival = {"name":str(region.rival).replace("\n"," ").strip_edges(), "goal":"Win exclusive access to the safe channel.",
			"members":["archivist"], "sites":["archive"]}
		out.threat = {"name":"Mist-born", "goal":"Drown the valley roads in mist.", "members":[], "sites":[]}
	for id in out:
		out[id].merge({"standing":-LIMIT if id == "threat" else 0, "power":3 if id != "threat" else 4, "progress":0}, true)
	return out

static func ensure(s: Dictionary) -> void:
	if not s.get("factions") is Dictionary:
		s.factions = create(s)
	# Dynamic residents join the faction that holds the site they branch from.
	if s.has("story") and s.get("world") is Dictionary:
		var links: Dictionary = s.world.get("dynamic_links", {})
		var pending: Array = s.story.sites.keys().filter(func(k): return str(k).begins_with("dyn_"))
		var guard := pending.size() + 1
		while not pending.is_empty() and guard > 0:
			guard -= 1
			for id in pending.duplicate():
				if not of_site(s, id).is_empty():
					pending.erase(id)
					continue
				var parent: Array = links.get(id, [])
				var owner := of_site(s, str(parent[0])) if parent else "folk"
				if owner.is_empty():
					continue
				join(s, owner, id)
				pending.erase(id)

static func join(s: Dictionary, faction: String, site: String) -> void:
	if faction not in s.factions or faction == "threat":
		return
	var f: Dictionary = s.factions[faction]
	if site not in f.sites:
		f.sites.append(site)
	if site in s.get("residents", {}) and site not in f.members:
		f.members.append(site)

static func of_site(s: Dictionary, site: String) -> String:
	for id in IDS:
		if id in s.get("factions", {}) and site in s.factions[id].sites:
			return id
	return ""

static func of_resident(s: Dictionary, resident: String) -> String:
	for id in IDS:
		if id in s.get("factions", {}) and resident in s.factions[id].members:
			return id
	return ""

static func stance(standing: int) -> String:
	if standing <= HOSTILE:
		return "hostile"
	if standing < 0:
		return "wary"
	if standing >= ALLIED:
		return "allied"
	if standing > 0:
		return "cordial"
	return "neutral"

# Returns the stance label after the change, or "" when nothing changed.
static func shift(s: Dictionary, faction: String, delta: int) -> Dictionary:
	if faction not in s.get("factions", {}) or faction == "threat" or delta == 0:
		return {}
	var f: Dictionary = s.factions[faction]
	var before := int(f.standing)
	f.standing = clampi(before + delta, -LIMIT, LIMIT)
	return {"faction":faction, "from":stance(before), "to":stance(int(f.standing)), "standing":int(f.standing)}

# Personal rapport is nudged one step by a hostile or allied faction.
static func attitude(s: Dictionary, resident: String) -> int:
	var id := of_resident(s, resident)
	if id.is_empty():
		return 0
	var standing := int(s.factions[id].standing)
	return -1 if standing <= HOSTILE else (1 if standing >= ALLIED else 0)

static func describe(s: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for id in IDS:
		if id == "threat" or id not in s.get("factions", {}):
			continue
		var f: Dictionary = s.factions[id]
		if int(f.standing) != 0:
			out.append("%s %s (%+d)" % [f.name, stance(int(f.standing)), int(f.standing)])
	return out

static func public_view(s: Dictionary) -> Array:
	var out := []
	for id in IDS:
		if id in s.get("factions", {}):
			var f: Dictionary = s.factions[id]
			out.append({"id":id, "name":f.name, "goal":f.goal, "standing":int(f.standing), "stance":stance(int(f.standing))})
	return out

static func _line(value, limit: int) -> bool:
	return value is String and not value.is_empty() and value.length() <= limit and value == value.strip_edges() and "\n" not in value

static func _int(value, lo: int, hi: int) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and value == int(value) and value >= lo and value <= hi

static func valid(s: Dictionary) -> bool:
	var all = s.get("factions")
	if not all is Dictionary or all.size() != IDS.size():
		return false
	var seen_sites := {}
	var seen_members := {}
	for id in IDS:
		var f = all.get(id)
		if not f is Dictionary or f.size() != 7:
			return false
		if not _line(f.get("name"), 64) or not _line(f.get("goal"), 200):
			return false
		if not _int(f.get("standing"), -LIMIT, LIMIT) or not _int(f.get("power"), 1, 5) or not _int(f.get("progress"), 0, AGENDA - 1):
			return false
		if id == "threat" and int(f.standing) != -LIMIT:
			return false
		if not f.get("sites") is Array or not f.get("members") is Array:
			return false
		for site in f.sites:
			if not site is String or site in seen_sites:
				return false
			if s.has("story") and site not in s.story.sites:
				return false
			seen_sites[site] = true
		for member in f.members:
			if not member is String or member in seen_members or member not in s.get("residents", {}):
				return false
			seen_members[member] = true
	return true
