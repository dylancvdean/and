extends RefCounted

const Grid = preload("res://game/board.gd")
const Party = preload("res://game/party.gd")
const Character = preload("res://rules/fifth_character.gd")
const KINDS = {
	"cache":["Ironbound strongbox","search","A battered supply chest banded in rusted iron sits half-buried in the earth."],
	"shrine":["Waystone altar","offer","A weathered offering hollow is carved into the mossy altar stone."],
	"fire":["Ashen brazier","kindle","Charred timber and dry resin rest inside an iron watch-brazier."],
	"ruin":["Runed archway","decipher","Chiseled elder runes climb the cracked keystone of an ancient arch."],
	"tree":["Bitterthorn bough","gather","Tart golden berries cling to the gnarled upper branches."],
	"crystal":["Aether seam","extract","A jagged vein of pale resonance-stone juts from the rock."],
	"tent":["Sellsword's pavilion","shelter","Staked oilcloth and wool blankets offer dry cover from the wind."]
}
const DONE = {"cache":"Looted strongbox","shrine":"Consecrated altar","fire":"Lit brazier","ruin":"Deciphered arch","tree":"Stripped bough","crystal":"Quarried seam","tent":"Rested camp"}
const NUMBER = 16

# Expand only fresh scenes. Existing boards retain their exact footprints.
static func expand(scene: Dictionary, shape: int):
	scene.shape = shape
	var tiles := range(108,Grid.count(scene))
	tiles.shuffle()
	var reachable := Grid.distances(scene,56)
	for tile in tiles:
		if scene.rocks.size() >= 26:
			break
		if tile not in reachable:
			continue
		var after := Grid.distances(scene,56,[tile])
		if after.size() == reachable.size()-1:
			scene.rocks.append(tile)
			reachable = after

static func populate(scene:Dictionary,place:Dictionary):
	if not scene.has("shape") or place.has("features"):
		return
	var available := Grid.distances(scene,56)
	var tiles := available.keys().filter(func(t): return t >= 108 and t not in [scene.gate,scene.keeper,scene.relic])
	tiles.shuffle()
	var kinds := KINDS.keys() + KINDS.keys() + ["crystal","cache"]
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
	var kinds := KINDS.keys() + KINDS.keys() + ["crystal","cache"]
	for item in items:
		if not item is Dictionary or item.size()!=3 or item.get("kind") not in kinds or not item.get("used") is bool:
			return false
		if not Grid.cell(item.get("at"),Grid.count(scene)) or item.at < 108 or item.at in used or int(item.at) not in reachable:
			return false
		used.append(item.at)
		kinds.erase(item.kind)
	return true

static func balance(s:Dictionary) -> int:
	var total := 0
	for place in s.world.places.values():
		for item in place.get("features",[]):
			if item.used:
				total += {"shrine":-1,"crystal":1,"cache":1}.get(item.kind,0)
	return total

static func props(s:Dictionary) -> Array:
	var result := []
	for f in s.world.places[s.world.id].get("features",[]):
		result.append({"id":"site_"+str(f.at),"at":f.at,"kind":f.kind,"lit":f.used,"asset":"",
			"label":DONE[f.kind] if f.used else KINDS[f.kind][0]})
	return result

static func actions(s:Dictionary) -> Array:
	var items := props(s)
	for item in items:
		item.ops = ["inspect"]
		if not item.lit and (item.kind != "shrine" or balance(s)>0):
			item.ops.push_front(KINDS[item.kind][1])
	return items

static func resolve(s:Dictionary,item:Dictionary,op:String,actor := "",rng: RandomNumberGenerator = null) -> String:
	for f in s.world.places[s.world.id].features:
		if f.at != item.at:
			continue
		if op == "inspect":
			return "You have already visited this spot. " + DONE[f.kind] + "." if f.used else KINDS[f.kind][2]
		if f.used or op != KINDS[f.kind][1] or (f.kind == "shrine" and balance(s)<1):
			return ""
		f.used = true
		var pc: Dictionary = s.party[actor] if actor in s.party else {}
		match f.kind:
			"crystal":
				return "You pry free a crystal shard. A nearby offering stone might accept it."
			"cache":
				var extra := ""
				if pc:
					var loot: String = Party.ANTITOXIN if int(f.at) % 2 == 0 else Party.SMOKE
					if pc.inventory.count(loot) < 4:
						pc.inventory.append(loot)
						extra = " Beneath the waxed cloth, %s also tucks away a %s." % [pc.name, loot.to_lower()]
				return "You recover a crystal shard. A nearby offering stone might accept it." + extra
			"ruin":
				var npc = s.residents[{"court":"keeper","quay":"pilot","archive":"archivist","fen":"tender"}[s.world.id]]
				var lore := "A recent inscription bears %s’s mark. “%s”" % [npc.name,npc.goal]
				if pc and rng:
					var skill := "arcana" if "arcana" in pc.skills else "history"
					var check := Character.check(pc, skill, 11, rng)
					if check.success:
						if "Blessed" not in pc.conditions:
							pc.conditions.append("Blessed")
						lore += " %s deciphers the marginalia (%s) and gains a spark of insight (Blessed)." % [pc.name, check.report]
					else:
						lore += " The older glyphs resist translation (%s)." % check.report
				return lore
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
					return "The stone absorbs a shard and hums with pale warmth. " + effect + "focus." + suffix
				if f.kind == "fire":
					return "The tinder catches in a bright ring of sparks. " + effect + "focus."
				if f.kind == "tree":
					var cure_note := " The sharp citrus peel purges poison." if cured else ""
					return "You share crisp orchard fruit from the high boughs. " + effect + "HP." + cure_note
				var die_note := " Rested travelers recover a Hit Die." if dice_restored else ""
				return "You shelter beneath the canvas out of the wind. " + effect + "HP." + die_note
	return ""
