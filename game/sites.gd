extends RefCounted

const Grid = preload("res://game/board.gd")
const Party = preload("res://game/party.gd")
const Rules = preload("res://rules/fifth.gd")
const Character = preload("res://rules/fifth_character.gd")
const Architect = preload("res://engine/architect.gd")
const Quests = preload("res://game/quests.gd")
const People = preload("res://game/people.gd")
const Stories = preload("res://game/stories.gd")

const KINDS = {
	# Core 13 landmarks
	"cache":["Ironbound strongbox","search","A battered supply chest banded in rusted iron sits half-buried in the earth."],
	"shrine":["Waystone altar","offer","A weathered offering hollow is carved into the mossy altar stone."],
	"fire":["Ashen brazier","kindle","Charred timber and dry resin rest inside an iron watch-brazier."],
	"ruin":["Runed archway","decipher","Chiseled elder runes climb the cracked keystone of an ancient arch."],
	"tree":["Bitterthorn bough","gather","Tart golden berries cling to the gnarled upper branches."],
	"crystal":["Aether seam","extract","A jagged vein of pale resonance-stone juts from the rock."],
	"tent":["Sellsword's pavilion","shelter","Staked oilcloth and wool blankets offer dry cover from the wind."],
	"trap":["Iron snare","disarm","A rusted bear-snare and tripwire lie half-hidden beneath dead leaves."],
	"locked":["Chain-bound vault","unlock","A heavy iron coffer sealed with a corroded ward-lock."],
	"fallen":["Fallen scout","examine","A tattered cloak and cracked buckler mark where a traveler fell."],
	"spring":["Whispering well","drink","Clear cold water wells up inside a ring of carved fieldstone."],
	"secret":["Loose flagstone","uncover","A faint draft and odd chisel marks betray a hollow beneath the stone."],
	"banner":["Tattered standard","claim","A weathered war-banner leans from a cairn of river stones."],
	# Tavern & Town (8)
	"bar_counter":["Taproom bar","drink","Pewter tankards and a steaming cauldron of spiced broth line the scarred oak counter."],
	"hearth":["Roaring hearth","warm","Oak logs crackle inside the broad stone fireplace, throwing tallow-scented heat."],
	"notice_board":["Bounty board","read","Pinned writs, charcoal sketches, and wax-sealed bounties cover the timber board."],
	"keg_rack":["Ale keg rack","tap","Iron-hooped oak casks sit stacked along a timber cradle."],
	"chandelier":["Iron chandelier","light","A wrought-iron candle ring hangs low on rusted chains."],
	"bedroll":["Traveler's bedroll","rest","Rolled wool blankets and a dry oilcloth sit tucked out of the draft."],
	"cellar_door":["Cellar trapdoor","pry","A heavy iron-ringed floor hatch leads down into damp darkness."],
	"hanging_sign":["Painted inn-sign","study","A creaking timber sign bears faded guild crests and tallies."],
	# Dungeon & Crypt (8)
	"sarcophagus":["Stone sarcophagus","unseal","A cracked funerary lid bears worn heraldry and dried wax seals."],
	"iron_maiden":["Iron maiden","search","A spiked iron torture cage stands slightly ajar in the gloom."],
	"bone_pile":["Ossuary bone-pile","rummage","Bleached skulls and cracked ribs lie heaped beside tarnished trinkets."],
	"portcullis":["Rusted portcullis","lift","Heavy iron bars hang half-lowered across a narrow stone arch."],
	"lever":["Iron floor lever","pull","A counterweighted iron switch protrudes from a slotted stone plinth."],
	"brazier_urn":["Incense brazier","kindle","A tripod bronze bowl holds bitter resin and unlit coals."],
	"gibbet":["Hanging gibbet","search","An iron cage sways on rusted links, holding tattered travel gear."],
	"blood_altar":["Crimson altar","commune","Darkened runes ring a shallow stone basin stained with old offerings."],
	# Arcane & Library (7)
	"bookshelf":["Towering bookshelf","read","Leather-bound ledgers and brittle folios pack the warped oak shelves."],
	"lectern":["Chained lectern","decipher","An iron-clasped grimoire lies open on a carved reading stand."],
	"alchemy_table":["Alchemist's bench","brew","Glass retorts, dried bitterthorn, and stoppered phials crowd the stained bench."],
	"orrery":["Brass orrery","study","Interlocking bronze rings turn slowly around a dull amber sphere."],
	"mirror":["Silvered mirror","peer","A tarnished standing glass reflects the room with an eerie, lagging shimmer."],
	"runic_circle":["Runic ward-circle","invoke","Chalked and inlaid sigils hum faintly across the flagstones."],
	"scroll_rack":["Scroll cabinet","search","Wax-sealed parchment tubes fill narrow cedar pigeonholes."],
	# Forge & Armory (6)
	"anvil_block":["Horned anvil","temper","A scarred steel anvil sits bolted to an iron-banded oak stump."],
	"weapon_rack":["Armory rack","salvage","Salt-pitted halberds, longswords, and dented shields lean in a timber frame."],
	"armor_stand":["Plate harness","inspect_gear","A half-assembled steel cuirass and helm rest on an oak cross-stand."],
	"quench_trough":["Quench trough","cool","Steaming mineral water fills a soot-blackened iron trough."],
	"furnace":["Smelting furnace","stoke","Red coals pulse behind the iron grate of a brick forge-chimney."],
	"ore_cart":["Iron ore-cart","search","A derailed minecart brims with dark ore and glinting quartz."],
	# Harbor, Market & Wilds (15)
	"mooring_post":["Mooring bollard","salvage","A tarred timber post wrapped in wet hawser and rusted chain."],
	"rowboat":["Beached skiff","search","A weathered clinker-built boat rests half-pulled onto the stones."],
	"lantern_post":["Harbor lantern","kindle","A tall wrought-iron lamp-post sways in the sea-draft."],
	"merchant_cart":["Merchant wagon","search","A canvas-topped trade cart sits abandoned with lashed crates."],
	"gallows":["Weathered gallows","examine","A creaking timber frame stands silhouetted against the fog."],
	"standing_stone":["Carved menhir","decipher","A tall mossy monolith etched with spiral tide-runes."],
	"mushroom_ring":["Luminous fungi","forage","Pale blue-capped toadstools glow softly in a damp ring."],
	"hollow_stump":["Hollow oak stump","search","A mossy dead stump hides a dry cavity beneath its roots."],
	"spider_nest":["Silken nest","clear","Thick grey webbing blankets a cluster of pale egg-sacs."],
	"totem":["Bone totem","commune","Bound driftwood, skulls, and iron charms rattle in the wind."],
	"grave_marker":["Weathered headstone","read","A leaning slate marker bears half-eroded names and dates."],
	"camp_cauldron":["Iron cauldron","drink","A blackened kettle simmers with herbed trail-broth over low coals."],
	"bell_frame":["Signal bell","ring","A cracked bronze bell hangs from a heavy timber crossbeam."],
	"statue":["Weathered effigy","study","A mossy stone knight grips a chipped broadsword."],
	"fountain":["Stone fountain","drink","Clear water trickles from a carved basin into a mossy pool."],
	"sundial":["Brass sundial","study","A verdigris-stained dial marks forgotten hours on a cracked plinth."]
}
const DONE = {
	"cache":"Looted strongbox","shrine":"Consecrated altar","fire":"Lit brazier",
	"ruin":"Deciphered arch","tree":"Stripped bough","crystal":"Quarried seam",
	"tent":"Rested camp","trap":"Sprung snare","locked":"Opened vault",
	"fallen":"Searched remains","spring":"Still well","secret":"Uncovered cache",
	"banner":"Claimed standard",
	"bar_counter":"Empty tankards","hearth":"Stoked hearth","notice_board":"Read bounties",
	"keg_rack":"Tapped kegs","chandelier":"Lit chandelier","bedroll":"Rested bedroll",
	"cellar_door":"Pried trapdoor","hanging_sign":"Studied sign",
	"sarcophagus":"Unsealed tomb","iron_maiden":"Searched cage","bone_pile":"Rummaged bones",
	"portcullis":"Raised portcullis","lever":"Pulled lever","brazier_urn":"Lit urn",
	"gibbet":"Searched gibbet","blood_altar":"Hushed altar",
	"bookshelf":"Searched shelves","lectern":"Deciphered tome","alchemy_table":"Brewed draught",
	"orrery":"Aligned orrery","mirror":"Clouded mirror","runic_circle":"Spent ward",
	"scroll_rack":"Searched scrolls",
	"anvil_block":"Tempered steel","weapon_rack":"Salvaged rack","armor_stand":"Checked harness",
	"quench_trough":"Cooled trough","furnace":"Stoked furnace","ore_cart":"Sorted ore",
	"mooring_post":"Stripped bollard","rowboat":"Searched skiff","lantern_post":"Lit lantern",
	"merchant_cart":"Searched wagon","gallows":"Examined gallows","standing_stone":"Read menhir",
	"mushroom_ring":"Foraged fungi","hollow_stump":"Emptied stump","spider_nest":"Cleared web",
	"totem":"Hushed totem","grave_marker":"Read epitaph","camp_cauldron":"Emptied kettle",
	"bell_frame":"Rung bell","statue":"Studied effigy","fountain":"Still basin","sundial":"Read sundial"
}
const BIOME_NAMES = {
	"grove": {
		"cache":"Reliquary coffer","shrine":"Barrow waystone","ruin":"Oath-stone arch",
		"trap":"Mire snare","locked":"Moss-locked chest","fallen":"Fallen vanguard",
		"spring":"Whispering well","secret":"Hollow cairn","banner":"Drowned standard"
	},
	"ember": {
		"cache":"Dwarven lockbox","shrine":"Forge altar","fire":"Slag brazier",
		"ruin":"Khaz-Vorn relief","tree":"Ash-root","crystal":"Ember vein",
		"trap":"Steam-vent trap","locked":"Rune-sealed vault","fallen":"Fallen delver",
		"spring":"Thermal basin","secret":"False basalt slab","banner":"Broken anvil"
	},
	"frost": {
		"cache":"Frostbound coffer","shrine":"Winter cairn","fire":"Signal brazier",
		"ruin":"Runed lintel","tree":"Frostberry bough","crystal":"Rime crystal",
		"trap":"Ice pitfall","locked":"Chain-bound chest","fallen":"Frozen courier",
		"spring":"Hot spring","secret":"Drift-hidden cache","banner":"Fallen bell-clapper"
	}
}
const SECRET_LORE = {
	"grove": [
		"A waterlogged muster roll lists Ser Gareth's brother among King Aldric's drowned vanguard.",
		"Chalk tallies inside the stone mark every new moon since the iron seal on Aldric's tomb was pried loose from within.",
		"A rusted crown-penny wrapped in bog-linen bears the mark of Old Ysolde's coven."
	],
	"ember": [
		"A smith's tally-slate proves Khaz-Vorn's living rune-anvil still beats beneath the lowest slag-grate.",
		"A wax-sealed guild contract reveals Master Corvus hired sellswords to collapse the rival shaft.",
		"Burned cult prayers name the Ember Maw as a bound fire-spirit feeding on dwarven steel."
	],
	"frost": [
		"A frost-stiff watch log records the castle bells tolling only when the glacier shifts toward the pass.",
		"A broken signet ring matches Lady Freya's crest—dropped by someone fleeing the Hoarfrost Hall in haste.",
		"Carved tallies warn that whatever stalks the watchtower shuns consecrated fire and silver."
	],
	"default": [
		"A waterproofed pilot's note maps an unmarked deep-water channel past the outer shoals.",
		"Stolen guild tallies show both factions quietly paying the same river-runners after dusk.",
		"An etched brass token bears the survey-master's cipher for the old bell-schedule."
	]
}
const TAVERN_NAMES = {
	"cache":"Quartermaster's crate","shrine":"Hearth-shrine","fire":"Roaring hearth",
	"ruin":"Notice board","tree":"Hanging herb rack","crystal":"Curio shelf",
	"tent":"Hearthside alcove","trap":"Loose floorboard","locked":"Cellar strongbox",
	"fallen":"Wounded road-scout","spring":"Taproom bar","secret":"Corner booth whispers",
	"banner":"War-map table"
}
const TAVERN_DONE = {
	"cache":"Searched crate","shrine":"Lit hearth-shrine","fire":"Stoked hearth",
	"ruin":"Read notices","tree":"Picked herbs","crystal":"Cleared shelf",
	"tent":"Rested alcove","trap":"Checked boards","locked":"Opened strongbox",
	"fallen":"Tended scout","spring":"Empty tankards","secret":"Overheard rumor",
	"banner":"Studied map"
}
const TAVERN_INSPECT = {
	"cache":"A stenciled travel crate left beside the cellar stairs.",
	"shrine":"A soot-darkened traveler's niche set into the chimney breast.",
	"fire":"Oak logs crackle inside the broad stone fireplace.",
	"ruin":"Pinned writs, charcoal sketches, and faded bounties cover the timber board.",
	"tree":"Bundles of dried bitterthorn and rosemary dangle from the rafters.",
	"crystal":"Oddities bartered by passing delvers glitter on a dusty wall shelf.",
	"tent":"A high-backed wooden bench tucked out of the draft.",
	"trap":"A warped oak plank hides a shallow smuggling hollow beneath.",
	"locked":"A banded iron footlocker chained beneath the stairs.",
	"fallen":"A mud-splattered scout nurses a bandaged arm in the corner.",
	"spring":"Pewter tankards and a steaming cauldron of spiced stew line the bar.",
	"secret":"Two hooded patrons speak in low tones behind a tall settle.",
	"banner":"A scarred oak table weighted down with charcoal maps and iron tokens."
}
const NUMBER = 16

# Expand only fresh scenes. Existing boards retain their exact footprints.
static func _shuffle(items: Array, rng: RandomNumberGenerator) -> void:
	if not rng:
		items.shuffle()
		return
	for i in range(items.size()-1,0,-1):
		var j := rng.randi_range(0,i)
		var item = items[i]
		items[i] = items[j]
		items[j] = item

static func expand(scene: Dictionary, shape: int, obstacle_limit := 26, rng: RandomNumberGenerator = null):
	scene.shape = shape
	var reserved := Grid.perimeter_tiles(scene)
	var tiles := range(108,Grid.count(scene))
	_shuffle(tiles,rng)
	var reachable := Grid.distances(scene,56)
	for tile in tiles:
		if scene.rocks.size() >= obstacle_limit:
			break
		if tile in reserved or tile not in reachable:
			continue
		var after := Grid.distances(scene,56,[tile])
		if after.size() == reachable.size()-1:
			scene.rocks.append(tile)
			reachable = after

static func populate(scene:Dictionary,place:Dictionary,bp = {}, rng: RandomNumberGenerator = null):
	if not scene.has("shape") or place.has("features"):
		return
	var reserved := [scene.gate,scene.keeper,scene.relic] + Grid.perimeter_tiles(scene)
	var available := Grid.distances(scene,56)
	var tiles := available.keys().filter(func(t): return t >= 108 and t not in reserved)
	_shuffle(tiles,rng)
	var kinds: Array
	if bp is Dictionary and not bp.is_empty():
		kinds = Architect.feature_kinds(bp)
	elif bp is bool and bp:
		kinds = Architect.feature_kinds({"archetype":"tavern"})
	else:
		kinds = KINDS.keys() + ["crystal","cache","trap"]
	_shuffle(kinds,rng)
	var chosen := []
	var spare := []
	# Spread points of interest across distant branches.
	for kind in kinds:
		if not tiles:
			tiles = spare
			spare = []
		if not tiles:
			break
		var tile: int = tiles.pop_back()
		chosen.append({"kind":kind,"at":tile,"used":false})
		var near := Grid.distances(scene,tile,[],3)
		spare.append_array(tiles.filter(func(t): return t in near))
		tiles = tiles.filter(func(t): return t not in near)
	place.features = chosen

static func valid(scene:Dictionary,place:Dictionary) -> bool:
	if not scene.has("shape"):
		return not place.has("features")
	var items = place.get("features")
	if not items is Array or items.size() < 6 or items.size() > NUMBER:
		return false
	var reachable := Grid.distances(scene,56)
	var used := [scene.keeper,scene.gate,scene.relic]
	for item in items:
		if not item is Dictionary or item.size() != (4 if item.has("lore") else 3) or item.get("kind") not in KINDS or not item.get("used") is bool:
			return false
		if item.has("lore") and (not item.used or not item.lore is String or item.lore.is_empty() or item.lore.length() > 500):
			return false
		if not Grid.cell(item.get("at"),Grid.count(scene)) or item.at < 108 or item.at in used or int(item.at) not in reachable:
			return false
		used.append(item.at)
	return true

static func balance(s:Dictionary) -> int:
	var total := 0
	for place in s.world.places.values():
		for item in place.get("features",[]):
			if item.used:
				total += {"shrine":-1,"crystal":1,"cache":1}.get(item.kind,0)
	return total

static func _is_tavern(s: Dictionary) -> bool:
	return _blueprint(s).get("archetype","") == "tavern"

static func _blueprint(s: Dictionary) -> Dictionary:
	if s.get("world") is Dictionary and s.world.get("places") is Dictionary and s.world.id in s.world.places:
		var bp = s.world.places[s.world.id].get("blueprint", {})
		if bp is Dictionary and not bp.is_empty():
			return bp
	if s.has("story") and Stories.is_authored(s.story) and s.get("world",{}).get("id") == "court":
		return Architect.DEFAULTS.tavern
	return {}

static func _label(s: Dictionary, kind: String, used: bool) -> String:
	var bp := _blueprint(s)
	if used:
		return TAVERN_DONE.get(kind, DONE[kind]) if bp.get("archetype","") == "tavern" else DONE[kind]
	var arch_label := Architect.prop_name(bp, kind)
	if arch_label:
		return arch_label
	var biome: String = s.story.biome if Stories.is_authored(s.get("story",{})) else ""
	var custom: Dictionary = BIOME_NAMES.get(biome, {})
	return custom.get(kind, KINDS[kind][0])

static func _secret_line(s: Dictionary, tile: int) -> String:
	var seeded: Array = s.get("secrets", {}).get("clues", []) if s.get("secrets") is Dictionary else []
	if not seeded.is_empty():
		var clue = seeded[int(tile) % seeded.size()]
		if clue is String and not clue.strip_edges().is_empty():
			return clue.replace("\n"," ").replace("\r"," ").strip_edges().left(500)
	var story: Dictionary = s.get("story", {}) if s.get("story") is Dictionary else {}
	var title: String = str(story.get("title", "")).strip_edges()
	var biome: String = str(story.get("biome", "default"))
	if title.is_empty() or Stories.is_authored(story):
		var lines: Array = SECRET_LORE.get(biome, SECRET_LORE.default)
		return lines[int(tile) % lines.size()]
	var generic := [
		"A dog-eared ledger links a local patron to the deeper stakes behind %s." % title,
		"Margin notes sketched in faded ink chart a hidden approach tied to %s." % title,
		"A half-burned dispatch warns that rival agents are already moving on %s." % title
	]
	return generic[int(tile) % generic.size()]

static func _reveal(s: Dictionary, feature: Dictionary) -> String:
	feature.lore = _secret_line(s, int(feature.at))
	return feature.lore

static func discovered_lore(s: Dictionary) -> Array:
	var found := []
	if not s.get("world") is Dictionary or not s.world.get("places") is Dictionary:
		return found
	var place_ids: Array = s.world.places.keys()
	place_ids.sort()
	for pid in place_ids:
		var place: Dictionary = s.world.places[pid]
		for f in place.get("features", []):
			# Old saves can contain consumed but failed searches. Only recall
			# actual disclosures, never reconstruct them from current secrets.
			if f.has("lore") and f.lore not in found:
				found.append(f.lore)
	return found

static func discovered_count(s: Dictionary) -> Dictionary:
	var features: Array = s.world.places[s.world.id].get("features", []) if s.get("world") is Dictionary and s.world.get("places") is Dictionary and s.world.id in s.world.places else []
	var done := 0
	for f in features:
		if f.used:
			done += 1
	return {"done": done, "total": features.size()}

static func _best_skill(pc: Dictionary, a: String, b: String) -> String:
	if a in pc.skills:
		return a
	if b in pc.skills:
		return b
	var ma := Character.modifier(pc.abilities, Character.SKILLS[a])
	var mb := Character.modifier(pc.abilities, Character.SKILLS[b])
	return a if ma >= mb else b

static func props(s:Dictionary) -> Array:
	var result := []
	for f in s.world.places[s.world.id].get("features",[]):
		result.append({"id":"site_"+str(f.at),"at":f.at,"kind":f.kind,"lit":f.used,"asset":"",
			"label":_label(s, f.kind, f.used)})
	return result

static func actions(s:Dictionary) -> Array:
	var items := props(s)
	for item in items:
		item.ops = ["inspect"]
		if not item.lit and (item.kind != "shrine" or balance(s)>0):
			item.ops.push_front(KINDS[item.kind][1])
	return items

static func _give_supply(s: Dictionary, actor: String, tile: int, rare := false) -> String:
	if actor not in Party.local(s):
		return ""
	var loot: String
	if rare:
		loot = Party.OIL if int(tile) % 2 == 0 else Party.PHIAL
	else:
		loot = Party.ANTITOXIN if int(tile) % 2 == 0 else Party.SMOKE
	if Party.supply_count(s,actor,loot) < 4:
		Party.give_supply(s,actor,loot)
		return loot
	return ""

static func resolve(s:Dictionary,item:Dictionary,op:String,actor := "",rng: RandomNumberGenerator = null) -> String:
	for f in s.world.places[s.world.id].features:
		if f.at != item.at:
			continue
		if op == "inspect":
			if _is_tavern(s):
				return "You have already checked this corner. " + TAVERN_DONE.get(f.kind, DONE[f.kind]) + "." if f.used else TAVERN_INSPECT.get(f.kind, KINDS[f.kind][2])
			return "You have already visited this spot. " + DONE[f.kind] + "." if f.used else KINDS[f.kind][2]
		if f.used or op != KINDS[f.kind][1] or (f.kind == "shrine" and balance(s)<1):
			return ""
		f.used = true
		var present := Party.local(s)
		var pc: Dictionary = present.get(actor,{})
		var roll_rng := rng if rng else RandomNumberGenerator.new()
		match f.kind:
			"crystal":
				return "You pry free a crystal shard. A nearby offering altar might accept it."
			"cache":
				var extra := ""
				var loot := _give_supply(s,actor, int(f.at))
				if loot:
					extra = " Beneath the waxed cloth, %s also tucks away a %s." % [pc.name, loot.to_lower()]
				return "You recover a crystal shard. A nearby offering altar might accept it." + extra
			"ruin":
				var id := People.current(s,s.world.id)
				var npc: Dictionary = s.residents[id] if People.on_duty(s,id) else {"name":"a wanderer","goal":"Keep moving."}
				var lore := "A recent inscription bears %s’s mark. “%s”" % [npc.name,npc.goal]
				if pc and rng:
					var skill := _best_skill(pc, "arcana", "history")
					var check := Character.check(pc, skill, 11, roll_rng)
					if check.success:
						if "Blessed" not in pc.conditions:
							pc.conditions.append("Blessed")
						lore += " %s deciphers the marginalia (%s) and gains a spark of insight (Blessed)." % [pc.name, check.report]
					else:
						lore += " The older glyphs resist translation (%s)." % check.report
				return lore
			"trap":
				if not pc:
					return "You spring the snare safely from a distance with a fallen branch."
				var skill := _best_skill(pc, "sleight of hand", "perception")
				var check := Character.check(pc, skill, 12, roll_rng)
				if check.success:
					var loot := _give_supply(s,actor, int(f.at) + 1)
					var leveled := Party.grant_xp(pc, 25)
					var note := " Salvaged a %s and gained 25 XP." % loot.to_lower() if loot else " Gained 25 XP."
					if leveled:
						note += " %s reaches level %d!" % [pc.name, pc.level]
					return "%s disarms the %s (%s).%s" % [pc.name, _label(s, f.kind, false).to_lower(), check.report, note]
				var save := Character.save(pc, "dex", 12, roll_rng)
				var dmg := Rules.roll(roll_rng, 1, 4)
				if save.success:
					dmg = maxi(1, floori(dmg * 0.5))
				pc.hp = maxi(1, int(pc.hp) - dmg)
				return "The snare snaps shut on %s! (%s; %s) %s takes %d damage." % [pc.name, check.report, save.report, pc.name, dmg]
			"locked":
				if not pc:
					return "You pry open the rusted coffer."
				var skill := _best_skill(pc, "sleight of hand", "athletics")
				var check := Character.check(pc, skill, 13, roll_rng)
				if check.success:
					var loot := _give_supply(s,actor, int(f.at), true)
					var leveled := Party.grant_xp(pc, 40)
					var note := " Inside lies a %s (+40 XP)." % loot.to_lower() if loot else " (+40 XP)."
					if leveled:
						note += " %s reaches level %d!" % [pc.name, pc.level]
					return "%s forces the %s open (%s).%s" % [pc.name, _label(s, f.kind, false).to_lower(), check.report, note]
				f.used = false
				return "%s's tools slip and the ward-lock stays shut (%s)." % [pc.name, check.report]
			"fallen":
				if not pc:
					return _reveal(s, f) + Quests.on_site(s, f.kind, pc)
				var skill := _best_skill(pc, "investigation", "medicine")
				var check := Character.check(pc, skill, 11, roll_rng)
				if not check.success:
					f.used = false
					return "%s finds no clear lead (%s — Failure)." % [pc.name, check.report]
				var secret := _reveal(s, f)
				var qnote := Quests.on_site(s, f.kind, pc)
				var loot := _give_supply(s,actor, int(f.at))
				var extra := " %s recovers a %s (%s)." % [pc.name, loot.to_lower(), check.report] if loot else " (%s)" % check.report
				return "%s %s%s" % [secret, extra, qnote]
			"spring":
				var healed := 0
				var cured := 0
				var pts := Rules.roll(roll_rng, 1, 6) + 2
				for member in present.values():
					var gain := mini(pts, member.max_hp - member.hp)
					member.hp += gain
					healed += gain
					for bad in ["Poisoned", "Frightened"]:
						if bad in member.conditions:
							member.conditions.erase(bad)
							cured += 1
				var bonus := ""
				if pc:
					var skill := _best_skill(pc, "nature", "religion")
					var check := Character.check(pc, skill, 11, roll_rng)
					if check.success:
						if "Blessed" not in pc.conditions:
							pc.conditions.append("Blessed")
						bonus = " %s reads the water's blessing (%s · Blessed)." % [pc.name, check.report]
				var clean := " Afflictions wash away." if cured else ""
				return "Cold mineral water restores %d total HP to the company.%s%s" % [healed, clean, bonus]
			"secret":
				if not pc:
					return "You uncover a hidden niche. " + _reveal(s, f)
				var skill := _best_skill(pc, "perception", "investigation")
				var check := Character.check(pc, skill, 12, roll_rng)
				if check.success:
					var loot := _give_supply(s,actor, int(f.at) + 1, true)
					var leveled := Party.grant_xp(pc, 50)
					var reward := " Found a %s and gained 50 XP." % loot.to_lower() if loot else " Gained 50 XP."
					if leveled:
						reward += " %s reaches level %d!" % [pc.name, pc.level]
					return "%s uncovers a hidden cache (%s)! %s%s" % [pc.name, check.report, _reveal(s, f), reward]
				f.used = false
				return "%s pries at the loose stone, but finds only damp rubble (%s)." % [pc.name, check.report]
			"banner":
				var focus_gain := 0
				for member in present.values():
					var g := mini(1, member.max_focus - member.focus)
					member.focus += g
					focus_gain += g
				var secret := _reveal(s, f)
				var cheer := ""
				if pc:
					var skill := _best_skill(pc, "history", "persuasion")
					var check := Character.check(pc, skill, 11, roll_rng)
					if check.success:
						for member in present.values():
							if "Blessed" not in member.conditions:
								member.conditions.append("Blessed")
						cheer = " %s recalls the standard's oath (%s) — the company is Blessed!" % [pc.name, check.report]
				return "%s The company regains %d focus.%s" % [secret, focus_gain, cheer]
			"fire","tent","shrine","tree":
				var amount := 0
				var slots_restored := 0
				var blessed := 0
				var cured := 0
				var dice_restored := 0
				for member in present.values():
					if f.kind in ["shrine","fire"]:
						var gain := mini(1,member.max_focus-member.focus)
						member.focus += gain
						amount += gain
						if f.kind == "shrine":
							if "Blessed" not in member.conditions:
								member.conditions.append("Blessed")
								blessed += 1
							if member.get("slots",0) < member.get("max_slots",0):
								member.slots += 1
								slots_restored += 1
					else:
						var gain := mini(4,member.max_hp-member.hp)
						member.hp += gain
						amount += gain
						if f.kind == "tree" and "Poisoned" in member.conditions:
							member.conditions.erase("Poisoned")
							cured += 1
						if f.kind == "tent" and member.get("hit_dice",0) < member.get("level",1):
							member.hit_dice += 1
							dice_restored += 1
				var effect := "The company recovers %d " % amount
				if f.kind == "shrine":
					var extras := []
					if blessed:
						extras.append("blesses the company (+1d4 attacks & saves)")
					if slots_restored:
						extras.append("restores %d spell slot%s" % [slots_restored, "s" if slots_restored > 1 else ""])
					var suffix := " It " + " and ".join(extras) + "." if extras else ""
					return "The altar absorbs a shard and hums with pale warmth. " + effect + "focus." + suffix
				if f.kind == "fire":
					return "The brazier catches in a bright ring of sparks. " + effect + "focus."
				if f.kind == "tree":
					var cure_note := " The sharp bitterthorn peel purges poison." if cured else ""
					return "You gather tart berries from the high boughs. " + effect + "HP." + cure_note
				var die_note := " Rested travelers recover a Hit Die." if dice_restored else ""
				return "You shelter beneath the oilcloth out of the wind. " + effect + "HP." + die_note
			"keg_rack","ore_cart","merchant_cart","hollow_stump","rowboat","mooring_post","weapon_rack","armor_stand","scroll_rack":
				var extra := ""
				var loot := _give_supply(s,actor, int(f.at), f.kind in ["weapon_rack","armor_stand","ore_cart"])
				if pc:
					Party.grant_xp(pc, 20)
				if loot:
					extra = " %s recovers a %s (+20 XP)." % [pc.name, loot.to_lower()]
				return "You rummage through the %s and salvage useful gear.%s" % [KINDS[f.kind][0].to_lower(), extra]
			"notice_board","hanging_sign":
				var secret := _reveal(s, f)
				var qnote := Quests.on_site(s, f.kind, pc)
				return "%s%s" % [secret, qnote]
			"bookshelf","lectern","orrery","mirror","standing_stone","sundial","statue","grave_marker":
				if pc:
					var skill := _best_skill(pc, "arcana", "history")
					var check := Character.check(pc, skill, 11, roll_rng)
					if not check.success:
						f.used = false
						return "%s studies the %s but cannot decipher its markings (%s — Failure)." % [pc.name, KINDS[f.kind][0].to_lower(), check.report]
					var secret := _reveal(s, f)
					var qnote := Quests.on_site(s, f.kind, pc)
					if "Blessed" not in pc.conditions:
						pc.conditions.append("Blessed")
					Party.grant_xp(pc, 25)
					return "%s %s pieces together the significance (%s — Success · Blessed, +25 XP).%s" % [secret, pc.name, check.report, qnote]
				var fallback_secret := _reveal(s, f)
				return "%s%s" % [fallback_secret, Quests.on_site(s, f.kind, pc)]
			"bar_counter","hearth","bedroll","camp_cauldron","fountain","quench_trough","chandelier","brazier_urn","lantern_post","furnace":
				var restored := 0
				var focus_gain := 0
				for member in present.values():
					var hg := mini(4, member.max_hp - member.hp)
					member.hp += hg
					restored += hg
					var fg := mini(1, member.max_focus - member.focus)
					member.focus += fg
					focus_gain += fg
					if f.kind in ["fountain","camp_cauldron","bar_counter"] and "Poisoned" in member.conditions:
						member.conditions.erase("Poisoned")
				return "The %s steadies the company (+%d HP, +%d focus)." % [KINDS[f.kind][0].to_lower(), restored, focus_gain]
			"blood_altar","runic_circle","totem","bell_frame","anvil_block":
				var buffed := 0
				for member in present.values():
					var tag := "Sharpened" if f.kind == "anvil_block" else "Blessed"
					if tag not in member.conditions:
						member.conditions.append(tag)
						buffed += 1
					member.focus = mini(member.max_focus, member.focus + 1)
				var effect_name := "steel-keen (Sharpened)" if f.kind == "anvil_block" else "warded (Blessed)"
				return "The %s answers with a low resonance — %d companion(s) stand %s and regain focus." % [KINDS[f.kind][0].to_lower(), buffed, effect_name]
			"cellar_door","sarcophagus","portcullis","lever":
				if f.kind == "cellar_door" and Quests.has_key(s):
					var qnote := Quests.on_site(s, f.kind, pc)
					return "The %s turns cleanly in the rusted lock, swinging the cellar trapdoor wide.%s" % [Quests.ensure(s).key_item, qnote]
				if not pc:
					return "The %s yields with a heavy iron scrape." % KINDS[f.kind][0].to_lower() + Quests.on_site(s, f.kind, pc)
				var skill := _best_skill(pc, "athletics", "sleight of hand")
				var check := Character.check(pc, skill, 12, roll_rng)
				if check.success:
					var loot := _give_supply(s,actor, int(f.at), true)
					Party.grant_xp(pc, 35)
					var reward := " Inside lies a %s (+35 XP)." % loot.to_lower() if loot else " (+35 XP)."
					return "%s works the %s free (%s).%s%s" % [pc.name, KINDS[f.kind][0].to_lower(), check.report, reward, Quests.on_site(s, f.kind, pc)]
				f.used = false
				return "The rusted %s resists %s's leverage (%s). Find a key or try again." % [KINDS[f.kind][0].to_lower(), pc.name, check.report]
			"iron_maiden","gibbet","bone_pile","alchemy_table","mushroom_ring","spider_nest","gallows":
				if not pc:
					return "You carefully clear the %s." % KINDS[f.kind][0].to_lower()
				var skill := _best_skill(pc, "medicine", "nature") if f.kind in ["alchemy_table","mushroom_ring"] else _best_skill(pc, "sleight of hand", "investigation")
				var check := Character.check(pc, skill, 12, roll_rng)
				if check.success:
					var loot := _give_supply(s,actor, int(f.at) + 1, f.kind in ["alchemy_table","mushroom_ring","iron_maiden"])
					Party.grant_xp(pc, 30)
					var reward := " Recovered a %s (+30 XP)." % loot.to_lower() if loot else " (+30 XP)."
					return "%s safely works the %s (%s).%s" % [pc.name, KINDS[f.kind][0].to_lower(), check.report, reward]
				var dmg := Rules.roll(roll_rng, 1, 4)
				pc.hp = maxi(1, int(pc.hp) - dmg)
				return "A sharp hazard inside the %s catches %s (%s) for %d damage!" % [KINDS[f.kind][0].to_lower(), pc.name, check.report, dmg]
	return ""
