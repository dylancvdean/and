extends RefCounted

const Grid = preload("res://game/board.gd")
const Party = preload("res://game/party.gd")
const Rules = preload("res://rules/fifth.gd")
const Character = preload("res://rules/fifth_character.gd")
const Architect = preload("res://engine/architect.gd")

const KINDS = {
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
	"banner":["Tattered standard","claim","A weathered war-banner leans from a cairn of river stones."]
}
const DONE = {
	"cache":"Looted strongbox","shrine":"Consecrated altar","fire":"Lit brazier",
	"ruin":"Deciphered arch","tree":"Stripped bough","crystal":"Quarried seam",
	"tent":"Rested camp","trap":"Sprung snare","locked":"Opened vault",
	"fallen":"Searched remains","spring":"Still well","secret":"Uncovered cache",
	"banner":"Claimed standard"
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
static func expand(scene: Dictionary, shape: int, obstacle_limit := 26):
	scene.shape = shape
	var reserved := Grid.perimeter_tiles(scene)
	var tiles := range(108,Grid.count(scene))
	tiles.shuffle()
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

static func populate(scene:Dictionary,place:Dictionary,bp = {}):
	if not scene.has("shape") or place.has("features"):
		return
	var reserved := [scene.gate,scene.keeper,scene.relic] + Grid.perimeter_tiles(scene)
	var available := Grid.distances(scene,56)
	var tiles := available.keys().filter(func(t): return t >= 108 and t not in reserved)
	tiles.shuffle()
	var kinds: Array
	if bp is Dictionary and not bp.is_empty():
		kinds = Architect.feature_kinds(bp)
	elif bp is bool and bp:
		kinds = Architect.feature_kinds({"archetype":"tavern"})
	else:
		kinds = KINDS.keys() + ["crystal","cache","trap"]
	kinds.shuffle()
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
	if not items is Array or items.size() != NUMBER:
		return false
	var reachable := Grid.distances(scene,56)
	var used := [scene.keeper,scene.gate,scene.relic]
	for item in items:
		if not item is Dictionary or item.size()!=3 or item.get("kind") not in KINDS or not item.get("used") is bool:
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
	return s.has("story") and s.get("world") is Dictionary and s.world.get("id","") == "court"

static func _blueprint(s: Dictionary) -> Dictionary:
	if s.get("world") is Dictionary and s.world.get("places") is Dictionary and s.world.id in s.world.places:
		var bp = s.world.places[s.world.id].get("blueprint", {})
		if bp is Dictionary and not bp.is_empty():
			return bp
	if _is_tavern(s):
		return Architect.DEFAULTS.tavern
	return {}

static func _label(s: Dictionary, kind: String, used: bool) -> String:
	var bp := _blueprint(s)
	if used:
		return TAVERN_DONE[kind] if bp.get("archetype","") == "tavern" else DONE[kind]
	var arch_label := Architect.prop_name(bp, kind)
	if arch_label:
		return arch_label
	var biome: String = s.story.get("biome","") if s.get("story") is Dictionary else ""
	var custom: Dictionary = BIOME_NAMES.get(biome, {})
	return custom.get(kind, KINDS[kind][0])

static func _secret_line(s: Dictionary, tile: int) -> String:
	var biome: String = s.story.get("biome","default") if s.get("story") is Dictionary else "default"
	var lines: Array = SECRET_LORE.get(biome, SECRET_LORE.default)
	return lines[int(tile) % lines.size()]

static func discovered_lore(s: Dictionary) -> Array:
	var found := []
	if not s.get("world") is Dictionary or not s.world.get("places") is Dictionary:
		return found
	var place_ids: Array = s.world.places.keys()
	place_ids.sort()
	for pid in place_ids:
		var place: Dictionary = s.world.places[pid]
		for f in place.get("features", []):
			if f.used and f.kind in ["fallen", "secret", "banner"]:
				var line := _secret_line(s, int(f.at))
				if line not in found:
					found.append(line)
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

static func _give_supply(pc: Dictionary, tile: int, rare := false) -> String:
	if not pc:
		return ""
	var loot: String
	if rare:
		loot = Party.OIL if int(tile) % 2 == 0 else Party.PHIAL
	else:
		loot = Party.ANTITOXIN if int(tile) % 2 == 0 else Party.SMOKE
	if pc.inventory.count(loot) < 4:
		pc.inventory.append(loot)
		return loot
	return ""

static func resolve(s:Dictionary,item:Dictionary,op:String,actor := "",rng: RandomNumberGenerator = null) -> String:
	for f in s.world.places[s.world.id].features:
		if f.at != item.at:
			continue
		if op == "inspect":
			if _is_tavern(s):
				return "You have already checked this corner. " + TAVERN_DONE[f.kind] + "." if f.used else TAVERN_INSPECT[f.kind]
			return "You have already visited this spot. " + DONE[f.kind] + "." if f.used else KINDS[f.kind][2]
		if f.used or op != KINDS[f.kind][1] or (f.kind == "shrine" and balance(s)<1):
			return ""
		f.used = true
		var pc: Dictionary = s.party[actor] if actor in s.party else {}
		var roll_rng := rng if rng else RandomNumberGenerator.new()
		match f.kind:
			"crystal":
				return "You pry free a crystal shard. A nearby offering altar might accept it."
			"cache":
				var extra := ""
				var loot := _give_supply(pc, int(f.at))
				if loot:
					extra = " Beneath the waxed cloth, %s also tucks away a %s." % [pc.name, loot.to_lower()]
				return "You recover a crystal shard. A nearby offering altar might accept it." + extra
			"ruin":
				var npc = s.residents[{"court":"keeper","quay":"pilot","archive":"archivist","fen":"tender"}[s.world.id]]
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
					var loot := _give_supply(pc, int(f.at) + 1)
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
					var loot := _give_supply(pc, int(f.at), true)
					var leveled := Party.grant_xp(pc, 40)
					var note := " Inside lies a %s (+40 XP)." % loot.to_lower() if loot else " (+40 XP)."
					if leveled:
						note += " %s reaches level %d!" % [pc.name, pc.level]
					return "%s forces the %s open (%s).%s" % [pc.name, _label(s, f.kind, false).to_lower(), check.report, note]
				return "%s's tools slip and the ward-lock jams shut (%s)." % [pc.name, check.report]
			"fallen":
				var secret := _secret_line(s, int(f.at))
				if not pc:
					return secret
				var skill := _best_skill(pc, "investigation", "medicine")
				var check := Character.check(pc, skill, 11, roll_rng)
				var loot := _give_supply(pc, int(f.at)) if check.success else ""
				var extra := " %s recovers a %s (%s)." % [pc.name, loot.to_lower(), check.report] if loot else " (%s)" % check.report
				return "%s %s" % [secret, extra]
			"spring":
				var healed := 0
				var cured := 0
				var pts := Rules.roll(roll_rng, 1, 6) + 2
				for member in s.party.values():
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
				var secret := _secret_line(s, int(f.at))
				if not pc:
					return "You uncover a hidden niche. " + secret
				var skill := _best_skill(pc, "perception", "investigation")
				var check := Character.check(pc, skill, 12, roll_rng)
				if check.success:
					var loot := _give_supply(pc, int(f.at) + 1, true)
					var leveled := Party.grant_xp(pc, 50)
					var reward := " Found a %s and gained 50 XP." % loot.to_lower() if loot else " Gained 50 XP."
					if leveled:
						reward += " %s reaches level %d!" % [pc.name, pc.level]
					return "%s uncovers a hidden cache (%s)! %s%s" % [pc.name, check.report, secret, reward]
				return "%s pries at the loose stone, but finds only damp rubble (%s)." % [pc.name, check.report]
			"banner":
				var focus_gain := 0
				for member in s.party.values():
					var g := mini(1, member.max_focus - member.focus)
					member.focus += g
					focus_gain += g
				var secret := _secret_line(s, int(f.at))
				var cheer := ""
				if pc:
					var skill := _best_skill(pc, "history", "persuasion")
					var check := Character.check(pc, skill, 11, roll_rng)
					if check.success:
						for member in s.party.values():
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
				for member in s.party.values():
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
	return ""
