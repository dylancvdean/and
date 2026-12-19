extends RefCounted

# Shared world ledger. Every durable consequence is one append-only fact with
# actors, place, faction, item, cause and turn. Engine outcomes are recorded
# directly; model proposals are recorded only after `check` validates them
# against existing facts. Residents, quests, factions, the director and the
# offscreen scheduler all read these facts, so one event reaches every system.

const Factions = preload("res://game/factions.gd")
const Quests = preload("res://game/quests.gd")
const Reach = preload("res://game/reach.gd")
const Companions = preload("res://game/companions.gd")
const People = preload("res://game/people.gd")

const VERSION = 2
const MAX_FACTS = 400
const BUDGET = 3
const SPREAD = 3
const COMBAT = ["combat_kill","combat_down","combat_fallen","ledge_shove","fall_death","foe_fled","retreat","aid"]
const FORMATION = ["separated","regrouped","formation"]
const KINDS = ["visit","explore","victory","quest","discovery","standing","agenda","mark","rapport","amends","killed","harmed","aided","succession","recruited"] + COMBAT + FORMATION
const PROPOSALS = ["killed","harmed","aided"]
const RUMORS = ["killed","harmed","aided","victory","amends","standing","succession","recruited"] + COMBAT
const NOTABLE = RUMORS + ["discovery","quest"] + FORMATION
const SOURCES = ["engine","model","world","migration"]
const PRESSURES = {"unrest":"silence","aid":"shelter","watch":"lanterns"}
const CORE = ["court","quay","archive","fen"]
const TOPOLOGY = {"court":["quay"],"quay":["court","archive","fen"],"archive":["quay"],"fen":["quay"]}
const FIELDS = ["id","turn","kind","actors","target","site","faction","item","cause","text","source","public","heard","told"]
const LETHAL = ["kill","slay","slew","murder","execut","behead","assassinat","strangl","slaughter"]
const HARM = ["attack","strike","punch","hit","stab","beat","rob","threaten","shove","assault","burn","kick","wound","mug"]
const HELP = ["heal","help","aid","rescue","bandag","protect","tend","defend","save","assist"]
# A dead resident's post is taken up by the first free name.
const SUCCESSORS = ["Bram Tolle","Wren Ashby","Corin Vey","Hale Marsh","Isla Fenn","Dace Rook","Mira Coll","Pell Garrow"]
const PRONOUNS = ["him","her","them"]
const ACTION_PREFIXES = ["i","we","do","please","just","now","again","very","quite","rather","really","actually","still"]
const SPEECH_VERBS = ["ask","say","tell","wonder","shout","yell","reply","answer","explain"]
const COORDINATORS = ["and","but","then"]
const SUBORDINATORS = ["if","unless","until","when","whichever"]
const PUNCTUATION = [",",".","!","?",";",":"]
const ADVERB_PARTICLES = ["again","once","twice","thrice","now","first","next","away","back","later","here","there"]
const ADVERB_MODIFIERS = ["right","straight","very","quite","rather","too","almost","just"]
const NOUNS_ENDING_IN_LY = ["ally","assembly","belly","bully","family","fly","reply","supply"]
const OBJECT_BOUNDARIES = ["with","using","at","in","on","to","for","from","across","into","onto","along",
	"beside","near","by","behind","before","after","while","without","who","that","which","whose",
	"of","around","against","under","over","past","through","opposite","alongside","outside","inside","because","instead"]
static var _pending := PackedStringArray()

const DEATH = ["dead","death","died","slain","grave","corpse","body","buried","killed","murdered","late","mourn","remains","memory","ghost"]

static func ensure(s: Dictionary) -> void:
	Factions.ensure(s)
	if not s.get("chronicle") is Dictionary:
		s.chronicle = {"version":VERSION, "next":0, "facts":[], "fates":{}, "agenda":{}, "pressure":{}}
		_seed(s)
		take_notes(s)
	for site in sites(s):
		if site not in s.chronicle.agenda:
			s.chronicle.agenda[site] = int(s.turn) + interval(s, site)

static func _former_person(s: Dictionary, names: Dictionary, post: String, name: String) -> String:
	if name not in names[post]:
		var current: Dictionary = s.residents[s.posts[post]]
		var prior := current.duplicate()
		prior.merge({"name":name,"contacts":{},"bonds":{}},true)
		names[post][name] = People.add(s,post,prior)
	return names[post][name]

static func _link_legacy_recruit(s: Dictionary, member: Dictionary, person: String) -> void:
	member.person_id = person
	s.residents[person].appearance = member.appearance
	if member.voice in People.VOICES:
		s.residents[person].voice = member.voice

static func migrate_people(s: Dictionary) -> bool:
	if not s.has("chronicle"):
		return true
	var c = s.chronicle
	if not c is Dictionary or c.get("version") != 1 or not c.get("fates") is Dictionary or not c.get("facts") is Array:
		return false
	var names := {}
	var earliest: Dictionary = s.posts.duplicate()
	for post in s.posts:
		names[post] = {s.residents[s.posts[post]].name:s.posts[post]}
	var fates := {}
	for post in c.fates:
		if post not in names or not c.fates[post] is Array or c.fates[post].is_empty():
			return false
		var first := true
		for name in c.fates[post]:
			if not Reach.text_ok(name,48):
				return false
			var person := _former_person(s,names,post,name)
			fates[person] = true
			if first:
				earliest[post] = person
				first = false
	for fact in c.facts:
		if not fact is Dictionary or not fact.get("text") is String or not fact.get("target") is String or not fact.get("actors") is Array:
			return false
		var post: String = fact.target
		if post.is_empty():
			continue
		if post not in names:
			return false
		if fact.kind == "recruited":
			for actor in fact.actors:
				var member: Dictionary = s.party.get(actor,{})
				if not member.is_empty() and fact.text.begins_with(member.name + " leaves the post of "):
					var person := _former_person(s,names,post,member.name)
					if person not in fates and person != s.posts[post]:
						_link_legacy_recruit(s,member,person)
		elif fact.kind == "succession":
			var separator: int = fact.text.find(" has taken up ")
			var end: int = fact.text.rfind("'s post as ")
			if separator >= 0 and end > separator + 14:
				_former_person(s,names,post,fact.text.left(separator))
				var former_name: String = fact.text.substr(separator + 14,end - separator - 14)
				var former := _former_person(s,names,post,former_name)
				if former not in fates and former != s.posts[post]:
					var bio_prefix := "Once %s at %s. " % [s.residents[former].role.to_lower(),site_name(s,People.site_of(post))]
					for member in s.party.values():
						if member.name == former_name and not member.has("person_id") and str(member.get("bio","")).begins_with(bio_prefix):
							_link_legacy_recruit(s,member,former)
	var occupants: Dictionary = s.posts.duplicate()
	for i in range(c.facts.size()-1,-1,-1):
		var fact: Dictionary = c.facts[i]
		var post: String = fact.target
		if post:
			var target: String = occupants[post]
			var predecessor := ""
			for name in names[post]:
				var prefix: String = name + " has taken up " if fact.kind == "succession" else name + " leaves the post of "
				if fact.kind in ["succession","recruited"] and fact.text.begins_with(prefix):
					target = names[post][name]
				elif fact.kind in PROPOSALS and (" " + name + " at ") in fact.text:
					target = names[post][name]
				if fact.kind == "succession" and (" has taken up " + name + "'s post as ") in fact.text:
					predecessor = names[post][name]
			fact.target = target
			occupants[post] = target
			if predecessor:
				earliest[post] = predecessor
				occupants[post] = predecessor
		if fact.has("residents"):
			if not fact.residents is Array or fact.residents.any(func(id): return id not in occupants):
				return false
			fact.residents = fact.residents.map(func(id):
				return fact.target if fact.kind == "succession" and id == post else occupants[id])
	for faction in s.get("factions",{}).values():
		if not faction is Dictionary or not faction.get("members") is Array:
			return false
		faction.members = faction.members.map(func(post): return earliest.get(post,post))
	c.fates = fates
	c.version = VERSION
	return true

# Older saves become facts so later consumers see a consistent past.
static func _seed(s: Dictionary) -> void:
	var w: Dictionary = s.world
	for id in w.places:
		var place: Dictionary = w.places[id]
		record(s, "visit", {"site":id, "turn":0, "source":"migration", "text":"The company has been to %s." % site_name(s, id)})
		if place.explored:
			record(s, "explore", {"site":id, "turn":0, "source":"migration", "text":"The company has searched %s." % site_name(s, id)})
		var cleared: bool = s.cleared if id == w.id else place.get("away", {}).get("cleared", false)
		if cleared:
			record(s, "victory", {"site":id, "turn":0, "source":"migration", "text":"The company broke the threat at %s." % site_name(s, id)})
	for lead in s.get("quests", {}).get("leads", []):
		if lead.status == "done":
			record(s, "quest", {"site":str(lead.get("site","court")) if str(lead.get("site","court")) in sites(s) else "court",
				"turn":0, "item":str(lead.id).left(48), "source":"migration", "text":"Lead resolved: %s." % str(lead.title).left(120)})

static func sites(s: Dictionary) -> Array:
	return s.story.sites.keys() if s.has("story") else CORE.duplicate()

static func site_name(s: Dictionary, id: String) -> String:
	if s.has("story") and id in s.story.sites:
		return str(s.story.sites[id].name)
	if id == "court":
		return str(s.world.court_name)
	return str(s.world.region.get(id, id))

static func neighbors(s: Dictionary, id: String) -> Array:
	var out: Array = TOPOLOGY.get(id, []).duplicate()
	for other in s.world.get("dynamic_links", {}).get(id, []):
		if other not in out:
			out.append(other)
	return out

static func distance(s: Dictionary, from: String, to: String) -> int:
	if from == to:
		return 0
	var seen := {from:0}
	var queue := [from]
	while queue:
		var here: String = queue.pop_front()
		for next in neighbors(s, here):
			if next in seen:
				continue
			seen[next] = seen[here] + 1
			if next == to:
				return seen[next]
			queue.append(next)
	return 8

# Sites near the company are simulated often; distant ones rarely. The number
# of sites per turn is capped by BUDGET, so any map size costs the same.
static func interval(s: Dictionary, id: String) -> int:
	return 2 + 3 * mini(distance(s, str(s.world.id), id), 6)

static func home(s: Dictionary, resident: String) -> String:
	return People.home(s,resident)

static func resident_name(s: Dictionary, resident: String) -> String:
	return str(s.residents[resident].name) if resident in s.get("residents", {}) else resident

static func alive(s: Dictionary, resident: String) -> bool:
	return resident in s.get("residents",{}) and resident not in s.get("chronicle",{}).get("fates",{})

static func dead_names(s: Dictionary) -> Array:
	var out := []
	for id in s.get("chronicle",{}).get("fates",{}):
		out.append(resident_name(s,id))
	return out

static func present(s: Dictionary, site := "") -> Array:
	if site.is_empty():
		site = s.world.id
	var out := []
	var id := People.current(s,site)
	if People.on_duty(s,id):
		out.append(id)
	return out

static func _names(s: Dictionary, actors: Array) -> String:
	var out := PackedStringArray()
	for key in actors:
		out.append(str(s.party[key].name) if key in s.party else str(key))
	return ", ".join(out) if out else "Someone"

static func record(s: Dictionary, kind: String, fields := {}) -> Dictionary:
	if not s.get("chronicle") is Dictionary:
		return {}
	var c: Dictionary = s.chronicle
	var site: String = str(fields.get("site", s.world.id))
	var witnesses: Array = s.party.keys().filter(func(id): return s.party[id].get("site",s.world.id) == site)
	var fact := {"id":int(c.next), "turn":int(fields.get("turn", s.turn)), "kind":kind, "actors":[], "target":"",
		"site":site, "faction":"", "item":"", "cause":-1, "text":"", "source":"engine", "public":kind != "agenda", "heard":[site], "told":[],
		"witnesses":witnesses,"residents":present(s,site)}
	for key in fields:
		if key in fact and key not in ["id","heard","told"]:
			fact[key] = fields[key]
	fact.text = str(fact.text).replace("\n", " ").strip_edges().left(240).strip_edges()
	fact.item = str(fact.item).left(48)
	if not _fact_ok(s, fact):
		return {}
	c.next = int(c.next) + 1
	c.facts.append(fact)
	if c.facts.size() > MAX_FACTS:
		c.facts = c.facts.slice(c.facts.size() - MAX_FACTS)
	_apply(s, fact)
	return fact

static func _shift(s: Dictionary, faction: String, delta: int, cause: Dictionary) -> String:
	var change := Factions.shift(s, faction, delta)
	if change.is_empty() or change.from == change.to:
		return ""
	var text := "%s now regard the company as %s." % [s.factions[faction].name, change.to]
	record(s, "standing", {"site":cause.site, "faction":faction, "cause":cause.id, "actors":cause.actors, "text":text})
	return text

static func _bond(s: Dictionary, resident: String, actors: Array, delta: int) -> void:
	if resident not in s.get("residents", {}):
		return
	var scores: Dictionary = s.residents[resident].bonds
	for key in actors:
		if key in s.party:
			scores[key] = clampi(int(scores.get(key, 0)) + delta, -3, 3)

# Deterministic consequences. Returned notes are public Table text.
static func _apply(s: Dictionary, fact: Dictionary) -> void:
	var notes := PackedStringArray()
	var faction: String = fact.faction
	var body: Dictionary = s.get("bodies",{}).get(fact.target,{})
	if body:
		if fact.kind == "harmed":
			body.hp = maxi(1,body.hp - 3)
		elif fact.kind == "aided":
			body.hp = mini(body.max_hp,body.hp + 4)
		elif fact.kind == "killed":
			s.bodies.erase(fact.target)
	match fact.kind:
		"killed":
			s.chronicle.fates[fact.target] = true
			notes.append(_shift(s, faction, -3, fact))
			for other in Factions.RIVALS.get(faction, []):
				notes.append(_shift(s, other, 1, fact))
		"harmed":
			_bond(s, fact.target, fact.actors, -1)
			notes.append(_shift(s, faction, -1, fact))
		"aided":
			_bond(s, fact.target, fact.actors, 1)
			notes.append(_shift(s, faction, 1, fact))
		"victory":
			var holder := Factions.of_site(s, fact.site)
			if holder:
				notes.append(_shift(s, holder, 1, fact))
		"amends":
			notes.append(_shift(s, faction, 3, fact))
		"combat_kill","fall_death","foe_fled":
			if faction == "threat":
				s.factions.threat.power = maxi(1,int(s.factions.threat.power)-1)
				s.factions.threat.progress = 0
	var ctx := {"site_name":site_name(s, fact.site), "target_name":resident_name(s, fact.target),
		"faction_name":str(s.factions[faction].name) if faction in s.get("factions", {}) else ""}
	notes.append(Quests.on_fact(s, fact, ctx).strip_edges())
	Companions.observe(s,fact)
	for note in notes:
		if not note.is_empty():
			_pending.append(note)

# Collects and clears the public notes produced since the last call.
static func take_notes(s: Dictionary) -> String:
	var out := " ".join(_pending)
	_pending.clear()
	return out

static func _words(text: String, syntax := false) -> PackedStringArray:
	var out := PackedStringArray()
	var word := ""
	if syntax:
		text = text.replace("‐","-").replace("‑","-").replace("’","'")
	for ch in text.to_lower() + " ":
		var code := ch.unicode_at(0)
		if (code >= 97 and code <= 122) or code == 39 or (syntax and ch == "-" and not word.is_empty()):
			word += ch
		else:
			if word:
				out.append(word)
				word = ""
			if syntax and ch in PUNCTUATION:
				out.append(ch)
	return out

static func _has_stem(words: PackedStringArray, stems: Array) -> bool:
	for w in words:
		for stem in stems:
			if w.begins_with(stem):
				return true
	return false

static func intent(action: String) -> String:
	return str(read_action({},action).get("kind",""))

static func read_action(s: Dictionary, action: String) -> Dictionary:
	var words := _predicate(action)
	if words.is_empty() or (action.strip_edges().ends_with("?") and not action.strip_edges().to_lower().begins_with("i ")):
		return {}
	if words[0] in SUBORDINATORS or (words[0] == "once" and not _frequency_once(words,1)):
		return {"blocked":true}
	if _exclusion_length(words,0):
		return {}
	var knockout := _knock_out(words)
	var kind := "harmed" if knockout else _verb_kind(words[0])
	if kind.is_empty():
		return {}
	if not _single_action(words):
		return {"blocked":true}
	if knockout:
		words.remove_at(words.find("out"))
	var target := _read_target(s,words) if s.has("world") else {}
	if not target.has("blocked"):
		target.kind = kind
	return target

static func _single_action(words: PackedStringArray) -> bool:
	var speech := false
	for i in range(1,words.size()):
		var link := words[i]
		if link == "or":
			return false
		if is_subordinator(words,i):
			if not speech or link not in ["if","when"]:
				return false
			speech = false
			continue
		if link in COORDINATORS:
			speech = _speech_after(words,i+1)
			if not speech:
				return false
		elif link in PUNCTUATION:
			speech = link == "," and _speech_after(words,i+1)
			if i+1 < words.size():
				if link == "," and not speech and not _frequency_once(words,i+1):
					return false
				if link != "," and words[i+1] not in PUNCTUATION:
					return false
		elif link in ["to","by","while"] and _speech_after(words,i+1):
			speech = true
	return true

static func is_subordinator(words: PackedStringArray, i: int) -> bool:
	return words[i] in SUBORDINATORS or (words[i] == "once" and not _frequency_once(words,i+1))

static func _speech_after(words: PackedStringArray, start: int) -> bool:
	for i in range(start,words.size()):
		var word := words[i]
		if word in SPEECH_VERBS or word.trim_suffix("ing") in SPEECH_VERBS or word.trim_suffix("ing") + "e" in SPEECH_VERBS:
			return true
		if word not in ["then","you","he","she","it","they"] and not _action_filler(word):
			break
	return false

static func _frequency_once(words: PackedStringArray, start: int) -> bool:
	var end := start
	while end < words.size() and not _object_boundary(words[end]):
		end += 1
	return _modifier_tail(words.slice(start,end))

static func _action_filler(word: String) -> bool:
	return word in ACTION_PREFIXES or (word.length() > 3 and word.ends_with("ly"))

static func _predicate(action: String) -> PackedStringArray:
	var words := _words(action,true)
	var i := 0
	while i < words.size():
		var word := words[i]
		if _action_filler(word) or word == ",":
			i += 1
		elif word in ["try","attempt"] and i + 1 < words.size() and words[i + 1] == "to":
			i += 2
		else:
			break
	return words.slice(i)

static func _verb_kind(word: String) -> String:
	for kind in PROPOSALS:
		var stems: Array = {"killed":LETHAL,"harmed":HARM,"aided":HELP}[kind]
		if _has_stem(PackedStringArray([word]),stems):
			return kind
	return ""

static func _guess(s: Dictionary, action: String) -> String:
	return str(read_action(s,action).get("target",""))

static func clarification_reference(s: Dictionary, text: String) -> String:
	var words := _words(text,true)
	while words and words[-1] in PUNCTUATION:
		words.resize(words.size()-1)
	if words.is_empty() or words[0] in ["i","we"]:
		return ""
	var parsed := read_action(s,text)
	if parsed.has("kind") or parsed.has("blocked"):
		return ""
	if words and not Array(words).any(func(word): return _object_boundary(word)):
		return str(_read_target(s,PackedStringArray(["name"]) + words).get("target",""))
	return ""

static func rejected_reference(text: String) -> String:
	var words := text.strip_edges().split(" ",false)
	if words:
		var length := _exclusion_length(words,0)
		if length and words.size() > length:
			return " ".join(words.slice(length))
	return ""

static func excluded_residents(s: Dictionary, text: String) -> Array:
	var words := _predicate(text)
	var excluded := []
	for i in words.size():
		if words[i] in COORDINATORS + [",","to","by","while"] and _speech_after(words,i+1):
			break
		var length := _exclusion_length(words,i)
		if length and i+length < words.size() and not _speech_after(words,i+length) and not _verb_kind(words[i+length]):
			var ref := _read_target(s,words.slice(i + length - 1))
			if ref.has("target"):
				excluded.append(ref.target)
	return excluded

static func _exclusion_length(words: PackedStringArray, index: int) -> int:
	if words[index] in ["not","never","except","don't","cannot","can't"]:
		return 1
	if words[index] == "but" and index > 0 and words[index-1] in ["anyone","anybody","everyone","everybody","all","nobody","no one"]:
		return 1
	if index+1 < words.size() and ((words[index] == "other" and words[index+1] == "than") or (words[index] == "but" and words[index+1] == "not")):
		return 2
	return 0

static func clarification(s: Dictionary, action: String) -> Dictionary:
	var parsed := read_action(s,action)
	if parsed.has("target"):
		return {}
	var words := _predicate(action)
	if words.is_empty() or (not parsed and not (_verb_kind(words[0]) or _knock_out(words))):
		return {}
	if action.strip_edges().ends_with("?") and not action.strip_edges().to_lower().begins_with("i "):
		return {}
	var conditional := false
	var alternatives := false
	var clauses := [""]
	if words[0] in SUBORDINATORS or words[0] == "once":
		conditional = true
		var boundary := words.find(",")
		words = words.slice(boundary + 1) if boundary >= 0 else PackedStringArray()
		if words and words[0] == "then":
			words = words.slice(1)
	for i in words.size():
		var word := words[i]
		if word in SUBORDINATORS or (word == "once" and not _frequency_once(words,i+1)):
			conditional = true
			break
		if word == "or":
			alternatives = true
			clauses.append("")
		elif word in COORDINATORS or word in [",",";","."]:
			conditional = conditional or words.slice(i + 1).has("if") or words.slice(i + 1).has("unless")
			break
		else:
			clauses[-1] += " " + word
	var options := []
	var prior := ""
	var unmatched := false
	var excluded := excluded_residents(s,action)
	for clause in clauses:
		var parts := _predicate(clause)
		if not parts:
			continue
		if " ".join(parts) in ["nothing","do nothing","wait"]:
			options.append({"op":"wait","target":""})
			continue
		var op: String = {"killed":"kill","harmed":"harm","aided":"aid"}.get(_verb_kind(parts[0]),"")
		if _knock_out(parts):
			op = "knock_out"
			parts.remove_at(parts.find("out"))
		if not op:
			continue
		var reference := _read_target(s,parts)
		var targets: Array = reference.get("matches",[])
		if reference.has("target"):
			targets = [reference.target]
		elif prior and parts.size() == 2 and parts[1] in PRONOUNS:
			targets = [prior]
		if targets.size() == 1:
			prior = targets[0]
		unmatched = unmatched or reference.has("unmatched")
		if targets.is_empty() and reference.is_empty():
			targets = present(s)
		targets = targets.filter(func(id): return id not in excluded)
		for id in targets.slice(0,3):
			options.append({"op":op,"target":id})
	if conditional or not alternatives or options.size() < 2:
		options.append({"op":"wait","target":""})
	var question := "Which action do you mean?" if alternatives else "Act now, or wait?" if conditional else "Who do you mean? Choose a person or wait."
	return {"question":question,"options":options,"unmatched":unmatched}

static func _knock_out(words: PackedStringArray) -> bool:
	return words.size() >= 3 and words[0] == "knock" and words.find("out") > 0

static func _object_boundary(word: String) -> bool:
	return word in OBJECT_BOUNDARIES or word in COORDINATORS or word in SUBORDINATORS or word in PUNCTUATION or word == "or"

static func _read_target(s: Dictionary, words: PackedStringArray) -> Dictionary:
	var object := PackedStringArray()
	for i in range(1,words.size()):
		var word := words[i]
		if _exclusion_length(words,i):
			if object.is_empty():
				return {"unmatched":true}
			break
		if _object_boundary(word):
			break
		if object.is_empty() and word in ["the","a","an"]:
			continue
		object.append(word)
	if object.is_empty():
		return {}
	var normalized := _normalize_reference(object)
	var phrase := " " + " ".join(normalized) + " "
	var shared := []
	for name in dead_names(s):
		var parts := _reference_words(str(name))
		if parts and (" " + " ".join(parts) + " ") in phrase:
			return {"dead":true}
		shared.append_array(parts)
	var here := present(s)
	var matches := {}
	for id in here:
		var person: Dictionary = s.residents[id]
		var name := _reference_words(person.name)
		for start in range(normalized.size() - name.size() + 1):
			if not _reference_prefix(name,normalized.slice(start)):
				continue
			if start > 1 and normalized[start-1].ends_with("ing"):
				break
			matches[id] = start + name.size()
			break
	if matches.is_empty() and normalized[0] not in shared:
		for id in here:
			var length := _reference_length(s.residents[id],normalized)
			if length > 0:
				matches[id] = length
	if matches.size() > 1:
		return {"blocked":true,"matches":matches.keys().filter(func(id): return _modifier_tail(object.slice(matches[id])))}
	if matches:
		var id: String = matches.keys()[0]
		return {"target":id} if _modifier_tail(object.slice(matches[id])) else {"blocked":true,"matches":[id]}
	if here.size() == 1 and normalized[0] in PRONOUNS and _modifier_tail(object.slice(1)):
		return {"target":here[0]}
	return {} if normalized[0] in PRONOUNS else {"unmatched":true}

static func _reference_words(text: String) -> PackedStringArray:
	return _normalize_reference(_words(text,true))

static func _normalize_reference(words: PackedStringArray) -> PackedStringArray:
	return PackedStringArray(Array(words).map(func(word): return word.replace("-","")))

static func _reference_prefix(reference: PackedStringArray, object: PackedStringArray) -> bool:
	return not reference.is_empty() and object.slice(0,reference.size()) == reference

static func _modifier_tail(words: PackedStringArray) -> bool:
	var needs_adverb := false
	for word in words:
		if word in ADVERB_MODIFIERS:
			needs_adverb = true
			continue
		if word in ADVERB_PARTICLES or (word.ends_with("ly") and "-" not in word and word not in NOUNS_ENDING_IN_LY):
			needs_adverb = false
			continue
		return false
	return not needs_adverb

static func _reference_length(person: Dictionary, object: PackedStringArray) -> int:
	var role := _reference_words(person.role)
	for i in role.size():
		if _reference_prefix(role.slice(i),object):
			return role.size()-i
	return 1 if object[0].length() >= 3 and object[0] in _reference_words(person.name) else 0

# Validates a proposed consequence against the ledger. Returns
# {"kind","target"} or {"error": reason}.
static func check(s: Dictionary, actor: String, action: String, proposal) -> Dictionary:
	if not s.get("chronicle") is Dictionary or actor not in s.party or s.party[actor].get("site",s.world.id) != s.world.id:
		return {"error":"invalid"}
	if not proposal is Dictionary or proposal.size() != 2 or proposal.get("kind") not in PROPOSALS or not proposal.get("target") is String:
		return {"error":"invalid"}
	var wanted: String = proposal.target.strip_edges().to_lower()
	var here := present(s)
	var target := wanted if wanted in s.residents else ""
	if target.is_empty():
		for id in here:
			if str(s.residents[id].name).to_lower() == wanted:
				target = id
				break
	if target.is_empty():
		for id in s.residents:
			if str(s.residents[id].name).to_lower() == wanted:
				if alive(s,id):
					return {"error":"absent"}
				target = id
		if target:
			return {"error":"dead"}
		return {"error":"unknown"}
	if not alive(s, target):
		return {"error":"dead"}
	if target not in here:
		return {"error":"absent"}
	var meant := intent(action)
	var allowed := {"killed":["killed"], "harmed":["killed","harmed"], "aided":["aided"]}
	if meant not in allowed[proposal.kind]:
		return {"error":"intent"}
	for fact in s.chronicle.facts:
		if fact.kind == proposal.kind and fact.target == target and fact.turn == int(s.turn) and actor in fact.actors:
			return {"error":"duplicate"}
	return {"kind":proposal.kind, "target":target}

static func _consequence_text(s: Dictionary, kind: String, actor: String, target: String) -> String:
	var who := resident_name(s, target)
	var pc: String = s.party[actor].name
	match kind:
		"killed":
			return "%s killed %s at %s." % [pc, who, site_name(s, str(s.world.id))]
		"harmed":
			return "%s attacked %s at %s." % [pc, who, site_name(s, str(s.world.id))]
	return "%s aided %s at %s." % [pc, who, site_name(s, str(s.world.id))]

static func commit(s: Dictionary, actor: String, verdict: Dictionary, source: String) -> String:
	var fact := record(s, verdict.kind, {"actors":[actor], "target":verdict.target, "source":source,
		"faction":Factions.of_resident(s, verdict.target),
		"text":_consequence_text(s, verdict.kind, actor, verdict.target)})
	if fact.is_empty():
		return ""
	return (str(fact.text) + " " + take_notes(s)).strip_edges()

# Model-side consequence proposal after a successful uncertain action.
static func propose(s: Dictionary, actor: String, action: String, narration: String, models) -> String:
	if not s.get("chronicle") is Dictionary:
		return ""
	var parsed := read_action(s,action)
	if not parsed.has("kind") or parsed.has("unmatched") or parsed.has("dead") or present(s).is_empty():
		return ""
	var proposal = {}
	var source := "engine"
	if models:
		if narration.is_empty():
			return ""
		var names := present(s).map(func(id): return resident_name(s, id))
		proposal = await models.structured("""Did this successful action durably kill, harm, or aid one of these present people: %s? Only report what the narration states happened. Return {"kind":"killed" or "harmed" or "aided" or "none","target":"exact name"}.
Player: %s
DM: %s""" % [", ".join(names), action, narration])
		source = "model"
	else:
		proposal = {"kind":parsed.kind, "target":parsed.get("target","")}
	var verdict := check(s, actor, action, proposal)
	if verdict.has("error") or verdict.target in excluded_residents(s,action):
		return ""
	return commit(s, actor, verdict, source)

# Rejects prose that brings a dead resident back on stage.
static func contradiction(s: Dictionary, prose: String, action := "") -> String:
	var words := _words(prose)
	var asked := _words(action)
	for name in dead_names(s):
		var first: String = _words(name)[0] if _words(name) else ""
		if first.length() >= 3 and first in words and not _has_stem(words, DEATH) and first not in asked:
			return "dead"
	return ""

# Engine-side digest compared before/after each turn.
static func digest(s: Dictionary) -> Dictionary:
	var places := {}
	for id in s.world.places:
		places[id] = s.world.places[id].explored
	var leads := {}
	for lead in s.get("quests", {}).get("leads", []):
		leads[str(lead.id)] = str(lead.status)
	var marks := 0
	for site in s.get("marks", {}):
		marks += s.marks[site].size()
	var formation := {}
	for id in s.party:
		formation[id] = [s.party[id].get("site",s.world.id),s.party[id].get("following","")]
	var positions := {}
	for id in s.party:
		positions[id] = s.party[id].at
	return {"positions":positions,"next_fact":s.get("chronicle",{}).get("next",1),"site":str(s.world.id), "cleared":bool(s.cleared), "foe":str(s.combat.get("name","")) if s.combat else "", "formation":formation,
		"places":places, "leads":leads, "marks":marks,
		"sites":s.story.sites.keys() if s.has("story") else []}

static func observe(before: Dictionary, s: Dictionary, actor: String) -> String:
	if not s.get("chronicle") is Dictionary or before.is_empty():
		return ""
	var actors := [actor] if actor in s.party else []
	var here := str(s.world.id)
	var combat_facts: Array = s.get("combat_facts",[])
	s.erase("combat_facts")
	s.erase("combat_exits")
	for event in combat_facts:
		var fields: Dictionary = event.duplicate()
		if event.foe and event.kind != "victory":
			fields.faction = "threat"
		if fields.actors.is_empty() and event.kind == "victory":
			fields.actors = actors
		record(s,event.kind,fields)
	var changed := {}
	for id in s.party:
		var pc: Dictionary = s.party[id]
		var site: String = pc.get("site",here)
		var position := [site,pc.get("following","")]
		var prev: Array = before.formation.get(id,position)
		if prev == position:
			continue
		if site not in changed:
			changed[site] = []
		changed[site].append(id)
		if prev[0] != site:
			record(s,"separated",{"site":prev[0],"actors":[id],
				"text":"%s departed %s for %s." % [pc.name,site_name(s,prev[0]),site_name(s,site)]})
	for site in changed:
		var ids: Array = changed[site]
		var reunited: bool = ids.any(func(id):
			var leader: String = s.party[id].get("following","")
			return leader in s.party and s.party[leader].get("site",here) == site)
		record(s,"regrouped" if reunited else "formation",{"site":site,"actors":ids,
			"text":"%s %s at %s." % [_names(s,ids),"joined the formation" if reunited else "changed the formation",site_name(s,site)]})
	for id in s.get("story", {}).get("sites", {}):
		if id not in before.sites:
			var from: Array = s.world.get("dynamic_links", {}).get(id, [])
			var origin: String = str(from[0]) if from else here
			Factions.ensure(s)
			s.chronicle.agenda[id] = int(s.turn) + interval(s, id)
			record(s, "discovery", {"site":here, "actors":actors, "item":id,
				"faction":Factions.of_site(s, id), "text":"Word spreads of %s near %s." % [site_name(s, id), site_name(s, origin)]})
	if here != before.site and here not in before.places:
		record(s, "visit", {"site":here, "actors":actors, "text":"The company first reached %s." % site_name(s, here)})
	if here in before.places and s.world.places[here].explored and not before.places[here]:
		record(s, "explore", {"site":here, "actors":actors, "text":"The company searched %s." % site_name(s, here)})
	if here == before.site and s.cleared and not before.cleared and not combat_facts.any(func(f): return f.kind == "victory"):
		var foe: String = before.foe if before.foe else "local threat"
		record(s, "victory", {"site":here, "actors":actors, "item":foe.left(48),
			"text":"%s broke the %s at %s." % [_names(s, actors), foe, site_name(s, here)]})
	for lead in s.get("quests", {}).get("leads", []):
		var was: String = before.leads.get(str(lead.id), "")
		if lead.status == "done" and was != "done":
			record(s, "quest", {"site":here, "actors":actors, "item":str(lead.id).left(48),
				"text":"Lead resolved: %s." % str(lead.title).left(120)})
	var marks := 0
	for site in s.get("marks", {}):
		marks += s.marks[site].size()
	if marks > before.marks and s.marks.get(here, []):
		record(s, "mark", {"site":here, "actors":actors, "item":str(s.marks[here].back().label).left(48),
			"text":"%s left a %s at %s." % [_names(s, actors), s.marks[here].back().label, site_name(s, here)]})
	return take_notes(s)

# Scheduled offscreen simulation: due sites only, at most BUDGET per turn.
static func advance(s: Dictionary) -> void:
	if not s.get("chronicle") is Dictionary:
		return
	var c: Dictionary = s.chronicle
	var due := []
	for site in c.agenda:
		if int(c.agenda[site]) <= int(s.turn):
			due.append(site)
	due.sort_custom(func(a, b): return [int(c.agenda[a]), str(a)] < [int(c.agenda[b]), str(b)])
	for site in due.slice(0, BUDGET):
		_simulate(s, site)
		c.agenda[site] = int(s.turn) + interval(s, site)
	take_notes(s)

static func _simulate(s: Dictionary, site: String) -> void:
	var c: Dictionary = s.chronicle
	# Rumors: recent public facts heard here travel one hop outward.
	var spread := 0
	for i in range(c.facts.size() - 1, -1, -1):
		var fact: Dictionary = c.facts[i]
		if spread >= SPREAD:
			break
		if not fact.public or fact.kind not in RUMORS or site not in fact.heard:
			continue
		var moved := false
		for next in neighbors(s, site):
			if next not in fact.heard:
				fact.heard.append(next)
				moved = true
		if moved:
			spread += 1
	# A dead resident's post does not stay empty: a successor takes it up.
	var occupant := People.current(s,site)
	if occupant and not alive(s,occupant):
		_succeed(s,occupant)
	# Faction agendas tick at the sites they hold; threats tick where uncleared.
	var holder := Factions.of_site(s, site)
	if s.party.values().any(func(pc): return pc.get("site",s.world.id) == site):
		return
	if not _cleared(s, site):
		holder = "threat" if holder.is_empty() or int(s.factions[holder].standing) >= 0 else holder
	if holder.is_empty():
		return
	var f: Dictionary = s.factions[holder]
	f.progress = int(f.progress) + 1
	if int(f.progress) < Factions.AGENDA:
		return
	f.progress = 0
	var mood := Factions.stance(int(f.standing))
	var pressure := "unrest" if mood in ["hostile","wary"] else ("aid" if mood in ["cordial","allied"] else "watch")
	c.pressure[site] = pressure
	record(s, "agenda", {"site":site, "faction":holder, "source":"world",
		"text":"%s move at %s (%s): %s" % [f.name, site_name(s, site), pressure, f.goal]})

static func heir(s: Dictionary) -> String:
	var taken := []
	for other in s.residents.values():
		taken.append(str(other.name).to_lower())
	for pc in s.party.values():
		taken.append(str(pc.name).to_lower())
	if s.has("story"):
		for entry in s.story.sites.values():
			taken.append(str(entry.npc).to_lower())
	for name in SUCCESSORS:
		if name.to_lower() not in taken:
			return name
	return ""

static func _succeed(s: Dictionary, id: String, cause := -1) -> void:
	var person: Dictionary = s.residents[id]
	if s.posts.get(person.post) != id:
		return
	var heir_name := heir(s)
	if heir_name.is_empty():
		return
	var successor := People.successor(s,id,heir_name,SUCCESSORS.find(heir_name))
	if cause < 0:
		for fact in s.chronicle.facts:
			if fact.kind == "killed" and fact.target == id:
				cause = int(fact.id)
	record(s, "succession", {"site":home(s, id), "target":successor, "cause":cause,
		"source":"world", "text":"%s has taken up %s's post as %s." % [heir_name, person.name, str(person.role).to_lower()]})

static func _cleared(s: Dictionary, site: String) -> bool:
	if site == str(s.world.id):
		return bool(s.cleared)
	var place: Dictionary = s.world.places.get(site, {})
	return bool(place.get("away", {}).get("cleared", false))

# Consumed by World._absence: the ledger decides the outward sign on return.
static func sign_for(s: Dictionary, site: String) -> String:
	if not s.get("chronicle") is Dictionary or site not in s.chronicle.pressure:
		return ""
	var sign: String = PRESSURES[s.chronicle.pressure[site]]
	s.chronicle.pressure.erase(site)
	return sign

# New rumors that reached a site since the company was last told there.
static func news(s: Dictionary, site: String, limit := 2) -> String:
	if not s.get("chronicle") is Dictionary:
		return ""
	var c: Dictionary = s.chronicle
	var out := PackedStringArray()
	for i in range(c.facts.size() - 1, -1, -1):
		if out.size() >= limit:
			break
		var fact: Dictionary = c.facts[i]
		if fact.public and fact.kind in RUMORS and site in fact.heard and site not in fact.told and fact.site != site:
			out.append(fact.text)
			fact.told.append(site)
	if out.is_empty():
		return ""
	out.reverse()
	return "Word has reached %s: %s" % [site_name(s, site), " ".join(out)]

static func heard(s: Dictionary, site: String, limit := 4) -> Array:
	var out := []
	for i in range(s.get("chronicle", {}).get("facts", []).size() - 1, -1, -1):
		var fact: Dictionary = s.chronicle.facts[i]
		if out.size() >= limit:
			break
		if fact.public and fact.kind in NOTABLE and site in fact.heard:
			out.push_front(fact.text)
	return out

static func private_notes(s: Dictionary, site: String, limit := 2) -> Array:
	var out := []
	for i in range(s.get("chronicle", {}).get("facts", []).size() - 1, -1, -1):
		var fact: Dictionary = s.chronicle.facts[i]
		if out.size() >= limit:
			break
		if fact.kind == "agenda" and fact.site == site:
			out.push_front(fact.text)
	return out

# Binding public context for the director's prompts.
static func brief(s: Dictionary) -> String:
	if not s.get("chronicle") is Dictionary:
		return ""
	var parts := PackedStringArray()
	var known := heard(s, str(s.world.id), 4)
	if known:
		parts.append("Past events heard here: " + " ".join(known))
	var outcomes := PackedStringArray()
	for event in s.get("combat_facts",[]):
		outcomes.append(event.text)
	if outcomes:
		parts.append("Resolved this turn: " + " ".join(outcomes))
	var stances := Factions.describe(s)
	if stances:
		parts.append("Faction standing: " + "; ".join(stances) + ".")
	var dead := dead_names(s)
	if dead:
		parts.append("Dead (never alive on stage): " + ", ".join(dead) + ".")
	return "\n".join(parts)

static func public_view(s: Dictionary) -> Dictionary:
	if not s.get("chronicle") is Dictionary:
		return {}
	var facts := []
	for fact in s.chronicle.facts.slice(-24):
		if fact.public and s.world.id in fact.heard:
			facts.append({"turn":int(fact.turn), "kind":fact.kind, "place":site_name(s, fact.site), "text":fact.text,"person_id":fact.target})
	return {"facts":facts, "factions":Factions.public_view(s), "fallen":dead_names(s)}

static func _list(value, limit: int) -> bool:
	return value is Array and value.size() <= limit and value.all(func(v): return v is String and v.length() <= 64)

static func _fact_ok(s: Dictionary, fact) -> bool:
	if not fact is Dictionary or not fact.has_all(FIELDS) or fact.keys().any(func(k): return k not in FIELDS + ["witnesses","residents"]):
		return false
	if not _list(fact.get("witnesses",[]),4) or not fact.get("witnesses",[]).all(func(id): return id in s.party):
		return false
	if not _list(fact.get("residents",[]),4) or not fact.get("residents",[]).all(func(id): return home(s,id) == fact.site):
		return false
	var known := sites(s)
	if not Factions._int(fact.id, 0, 2147483647) or not Factions._int(fact.turn, 0, int(s.turn) + 1):
		return false
	if fact.kind not in KINDS or fact.source not in SOURCES or not fact.public is bool:
		return false
	if fact.kind == "agenda" and fact.public:
		return false
	if not fact.site is String or fact.site not in known:
		return false
	if not _list(fact.actors, 4) or not fact.actors.all(func(a): return a in s.party):
		return false
	if not fact.target is String or (fact.target and fact.target not in s.get("residents", {})):
		return false
	if fact.kind in PROPOSALS and (fact.target.is_empty() or fact.actors.is_empty()):
		return false
	if not fact.faction is String or (fact.faction and fact.faction not in Factions.IDS):
		return false
	if not fact.item is String or fact.item.length() > 48:
		return false
	if not Factions._int(fact.cause, -1, 2147483647) or int(fact.cause) >= int(fact.id):
		return false
	if not Reach.text_ok(fact.text, 240) or fact.text.is_empty() or "\n" in fact.text:
		return false
	if not _list(fact.heard, 128) or not fact.heard.all(func(h): return h in known) or fact.site not in fact.heard:
		return false
	if not _list(fact.told, 128) or not fact.told.all(func(h): return h in fact.heard):
		return false
	return true

static func valid(s: Dictionary) -> bool:
	var c = s.get("chronicle")
	if not c is Dictionary or c.get("version") != VERSION or not Factions.valid(s):
		return false
	if not c.has_all(["next","facts","fates","agenda","pressure"]) or c.size() != 6:
		return false
	if not Factions._int(c.next, 0, 2147483647) or not c.facts is Array or c.facts.size() > MAX_FACTS:
		return false
	var last := -1
	for fact in c.facts:
		if not _fact_ok(s, fact) or int(fact.id) <= last or int(fact.id) >= int(c.next):
			return false
		last = int(fact.id)
	var known := sites(s)
	if not c.fates is Dictionary:
		return false
	for id in c.fates:
		if id not in s.get("residents",{}) or c.fates[id] != true:
			return false
	if not c.agenda is Dictionary:
		return false
	for site in c.agenda:
		if site not in known or not Factions._int(c.agenda[site], -1, 2147483647):
			return false
	if not c.pressure is Dictionary:
		return false
	for site in c.pressure:
		if site not in known or c.pressure[site] not in PRESSURES:
			return false
	return true
