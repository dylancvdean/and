extends RefCounted

# From a particular job, through a place to make a living, to an unexplained
# sight. Editing a premise never changes the original template or its cast.
const TEMPLATES = [
	{
		"title":"Barrow of the Drowned King",
		"biome":"grove",
		"premise":"Autumn floods have unearthed a sunken crown-road in the Thornwood, and the dead of King Aldric's vanguard have begun walking the mire with rusted spears. At the ford, a disgraced oath-knight offers forty gold crowns—and the king's iron signet—to any company bold enough to seal the barrow before the new moon."
	},
	{
		"title":"Cinders of the Sunken Forge",
		"biome":"ember",
		"premise":"An earthquake cracked the basalt cap over Khaz-Vorn, a dwarven foundry sealed since the Dragon-Sack. Now sellsword banners, guild factors, and cultists of the Ember Maw crowd the caldera rim—each paying coin and steel for the first crew to haul a living rune-anvil out of the slag."
	},
	{
		"title":"Crown of the Frostbound Keep",
		"biome":"frost",
		"premise":"For seven winters, the iron bells of Castle Drakenfell have tolled at midnight though no living garrison holds its walls. A frostbitten rider staggers into the high pass bearing a wax-sealed writ from the vanished lord—promising lands and title to the company that breaks the siege of ice."
	}
]

const SLOTS = ["court","quay","archive","fen"]
const BIOMES = ["grove","ember","frost"]
const GOAL_LIMIT = 200
const FIELDS = {"name":48,"npc":32,"role":40,"goal":GOAL_LIMIT,"description":500}
const RESERVED = ["rowan","lark","tess","orin","dm","gm","player","table","keeper","system","narrator"]
const UNTITLED = {"grove":"The Thornwood March","ember":"The Ashfall Road","frost":"The Frostbound Pass"}
const TAVERNS = {
	"grove": {
		"name": "The Drowned Stag",
		"scene": "Rain drums against the leaded panes while peat smoke curls from the hearth. Your company shares a scarred oak table near the fire—strangers brought together by thin purses and darker rumors.",
		"arrival": "The heavy oak door bangs open. Ser Gareth Thorne steps in out of the downpour, sets a mud-streaked iron signet beside your tankards, and leans over the candle."
	},
	"ember": {
		"name": "The Slag & Tankard",
		"scene": "Cinder-dust drifts through the heavy canvas flaps where sellswords dice over iron-bitter ale and a forge-brazier roars at the center of the hall.",
		"arrival": "Torvald Ironbrow shoulders past the mercs, drops a soot-blackened rune-wedge onto your oak table with a heavy ring, and eyes your gear."
	},
	"frost": {
		"name": "The Frozen Horn",
		"scene": "Wind howls off the high pass while pine logs pop in the stone hearth. Frost coats the antlers above the taproom bar as your newly met company warms its hands around mulled cider.",
		"arrival": "A gust of snow sweeps through the doorway. Lady Freya Valen unclasps her rime-stiff cloak and lays a cracked wax-sealed writ before you."
	}
}

static func tavern_opening(story: Dictionary, party: Dictionary) -> String:
	var biome: String = story.get("biome", "grove")
	var start: Dictionary = story.sites.court
	var preset: Dictionary = TAVERNS.get(biome, TAVERNS.grove)
	var is_authored_tavern: bool = is_authored(story) and start.name == preset.name
	var roster := PackedStringArray()
	var ids := party.keys()
	ids.sort()
	for id in ids:
		var m: Dictionary = party[id]
		var bg: String = m.get("background", "")
		roster.append("%s the %s%s" % [m.name, m.role, " (%s)" % bg if bg else ""])
	var company := "Your company—%s—" % ", ".join(roster) if roster.size() > 1 else (roster[0] + " " if roster.size() == 1 else "Your company ")
	if is_authored_tavern:
		return "Chapter I · %s\n%s\n\n%slistens as %s\n\n“%s”\n\nSpeak with %s, explore the taproom, or step through the tavern doors onto the road." % [
			start.name,
			preset.scene,
			company,
			preset.arrival,
			story.premise,
			start.get("npc", "your patron")
		]
	return "Chapter I · %s\n%s\n\n%sgathers as %s (%s) steps forward.\n\n“%s”" % [
		start.name,
		start.description,
		company,
		start.get("npc", "a patron"),
		start.get("role", "guide"),
		story.premise
	]

const SPARKS = {
	"grove":"A broken boundary stone leans over the muddy track. Fresh bootprints lead toward the barrow.",
	"ember":"Black smoke coils from a collapsed mine shaft along the red ridge.",
	"frost":"A watch-fire flares twice on the crag above the pass, then gutters out."
}

# Authored casts keep the three unedited adventures coherent without inference.
# Each row is a place, a resident, their trade, their goal and a public detail.
const CASTS = {
	"grove":[
		["The Drowned Stag","Ser Gareth Thorne","Oathbreaker knight","I mean to lay King Aldric's vanguard back to rest before they reach the shire.","Rain drums against the leaded panes while peat smoke curls from the hearth. Ser Gareth sets a mud-streaked iron signet beside your tankards."],
		["The Iron Menhirs","Maren Blackwood","Gravedigger","I want the ward-stones recarved before the mire swallows the old road.","Three weathered standing stones lean in a circle. Fresh salt has been poured in a ring around the fourth."],
		["Aldric's Reliquary","Brother Halvor","Relic-keeper","I need the king's funeral ledger recovered before looters burn the vault.","Floodwater laps at the cracked sarcophagi. A bronze censer still swings gently from its chain."],
		["Gallowmire","Old Ysolde","Bog witch","I want to know who broke the iron seal on the drowned king's tomb.","Crows perch on bleached willow roots. Someone has nailed a silver crown-penny to the gibbet post."]
	],
	"ember":[
		["The Slag & Tankard","Torvald Ironbrow","Dwarven smith-lord","I will reclaim my clan's rune-anvil before the Ember Maw melts it down.","Cinder-dust drifts through the canvas flaps around a roaring forge-brazier. Torvald drops a soot-blackened rune-wedge onto your oak table."],
		["The Slag Gate","Vespera Redhand","Mercenary captain","I want first claim on the foundry vault—and no rivals at my back.","Tattered crimson banners snap over the basalt arch. A spiked iron portcullis hangs half-raised on frayed chains."],
		["Hall of Bellows","Master Corvus","Guild factor","I need proof of what still burns inside the deep furnaces.","Soot-blackened ledgers line a charred trestle table. A faint orange heartbeat pulses beneath the iron grates."],
		["The Cinder Chasm","Bram Coal-Eye","Delver","I want a living witness to what crawled up out of the lower shaft.","Wheel ruts end abruptly at a crust of cooling obsidian. Heat-shimmer rises from a jagged rift below."]
	],
	"frost":[
		["The Frozen Horn","Lady Freya Valen","Exiled castellan","I will reclaim Castle Drakenfell and learn what befell my father's garrison.","Pine logs crackle in the stone hearth while wind howls off the pass. Lady Freya lays a cracked wax-sealed writ before your company."],
		["Watchtower of Bones","Ulric Wolfscar","Huntsman","I mean to track whatever drags wolves up the cliffside at midnight.","A frozen wolf pelt hangs beside a guttering brazier. Deep claw marks score the stone lintel above the door."],
		["The Hoarfrost Hall","Scribe Aldous","Chronicler","I need the final entry from the winter watch-book before the ink shatters.","Icicles hang like spears from the rafters. A heavy iron-clasped chronicle lies frozen open on the lectern."],
		["Widow's Crag","Hilda Frost-Tongue","Seeress","I want to silence the midnight bell before it wakes the glacier.","A lone iron bell-frame creaks in the gale. Pale runes glow faintly beneath the wind-scoured snow."]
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
	if not sites is Dictionary or sites.size() < ids.size():
		return false
	for key in ids:
		if key not in sites:
			return false
	var all_keys := []
	all_keys.append_array(ids)
	for key in sites.keys():
		if key not in ids:
			if not str(key).begins_with("dyn_"):
				return false
			all_keys.append(key)
	var places := []
	var people := RESERVED.duplicate()
	for key in all_keys:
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
	var notes := "DM Notebook (gritty classic D&D 5e fantasy — iron, mud, candlelight, concrete stakes). Session one for first-level adventurers: write one tight opening paragraph with a tangible tavern or gathering place, a patron who needs something urgent, and room for the players to choose."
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

static func is_authored(story: Dictionary) -> bool:
	for template in TEMPLATES:
		if story.get("biome") == template.biome and story.get("premise") == template.premise and story.get("title") == template.title:
			return true
	return false

static func _authored(title: String, premise: String, biome: String) -> Dictionary:
	var rows: Array = CASTS[biome] if is_authored({"title":title,"premise":premise,"biome":biome}) else NEIGHBORS
	var sites := {}
	for i in SLOTS.size():
		var row: Array = rows[i]
		var place: String = row[0]
		if rows == NEIGHBORS and i == 0:
			place = title.left(36).strip_edges() + " Approach"
		sites[SLOTS[i]] = {"name":place,"npc":row[1],"role":row[2],"goal":row[3],"description":row[4]}
	return {"title":title,"premise":premise,"biome":biome,"sites":sites}

static func _desc_words(text: String) -> PackedStringArray:
	var rx := RegEx.new()
	rx.compile("[a-z]+")
	var out := PackedStringArray()
	for m in rx.search_all(text.to_lower()):
		out.append(m.get_string())
	return out

static func _description_quality_ok(desc: String, existing: Dictionary) -> bool:
	var words := _desc_words(desc)
	if words.size() < 2:
		return false
	# Reject immediate stem/word stutters like "A leaning sign leans over..."
	for i in words.size():
		if words[i].length() < 4:
			continue
		var stem := words[i].left(4)
		for j in range(i + 1, mini(words.size(), i + 4)):
			if words[j].length() >= 4 and words[j].left(4) == stem:
				return false
	# Reject duplicated 4-word opening phrases across real multi-word site descriptions.
	if words.size() >= 5:
		var opener := "%s %s %s %s" % [words[0], words[1], words[2], words[3]]
		for other in existing.values():
			var ow := _desc_words(str(other.get("description", "")))
			if ow.size() >= 5 and "%s %s %s %s" % [ow[0], ow[1], ow[2], ow[3]] == opener:
				return false
	return true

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
		var task := "A is the indoor starting tavern, inn, or gathering hall where the party meets their patron. B is the nearby outdoor road or crossroads."
		if not is_authored(story):
			task = "A is the starting point in the premise. B is a nearby destination. Choose settings consistent with the premise."
		if "archive" in pair:
			task = "A is an interior if appropriate. B is a different destination. Both branch from the second location. Existing locations and residents must be distinct: " + JSON.stringify(sites.values())
		var request := """Turn the edited premise into two original public locations for free exploration. The premise takes priority over inspiration. %s
Return exactly two top-level JSON keys: A and B. Each value is an object with these five short strings:
name (place), npc (unique personal name, never Rowan, Lark, Tess or Orin), role (occupation), goal (one sentence starting with I), description (one vivid visible detail).
Use under 12 words per field. Preserve player choice and keep secrets out.
%s""" % [task,facts]
		for attempt in 3:
			var result = await models.structured(request)
			for i in 2:
				var key: String = pair[i]
				if sites.has(key):
					continue
				var entry = result.get(["A","B"][i])
				var candidate := sites.duplicate()
				candidate[key] = entry
				if _sites_ok(candidate,candidate.keys()) and _description_quality_ok(str(entry.get("description", "")), sites):
					sites = candidate
			if sites.has_all(pair):
				break
			# Repair a single bad location without overwriting a valid neighbor.
			if pair[0] in sites or pair[1] in sites:
				var missing: String = pair[0] if not sites.has(pair[0]) else pair[1]
				for rep in 2:
					var repair = await models.structured("""One additional location for this D&D campaign. Give it a new place name, a distinct resident name, and a fresh vivid description (no repeated words or shared opening phrases with existing sites).
Return a single flat JSON object with exactly five string keys: name, npc, role, goal, description. One short phrase per key. No nested values.
Existing places and people: %s
%s""" % [JSON.stringify(sites.values()),facts])
					var fixed := sites.duplicate()
					fixed[missing] = repair
					if _sites_ok(fixed,fixed.keys()) and _description_quality_ok(str(repair.get("description", "")), sites):
						sites = fixed
						break
				if sites.has_all(pair):
					break
			request += "\nInvalid or repetitive pair. Use two distinct new full names, place names, and fresh non-repetitive descriptions. No extra keys."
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
