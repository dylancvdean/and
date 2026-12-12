extends RefCounted

# From a particular job, through a place to make a living, to an unexplained
# sight. Editing a premise never changes the original template or its cast.
const TEMPLATES = [
	{
		"title":"The Fourth Shadow",
		"biome":"grove",
		"premise":"Three archmages built an observatory deep in the wilds. A century after their deaths, their shadows still climb the tower at dusk. Last night a fourth shadow joined them. A young astronomer offers you a bag of silver to find out whose it is before the next sunset."
	},
	{
		"title":"The Price of Ash",
		"biome":"ember",
		"premise":"The first caravans in a generation have crossed the ash fields. At the foot of a sleeping giant, a cup of water costs a copper. A reliable map costs a horse. Tonight three rival expeditions will be buying discoveries, and one is already paying people to keep quiet."
	},
	{
		"title":"Summer Above the Snow",
		"biome":"frost",
		"premise":"High in the frozen mountains, peach trees lean over a castle wall. A gardener in shirtsleeves offers you a ripe peach through the bars."
	}
]

const SLOTS = ["court","quay","archive","fen"]
const BIOMES = ["grove","ember","frost"]
const FIELDS = {"name":48,"npc":32,"role":40,"goal":200,"description":500}
const RESERVED = ["rowan","lark","tess","orin","dm","gm","player","table","keeper","system","narrator"]
const UNTITLED = {"grove":"Beyond the Trees","ember":"The Long Road","frost":"At the Snow Line"}
const SPARKS = {
	"grove":"The path forks under the trees. Fresh footprints lead both ways.",
	"ember":"A thin column of smoke rises from the far side of a red ridge.",
	"frost":"Every window on the pass lights up at once."
}

# Authored casts keep the three unedited adventures coherent without inference.
# Each row is a place, a resident, their trade, their goal and a public detail.
const CASTS = {
	"grove":[
		["Fern Steps","Cora Linn","Astronomer","I want to know if the fourth shadow belongs to my missing teacher.","Cora counts out the silver on a mossy step. Sunlight catches a thread of black glass in her palm."],
		["Sundial Clearing","Orris","Groundskeeper","I want to keep the clearing open to the villagers, even at dusk.","Three narrow shadows cross the stone dial. A fourth mark has been scratched into its rim."],
		["The Brass Dome","Veya March","Lens grinder","I want a look through the great lens before anyone moves it.","The telescope points down through a gap in the floor. Someone has polished a single brass handle."],
		["Moth Hollow","Nim","Charcoal burner","I want to learn who keeps buying charcoal with coins a century out of date.","On a pale cliff, someone has drawn the tower in charcoal. A tiny figure leans from its highest window."]
	],
	"ember":[
		["Last Mile Camp","Kest","Caravan cook","I want to buy a safe way home for my crew.","A trader counts out coppers for water. Beside her, a pack animal shakes grey ash from its ears."],
		["Red Canvas Market","Mina Rusk","Broker","I want first refusal on any account of the western road.","Buyers sit beneath three different banners. A fourth table holds a purse and a blank sheet of paper."],
		["The Weigh House","Pavo Sen","Assayer","I want to know why two samples from the same pit weigh so differently.","A scale tips under a pinch of black dust. Offers for news are chalked on a board behind it."],
		["Saltglass Ridge","Indra Holt","Scout","I want a witness who can put a price on what lies below.","A wheel track runs straight across a sheet of brittle glass. Orange light moves underneath."]
	],
	"frost":[
		["Orchard Wall","Evi Moss","Gardener","I want to grow a peach tree outside these walls.","A drop of peach juice freezes before it hits the snow. Behind the bars a bee settles on Evi's sleeve."],
		["The Warm Stair","Torren","Stonemason","I want to trace the warmth beneath these steps.","Steam curls between the stones. A line of wet boot prints climbs toward a pair of open doors."],
		["Winter Kitchen","Amal","Preserver","I want to taste the first fruit of every season.","Hundreds of jars glow on the shelves. Their labels give the same month in different years."],
		["The High Boughs","Suri Vale","Beekeeper","I want to follow the bees when they leave the mountain.","Beyond the last orchard row, a trail of gold pollen crosses the white pass."]
	]
}
const NEIGHBORS = [
	["Approach","Ari","Guide","I want to learn what brought you here.","Someone has stopped here to watch the way ahead."],
	["Crossroads","Kit","Local trader","I want to hear what has changed since yesterday.","Two paths meet here. A small group is comparing notes."],
	["Meeting Room","Devi","Recorder","I want to keep a record of what people actually saw.","Papers cover a long table. One seat has been pulled out."],
	["Far Edge","Ren","Lookout","I want to know what lies beyond the last marker.","A lone figure studies a trail of fresh marks."]
]

static func _text(value, limit: int, multiline := false) -> bool:
	if not value is String or value.is_empty() or value.length() > limit or value.strip_edges() != value:
		return false
	for c in value:
		if c.unicode_at(0) < 32 and not (multiline and c == "\n"):
			return false
	return "<|" not in value and "|>" not in value

static func _sites_ok(sites, ids: Array) -> bool:
	if not sites is Dictionary or sites.size() != ids.size():
		return false
	var places := []
	var people := RESERVED.duplicate()
	for key in ids:
		var entry = sites.get(key)
		if not entry is Dictionary or entry.size() != FIELDS.size():
			return false
		for field in FIELDS:
			if not _text(entry.get(field),FIELDS[field]):
				return false
		var name: String = entry.name.to_lower()
		var npc: String = entry.npc.to_lower()
		if name in places or npc in people or ":" in npc or npc.begins_with("/"):
			return false
		places.append(name)
		people.append(npc)
	return true

static func valid(story) -> bool:
	return story is Dictionary and story.size() == 4 and story.get("biome") in BIOMES \
		and _text(story.get("title"),64) and _text(story.get("premise"),1200,true) \
		and _sites_ok(story.get("sites"),SLOTS)

static func _clean_completion(raw) -> String:
	if not raw is String:
		return ""
	var line: String = raw.get_slice("\n",0).strip_edges()
	if not _text(line,1200) or line.begins_with("{") or line.begins_with("```"):
		return ""
	if line.get_slice(":",0).to_lower() in ["dm notes","system","assistant","player","table","dm","gm"]:
		return ""
	# Raw token budgets may clip the final sentence.
	var end := maxi(line.rfind("."),maxi(line.rfind("!"),line.rfind("?")))
	if end >= 40 and end < line.length()-1 and line.length() - end > 2:
		line = line.left(end+1)
	return line

static func draft(title: String, premise: String, models) -> String:
	title = title.strip_edges()
	premise = premise.strip_edges()
	if not models or (title and not _text(title,64)) or (premise and not _text(premise,1200,true)):
		return ""
	var notes := "DM notes: Session zero of an original D&D 5e tabletop campaign. First-level adventurers. A short opening paragraph with a concrete place, someone who wants something and room for the players to choose."
	if title:
		notes += "\nWorking title: " + title
	var question := "Where does our adventure begin, and what do we notice first?"
	if premise:
		question = "The campaign pitch was %s. Where exactly do we start and what is the first thing we see?" % JSON.stringify(premise)
		if premise.length() < 780 and premise.right(1) in [".","!","?"]:
			var opening := premise.replace("\n"," ")
			var continuation := _clean_completion(await models.generate(false,notes + "\n\nPlayer: " + question + "\nDM: " + opening))
			if continuation and continuation != opening:
				var expanded := opening + " " + continuation
				if expanded.length() <= 1200:
					return expanded
	return _clean_completion(await models.generate(false,notes + "\n\nPlayer: " + question + "\nDM:"))

static func _authored(title: String, premise: String, biome: String) -> Dictionary:
	var rows: Array = NEIGHBORS
	for template in TEMPLATES:
		if template.premise == premise:
			rows = CASTS[template.biome]
	var sites := {}
	for i in SLOTS.size():
		var row: Array = rows[i]
		var place: String = row[0]
		if rows == NEIGHBORS and i == 0:
			place = title.left(36).strip_edges() + " Approach"
		sites[SLOTS[i]] = {"name":place,"npc":row[1],"role":row[2],"goal":row[3],"description":row[4]}
	return {"title":title,"premise":premise,"biome":biome,"sites":sites}

static func _generate_sites(story: Dictionary, models) -> Dictionary:
	var facts := "Campaign: %s\nSetting: %s\nPlayer-approved premise: %s" % [story.title,story.biome,story.premise]
	var pitch := _clean_completion(await models.generate(false,"""DM notes: D&D 5e tabletop campaign. Four nearby places, four people with different hopes. Keep every path open.
%s

Player: Who lives near our starting point and where could we go from there?
DM:""" % facts))
	if pitch:
		facts += "\nOptional inspiration from the DM: " + pitch
	var sites := {}
	# Keep each response below the shared endpoint's output budget.
	for pair in [["court","quay"],["archive","fen"]]:
		var task := "A is the opening spot. B is the nearby crossroads."
		if "archive" in pair:
			task = "A is an interior. B is an outdoor destination. Both branch from the crossroads. Existing locations and residents must be distinct: " + JSON.stringify(sites.values())
		var request := """Turn the edited premise into two original public locations for free exploration. The premise takes priority over inspiration. %s
Return exactly two top-level JSON keys: A and B. Each value is an object with these five short strings:
name (place), npc (unique personal name, never Rowan, Lark, Tess or Orin), role (occupation), goal (one sentence starting with I), description (one vivid visible detail).
Use under 12 words per field. Preserve player choice and keep secrets out.
%s""" % [task,facts]
		for attempt in 2:
			var result = await models.structured(request)
			for i in 2:
				var key: String = pair[i]
				if sites.has(key):
					continue
				var entry = result.get(["A","B"][i])
				var candidate := sites.duplicate()
				candidate[key] = entry
				if _sites_ok(candidate,candidate.keys()):
					sites = candidate
			if sites.has_all(pair):
				break
			# Repair a single bad location without overwriting a valid neighbor.
			if pair[0] in sites or pair[1] in sites:
				var missing: String = pair[0] if not sites.has(pair[0]) else pair[1]
				var repair = await models.structured("""One additional location for this D&D campaign. Give it a new place name and a new resident with a distinct full name.
Return a single flat JSON object with exactly five string keys: name, npc, role, goal, description. One short phrase per key. No nested values.
Existing places and people: %s
%s""" % [JSON.stringify(sites.values()),facts])
				var fixed := sites.duplicate()
				fixed[missing] = repair
				if _sites_ok(fixed,fixed.keys()):
					sites = fixed
				break
			request += "\nInvalid pair. Use two distinct new full names and place names. No extra keys."
	# Keep all valid model choices. Fill gaps from the matching authored cast.
	for key in SLOTS:
		if key in sites:
			continue
		var entry: Dictionary = story.sites[key].duplicate()
		for suffix in range(2,6):
			if sites.values().any(func(other): return other.name.to_lower() == entry.name.to_lower()):
				entry.name = story.sites[key].name.left(44) + " " + str(suffix)
			if sites.values().any(func(other): return other.npc.to_lower() == entry.npc.to_lower()):
				entry.npc = story.sites[key].npc.left(28) + " " + str(suffix)
		sites[key] = entry
	return sites if _sites_ok(sites,SLOTS) else {}

static func create(title: String, premise: String, biome: String, models) -> Dictionary:
	title = title.strip_edges()
	premise = premise.strip_edges()
	if biome not in BIOMES:
		return {}
	if title.is_empty():
		title = UNTITLED[biome]
	if not _text(title,64):
		return {}
	if premise.is_empty():
		premise = await draft(title,"",models)
		if premise.is_empty():
			premise = SPARKS[biome]
	if not _text(premise,1200,true):
		return {}
	var story := _authored(title,premise,biome)
	if models:
		var proposed := await _generate_sites(story,models)
		if proposed:
			story.sites = proposed
	return story if valid(story) else {}
