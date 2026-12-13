extends RefCounted

const Stories = preload("res://game/stories.gd")
const Sites = preload("res://game/sites.gd")
const Objects = preload("res://game/objects.gd")
const Reach = preload("res://game/reach.gd")
const Party = preload("res://game/party.gd")
const World = preload("res://game/world.gd")
const Survey = preload("res://game/survey.gd")
const Residents = preload("res://game/residents.gd")
const Memory = preload("res://engine/memory.gd")
const Grid = preload("res://game/board.gd")
const Director = preload("res://game/director.gd")
const Rules = preload("res://rules/fifth.gd")
const Rulings = preload("res://game/rulings.gd")
const Content = preload("res://engine/content.gd")
const Architect = preload("res://engine/architect.gd")
const Quests = preload("res://game/quests.gd")
const Chronicle = preload("res://game/chronicle.gd")
const Factions = preload("res://game/factions.gd")
const AMENDS = 20
const PRESETS = {"story":-3, "standard":0, "perilous":3}

var director
var game := Reach.new(Rules)
var rng := RandomNumberGenerator.new()

func _init(provider):
	director = Director.new(provider)

func begin_story(seed:Dictionary) -> Dictionary:
	var story := await Stories.create(seed.title,seed.premise,seed.biome,director.models)
	if not story:
		return {}
	var start: Dictionary = story.sites.court
	var scene := Reach.layout(Reach.SAMPLE)
	scene.name = start.name
	var bp := await Architect.design(start.name, start.description, story.biome, "court", director.models)
	Sites.expand(scene, Architect.shape_id(bp), Architect.obstacle_count(bp))
	var s := Reach.new_state(scene,Stories.tavern_opening(story,{}))
	s.story = story
	s.story_blueprint = bp
	s.open = true
	s.guide = "Dark-fantasy D&D 5e tabletop campaign. " + story.title + ". " + story.premise + " Write grounded, tactile, sensory prose—iron, mud, candlelight, weather, consequence. Never sound like an assistant. Respect player choices and follow consequences."
	s.notes = s.guide
	return s

static func form_party(s:Dictionary,group) -> bool:
	if not group is Array or group.size() not in range(1,5) or s.party.size()!=1:
		return false
	for i in group.size():
		var m = group[i]
		if not m is Dictionary:
			return false
		for key in ["name","role","background","bio","appearance","voice"]:
			if not m.get(key) is String:
				return false
		var id := "host" if i == 0 else "p" + str(i+1)
		if not add_member(s,id,m.name,m.role,i>0) or not Party.customize(s.party[id],m.background,m.bio,m.appearance,m.voice):
			return false
		if m.has("build") and not Party.outfit(s.party[id],m.build):
			return false
		s.customized.append(id)
	if s.has("story") and s.turn == 0 and not s.journal.is_empty():
		var opening := Stories.tavern_opening(s.story, s.party)
		if Reach.text_ok(opening, 3000):
			s.journal[0] = opening
	return true

static func authored(path: String) -> Dictionary:
	var pack := Content.load_pack(path)
	if not pack or pack.width != 8 or pack.height != 8 or pack.spawn != 56:
		return {}
	var scene := pack_layout(pack)
	if not scene:
		return {}
	var s := Reach.new_state(scene,pack.intro)
	s.pack = pack
	return s

static func pack_layout(pack: Dictionary) -> Dictionary:
	var scene := {"name":pack.scene.name,"rocks":pack.scene.rocks}
	for role in Reach.TARGETS:
		scene[role] = pack.scene.get(role)
	scene.merge(Content.terrain(pack.scene))
	var rooms := Content._rooms(pack)
	var names: Array = pack.rooms.keys()
	names.sort()
	scene.rooms = []
	for tile in Grid.CORE:
		scene.rooms.append(names.find(rooms[tile]))
	return Reach.layout(scene)

func initialize(s: Dictionary, dedicated: bool, difficulty: String) -> bool:
	if not Reach.valid(s) or difficulty not in PRESETS:
		return false
	if s.version == 1:
		s.version = 2
		s.party = {"host":Party.create("Rowan", "Guardian", false)}
		s.party.host.at = s.at
		s.claims = {} if dedicated else {"host":"local"}
		s.combat = {}
		s.cleared = false
		s.summary = ""
		s.summary_turn = 0
		s.difficulty = difficulty
		s.customized = []
		await World.initialize(s, director.models)
	return upgrade(s)

static func upgrade(s: Dictionary) -> bool:
	if not Reach.valid(s) or s.version not in [2,3]:
		return false
	if not s.has("summary_turn"):
		# Older saves counted summarized entries relative to the unpaged tail.
		if not s.get("summarized") is int or s.summarized < 0 or s.summarized > s.journal.size():
			return false
		s.summary_turn = s.get("pages",[]).size() * Reach.Store.PAGE_SIZE + s.summarized
		s.erase("summarized")
	if not s.has("marks"):
		s.marks = {}
		s.bonds = {}
		s.discretion = true
	if not s.has("linked"):
		s.linked = true
	Party.upgrade(s)
	s.version = 3
	if not World.valid(s):
		return false
	var court = s.scene if s.world.id == "court" else s.world.places.court.away.scene
	if s.has("pack"):
		if not Content.valid(s.pack):
			return false
		var layout := pack_layout(s.pack)
		if not layout:
			return false
		if not court.has("rooms"):
			court.rooms = layout.rooms
	elif not court.has("shore") and not s.has("story"):
		court.shore = "wreck"
	if s.has("story"):
		for site in s.world.places:
			Architect.restore_return_routes(World.scene_at(s,site))
	if not s.has("survey") or not s.has("residents"):
		if not valid(s,true):
			return false
		if not s.has("survey"):
			Survey.initialize(s)
		Residents.initialize(s)
	if not s.has("chronicle"):
		if not valid(s,true) or not Survey.valid(s) or not Residents.valid(s):
			return false
		Chronicle.ensure(s)
	return valid(s)

static func valid(s, migrating := false) -> bool:
	if not Reach.valid(s) or s.version != 3 or not Memory.valid(s):
		return false
	if "guide" in s and not Reach.text_ok(s.guide,2000):
		return false
	if "timeline" in s and (not s.timeline is String or s.timeline.length() != 32 or not s.timeline.is_valid_hex_number(false)):
		return false
	if not s.get("party") is Dictionary or not s.party.has("host") or s.party.size() > 4:
		return false
	if s.get("difficulty") not in PRESETS or not s.get("claims") is Dictionary or not s.get("customized") is Array:
		return false
	if not s.get("linked", true) is bool:
		return false
	if s.has("story") and not Reach.text_ok(s.get("guide"),2000):
		return false
	if not Party.valid(s) or not World.valid(s) or not Rulings.valid(s):
		return false
	if "pack" in s:
		if not Content.valid(s.pack):
			return false
		var court = s.scene if s.world.id == "court" else s.world.places.court.away.scene
		if pack_layout(s.pack) != court:
			return false
	for key in s.claims:
		if key not in s.party or s.party[key].ai or not Reach.text_ok(s.claims[key],64):
			return false
	for key in s.party:
		if not Grid.occupiable(s.scene,s.party[key].at):
			return false
	return migrating or (Survey.valid(s) and Residents.valid(s) and Chronicle.valid(s))

static func can_create(s, actor) -> bool:
	var pc = s.party[actor]
	return actor not in s.customized and s.combat.is_empty() and pc.xp == 0 and pc.hp == pc.max_hp

static func snapshot(s, actor: String) -> Dictionary:
	var data := Reach.public_view(s)
	data.actor = actor
	data.party = s.party
	data.at = s.party[actor].at
	data.combat = s.combat
	data.foes = Party.foes(s)
	data.focus = Party.focus(s)
	data.npcs = Residents.public_view(s,actor)
	data.current = Party.current(s)
	data.reachable = Party.reachable(s,actor)
	data.attack_range = Party.attack_range(s,actor)
	data.distance = Party.distance(s,actor)
	data.actions = Party.actions(s,actor)
	data.jumps = Party.jump_options(s,actor)
	data.climbs = Party.climb_options(s,actor)
	if data.jumps:
		data.actions.append("jump")
	if data.climbs:
		data.actions.append("climb")
	data.world = World.public_view(s)
	data.props = s.marks.get(data.world.id,[]).duplicate(true)
	data.survey = Survey.public_view(s)
	data.props.append_array(data.survey.props)
	data.props.append_array(Objects.shoreline(s.scene))
	data.props.append_array(Sites.props(s))
	data.clues = Sites.discovered_lore(s)
	data.site_progress = Sites.discovered_count(s)
	if s.has("story"):
		data.story = {"title":s.story.title,"premise":s.story.premise,"biome":s.story.biome,
			"tavern":s.story.sites.court.name}
		data.quests = Quests.public_view(s)
	data.chronicle = Chronicle.public_view(s)
	data.interactions = Objects.available(s)
	var court: Dictionary = s.scene if s.world.id == "court" else s.world.places.court.away.scene
	data.shared = []
	if s.has("story"):
		var qv: Dictionary = data.quests
		data.shared.append({"name":"Gold crowns × %d" % int(qv.get("gold", 0)),"use":"","command":""})
		for k in qv.get("keys", []):
			data.shared.append({"name":str(k),"use":"Key item","command":""})
		for ev in qv.get("evidence", []):
			data.shared.append({"name":str(ev),"use":"Evidence","command":""})
	else:
		var shards := Sites.balance(s)
		if shards:
			data.shared.append({"name":"Crystal shards × %d" % shards,"use":"","command":""})
	var held: Array = s.inventory if s.world.id == "court" else s.world.places.court.away.inventory
	if held:
		data.shared.append({"name":"Tide pearl","use":"Fit pearl into gate","command":"/use gate open" if not s.open else ""})
	if court.get("shore") == "carried":
		data.shared.append({"name":"Tarred rope","use":"Rig tide winch","command":"/use winch rig" if not s.open else ""})
	data.actions.append_array(Survey.actions(s,data.at))
	data.rapport = s.bonds.get(actor,0)
	data.summary = s.summary
	data.guide = s.get("guide", Reach.NOTES)
	data.difficulty = s.difficulty
	data.can_create = can_create(s,actor)
	data.can_recruit = s.party.size() < 4 and s.combat.is_empty()
	data.can_ai = not companion(s).is_empty()
	data.linked = s.get("linked", true)
	if s.combat.is_empty() and not data.world.explored:
		data.actions.append("explore")
	if not s.combat and data.props.any(func(p): return p.at == data.at):
		data.actions.append("inspect")
	if "pack" in s and s.world.id == "court":
		if not s.combat:
			for op in Content.actions(s.pack,data.at):
				if not op in data.actions:
					data.actions.append(op)
		for id in s.pack.entities:
			var entity = s.pack.entities[id]
			if entity.asset or entity.role not in Reach.TARGETS:
				data.props.append({"id":id,"at":entity.at,"label":id.capitalize(),
					"asset":s.pack.assets.get(entity.asset,""),"lit":entity.properties.get("lit") == "yes"})
	return data

static func companion(s) -> String:
	for key in s.party:
		if s.party[key].ai and s.party[key].hp > 0:
			return key
	return ""

static func add_member(s, key, name, role, ai) -> bool:
	var member = Party.create(name,role,ai)
	if member.is_empty() or "\n" in name or ":" in name or name.to_lower() in ["table","dm","keeper"]:
		return false
	for other in s.party:
		if other != key and s.party[other].name.to_lower() == name.to_lower():
			return false
	for resident in s.residents.values():
		if resident.name.to_lower() == name.to_lower():
			return false
	member.at = s.party[key].at if key in s.party else s.at
	s.party[key] = member
	return true

func command(s: Dictionary, actor: String, action: String) -> String:
	var parts := action.split(" ",false,2)
	if action in ["/inspect","/op inspect"] and not s.combat:
		for item in Objects.available(s):
			if item.at == s.at and "inspect" in item.ops:
				return Objects.resolve(s,item,"inspect")
		for item in s.marks.get(s.world.id,[]):
			if item.at == s.at:
				return "You recognize the %s left here earlier." % item.label
		if s.at == s.survey.props[s.world.id].at:
			return Survey.public_view(s).objective
	match parts[0]:
		"/target":
			if parts.size() == 2 and parts[1] != Party.focus(s) and Party.target(s,actor,parts[1]):
				return "%s focuses on %s." % [s.party[actor].name,s.combat.name]
		"/create", "/recruit":
			var recruit := parts[0] == "/recruit"
			if parts.size() != 3 or s.combat or (recruit and s.party.size() >= 4):
				return ""
			if not recruit and not can_create(s,actor):
				return ""
			var key := "p" + str(s.party.size()+1) if recruit else actor
			if not add_member(s,key,parts[2].strip_edges(),parts[1],recruit):
				return ""
			s.customized.append(key)
			return "%s the %s joins the expedition." % [s.party[key].name,parts[1]]
		"/link":
			if not s.combat:
				s.linked = not s.get("linked", true)
				if s.linked:
					Party.follow(s, actor)
					return "Party linked — the company marches together behind %s." % s.party[actor].name
				return "Party detached — %s scouts ahead alone." % s.party[actor].name
		"/regroup":
			if not s.combat:
				s.linked = true
				Party.follow(s, actor)
				return "The company regroups around %s." % s.party[actor].name
		"/prepare":
			if parts.size() == 2 and not s.combat and actor in s.party:
				return Party.prepare_spell(s.party[actor], parts[1].to_lower())
		"/barter":
			if parts.size() == 2 and not s.combat and s.has("story"):
				var arch: String = str(World.public_view(s).get("blueprint", {}).get("archetype", ""))
				if s.world.id == "court" or arch in ["tavern", "alchemist", "forge", "market", "harbor"]:
					var seller := Residents.local_id(s)
					var mood := Factions.of_resident(s, seller)
					var standing: int = int(s.factions[mood].standing) if mood else 0
					if not Chronicle.alive(s, seller):
						return "Nobody is left here to trade with."
					if standing <= Factions.HOSTILE:
						return "%s refuses to trade with the company." % s.residents[seller].name
					return Quests.barter(s, actor, parts[1].to_lower(), 1 if standing >= Factions.ALLIED else 0)
		"/amends":
			if not s.combat and s.has("story"):
				var owed := Quests.blood_owed(s, str(s.world.id))
				if owed.is_empty():
					return ""
				if int(s.quests.gold) < AMENDS:
					return "Amends cost %d gold crowns (%d held)." % [AMENDS, int(s.quests.gold)]
				s.quests.gold = int(s.quests.gold) - AMENDS
				return _amends(s, actor, str(owed[0]))
		"/voice":
			if parts.size() == 2 and parts[1] in ["profile1","profile2","profile3","profile4","profile5","profile6","profile7","profile8"]:
				s.party[actor].voice = parts[1]
				return "Voice selected."
		"/travel":
			if parts.size() == 2 and parts[1] in World.public_view(s).exits and not s.combat:
				var returning: bool = parts[1] in s.world.places
				var text := await World.travel(s,parts[1],director.models)
				if not text:
					return ""
				Survey.initialize(s)
				if returning and Survey.public_view(s).ending == "bell":
					var healed := false
					for pc in s.party.values():
						if pc.hp > 0 and pc.hp < pc.max_hp:
							pc.hp += 1
							healed = true
					if healed:
						text += " Mail ferry supplies restore 1 HP to each wounded traveler."
				return text
		"/op":
			if parts.size() != 2:
				return ""
			if parts[1] == "explore" and not s.combat:
				return World.explore(s)
			if parts[1] in Survey.actions(s,s.at):
				return Survey.resolve(s,s.at,parts[1])
			if parts[1] in Party.actions(s,actor):
				return Party.resolve(s,actor,parts[1],rng)
			if "pack" in s and s.world.id == "court" and not s.combat:
				return Content.interact(s.pack,s.at,parts[1])
	return ""

static func _amends(s: Dictionary, actor: String, faction: String) -> String:
	var fact := Chronicle.record(s, "amends", {"actors":[actor], "faction":faction,
		"text":"%s paid blood-price to %s at %s." % [s.party[actor].name, s.factions[faction].name, Chronicle.site_name(s, str(s.world.id))]})
	return (str(fact.get("text", "")) + " " + Chronicle.take_notes(s)).strip_edges()

func use_object(s: Dictionary, actor: String, action: String, request := "") -> Dictionary:
	var parts := action.split(" ",false)
	if parts.size() != 3:
		return {}
	var op: String = parts[2]
	for item in Objects.available(s):
		if item.id != parts[1] or op not in item.ops:
			continue
		var path := Grid.path(s.scene,s.at,item.at)
		if not path:
			return {}
		var moved := Party.walk(s,actor,path,rng)
		if s.get("linked", true):
			Party.follow(s, actor, path)
		if s.scene.has("shape"):
			World.reveal(s)
		var outcome := ""
		if item.id in ["gate","pearl"] and op in ["take","open"]:
			var result := game.resolve(s,op,rng.randi_range(1,20),null,PRESETS[s.difficulty])
			s = result.state
			outcome = result.outcome
		else:
			outcome = Objects.resolve(s,item,op,actor,rng)
		if outcome and moved.outcome:
			outcome = moved.outcome + " " + outcome
		var line := "%s: %s · %s\nTable: %s" % [s.party[actor].name,op.capitalize(),item.label,outcome]
		if outcome and request:
			line = "%s: %s\nTable: %s" % [s.party[actor].name,request,outcome]
			var prose: String = await director.narrate(s,request,outcome)
			if prose:
				line += "\nDM: " + prose
		if outcome and push_entry(s,line):
			return {"state":s,"path":path}
	return {}

func turn(original: Dictionary, actor: String, action: String, target: String, tile: int) -> Dictionary:
	var before := Chronicle.digest(original) if original.has("chronicle") else {}
	var result := await _turn(original, actor, action, target, tile)
	if result and before:
		settle(result.state, before, actor)
	return result

# Engine outcomes become ledger facts; then due offscreen sites advance.
static func settle(s: Dictionary, before: Dictionary, actor: String) -> void:
	var notes := Chronicle.observe(before, s, actor)
	if notes and Reach.text_ok(s.journal.back() + "\nTable: " + notes, 3000):
		s.journal[-1] = s.journal.back() + "\nTable: " + notes
	Chronicle.advance(s)

func _turn(original: Dictionary, actor: String, action: String, target: String, tile: int) -> Dictionary:
	var s := original.duplicate(true)
	var path := []
	var outcome := ""
	var prose := ""
	var motion := ""
	var who: String = s.party[actor].name
	s.at = s.party[actor].at
	if tile == -1 and action.begins_with("/"):
		s.party[actor].runup = 0
	if tile == -1 and not s.combat and not action.begins_with("/"):
		var interaction := Objects.intent(s,action)
		if interaction:
			return await use_object(s,actor,interaction,action)
	if tile == -1 and action.begins_with("/use "):
		return await use_object(s,actor,action)
	if tile != -1:
		var move := {}
		var fighting: bool = not s.combat.is_empty()
		if action == "/jump":
			move = Party.jump(s,actor,tile,rng)
			motion = "jump"
		elif action == "/climb":
			if tile in Party.climb_options(s,actor):
				move = Party.walk(s,actor,[int(s.at),tile],rng)
				action = "Climb to hex %d" % tile
		elif s.combat:
			move = Party.move(s,actor,tile,rng)
		else:
			var route := Grid.path(s.scene,s.at,tile)
			if route:
				move = Party.walk(s,actor,route,rng)
		if move.is_empty():
			return {}
		if not fighting and s.get("linked", true) and move.path.size() > 1:
			Party.follow(s, actor, [] if motion == "jump" else move.path)
		if s.scene.has("shape"):
			World.reveal(s)
		path = move.path
		outcome = move.outcome
		if action == "/jump":
			action = "Jump to hex %d" % tile
		elif not action.begins_with("Climb to hex "):
			action = "Walk to tile " + str(tile)
		if not outcome:
			outcome = action + "."
	elif action.begins_with("/talk "):
		return await converse(s,actor,action.trim_prefix("/talk "),"Hello")
	elif action.begins_with("/"):
		outcome = await command(s,actor,action)
		action = ""
	else:
		var public := snapshot(s,actor)
		var choices: Array = public.actions
		var tools := {}
		var interactions := {}
		if not s.combat:
			for item in public.interactions:
				tools["walk_to_" + item.id] = item.at
				for verb in item.ops:
					interactions[verb + "_" + item.id] = "/use %s %s" % [item.id,verb]
			choices.append_array(interactions.keys())
			for npc in public.npcs:
				tools["walk_to_" + npc.id] = npc.at
			for prop in public.survey.props:
				tools["walk_to_" + prop.label.to_snake_case()] = prop.at
			for key in public.world.exits:
				tools["walk_to_" + key] = public.world.exits[key]
			if public.world.id == "court" and not s.has("story"):
				tools.walk_to_keeper = s.scene.keeper
				tools.walk_to_gate = s.scene.gate
				if not s.open and not s.inventory:
					tools.walk_to_pearl = s.scene.relic
			choices.append_array(tools.keys())
		var present: bool = not s.combat and s.at == s.scene.keeper
		var op: String = await director.interpret(s,action,target,choices)
		if op in ["jump","climb"]:
			var options: Array = public.jumps.keys() if op == "jump" else public.climbs
			var dest := Director.traversal_target(s.scene,s.at,action,options)
			if dest >= 0:
				return await _turn(original,actor,"/"+op,"",dest)
			return {}
		s.party[actor].runup = 0
		if present and op == "talk" and Chronicle.intent(action) in ["killed","harmed"] and public.npcs:
			op = "attempt"
		if present and public.npcs and op in ["talk","ask"] and not action.to_lower().begins_with("dm:"):
			return await converse(s,actor,public.npcs[0].id,action)
		var success := true
		if op in interactions:
			return await use_object(s,actor,interactions[op],action)
		if op in tools:
			return await _turn(original,actor,action,target,tools[op])
		elif op in choices:
			outcome = await command(s,actor,"/op " + op)
		elif op == "attempt" and not s.combat:
			var decision := await Rulings.adjudicate(s,actor,action,director.models,PRESETS[s.difficulty],rng)
			outcome = decision.text
			success = decision.success
		else:
			if s.combat and op != "ask":
				return {}
			if (s.has("story") or World.public_view(s).id != "court") and op in ["open","talk","take"]:
				op = "ask"
			var resolved := game.resolve(s,op,rng.randi_range(1,20),null,PRESETS[s.difficulty])
			if resolved.is_empty():
				return {}
			s = resolved.state
			outcome = resolved.outcome
		if not outcome.is_empty():
			var narration: String = await director.narrate(s,action,outcome)
			if narration:
				prose = "\n" + ("Keeper: " if op == "talk" else "DM: ") + narration
				if success:
					var change := await Rulings.extract(s,actor,op,narration,director.models)
					if change:
						prose += "\nTable: " + change
					if s.has("story"):
						var discovered := await World.discover_mentioned_place(s, narration, action, director.models)
						if discovered:
							Residents.register_resident(s, discovered.id, discovered.spec)
							prose += "\nTable: New route opened — %s is now accessible from %s." % [discovered.spec.name, discovered.via]
			elif director.models:
				prose = "\nNarration unavailable."
			if success and op == "attempt":
				var consequence := await Chronicle.propose(s, actor, action, narration, director.models)
				if consequence:
					prose += "\nTable: " + consequence
	if outcome.is_empty():
		return {}
	var entry := (who + ": " + action + "\n" if action else "") + "Table: " + outcome + prose
	if not push_entry(s,entry):
		return {}
	return {"state":s,"path":path,"motion":motion}

func converse(s: Dictionary, actor: String, id: String, action: String) -> Dictionary:
	var reply := await Residents.talk(s,actor,id,action,director.models)
	if not reply:
		return {}
	var line := "%s: %s\n%s: %s" % [s.party[actor].name,action,s.residents[id].name,reply]
	if s.has("story"):
		var discovered := await World.discover_mentioned_place(s, reply, action, director.models)
		if discovered:
			Residents.register_resident(s, discovered.id, discovered.spec)
			line += "\nTable: New route opened — %s is now accessible from %s." % [discovered.spec.name, discovered.via]
	if not push_entry(s,line):
		return {}
	return {"state":s,"path":[]}

static func push_entry(s: Dictionary, text: String) -> bool:
	if not Reach.text_ok(text,3000):
		return false
	s.turn += 1
	s.journal.append(text)
	return true

func ai_turn(s, actor: String) -> bool:
	var before := Chronicle.digest(s) if s.has("chronicle") else {}
	var ok := await _ai_turn(s, actor)
	if ok and before:
		settle(s, before, actor)
	return ok

func _ai_turn(s, actor: String) -> bool:
	var pc = s.party[actor]
	var move_note := ""
	var plan := {"move": -1, "op": "", "say": "I'll stay close."}
	if s.combat:
		plan = Party.plan_ai_turn(s, actor)
		if plan.move >= 0:
			var moved := Party.move(s, actor, plan.move, rng)
			if moved:
				if moved.get("ended_turn",false):
					return push_entry(s,"Table: " + moved.outcome)
				move_note = moved.outcome + " "
	var choices := Party.actions(s,actor)
	if not s.combat:
		choices = ["follow","scout"]
	if choices.is_empty():
		return false
	var op: String = plan.op if plan.op in choices else ("attack" if "attack" in choices else choices[0])
	var speech: String = plan.say
	if director.models:
		var intent := Party.foe_intent(s) if s.combat else {}
		var tactical := "Flanking: %s, Cover: %s, Foe intent: %s, Suggested: %s" % [
			Party.flanking(s,actor), Party.has_cover(s,int(pc.at)), intent.get("title","none"), op]
		var proposal = await director.models.structured("""Choose a single action for this companion and one short line of in-character dialogue. Stabilize downed allies, flank or use cover, and counter telegraphed enemy moves. Only flee in danger of defeat. Do not claim an outcome. Return {"op":"choice","say":"sentence"}.
Adventurer: %s
Choices: %s
Tactics: %s
Scene: %s
Combat: %s
Distance: %d, range: %d
Recent events: %s""" % [JSON.stringify(pc), choices, tactical, World.public_view(s).name + " " + s.get("guide",""), JSON.stringify(s.combat), Party.distance(s,actor),Party.attack_range(s,actor),s.journal.slice(-3)])
		if proposal.get("op") in choices:
			op = proposal.op
		if Reach.text_ok(proposal.get("say"),200):
			speech = proposal.say.split("\n")[0]
	var outcome := ""
	if s.combat:
		outcome = move_note + Party.resolve(s,actor,op,rng)
	else:
		var exits: Dictionary = World.public_view(s).exits
		var destination: int = exits.values()[0] if op == "scout" and exits else s.at
		var move := game.resolve(s,"move",1,destination)
		if not move.is_empty():
			pc.at = move.state.at
			outcome = pc.name + " moves to tile " + str(pc.at) + "."
	if outcome.is_empty():
		return false
	return push_entry(s,pc.name + ": " + speech + "\nTable: " + outcome)

# Creative mode replaces only the final descriptive line. The already
# committed roll, inventory and spatial effects remain binding on this branch.
func revise(original: Dictionary, request: String) -> Dictionary:
	var entry: String = original.journal.back()
	var index := entry.rfind("\nDM: ")
	if index == -1:
		index = entry.rfind("\nKeeper: ")
	if index == -1:
		return {}
	var end := entry.find("\n",index+1)
	if end == -1:
		end = entry.length()
	var prefix := entry.left(index)
	var replacement := request.trim_prefix("/edit ").strip_edges()
	var s := original.duplicate(true)
	if request == "/regenerate":
		if not director.models:
			return {}
		var ruling := prefix.find("\nTable: ")
		if ruling == -1:
			return {}
		s.journal.pop_back()
		replacement = await director.narrate(s,prefix.left(ruling),prefix.substr(ruling+8))
		s.journal.append(entry)
	if not Reach.text_ok(replacement,1200) or "\n" in replacement:
		return {}
	var revised := entry.left(entry.find(": ",index)+2) + replacement + entry.substr(end)
	if not Reach.text_ok(revised,3000):
		return {}
	s.journal[-1] = revised
	return {"state":s,"path":[]}

static func apply_loom(original: Dictionary, replacement: String) -> Dictionary:
	replacement = replacement.strip_edges().replace("\n", " ").replace("\r", " ")
	if not Reach.text_ok(replacement, 1200) or original.get("journal", []).is_empty():
		return {}
	var entry: String = original.journal.back()
	var index := entry.rfind("\nDM: ")
	if index == -1:
		index = entry.rfind("\nKeeper: ")
	var revised := ""
	if index >= 0:
		var end := entry.find("\n", index + 1)
		if end == -1:
			end = entry.length()
		revised = entry.left(entry.find(": ", index) + 2) + replacement + entry.substr(end)
	else:
		revised = entry + "\nDM: " + replacement
	if not Reach.text_ok(revised, 3000):
		return {}
	var s := original.duplicate(true)
	s.journal[-1] = revised
	return {"state": s, "path": []}
