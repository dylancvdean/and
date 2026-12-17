extends RefCounted

const Rules = preload("res://rules/fifth.gd")
const ABILITIES = ["str", "dex", "con", "int", "wis", "cha"]
const SKILLS = {
	"athletics":"str", "acrobatics":"dex", "sleight of hand":"dex", "stealth":"dex",
	"arcana":"int", "history":"int", "investigation":"int", "nature":"int", "religion":"int",
	"animal handling":"wis", "insight":"wis", "medicine":"wis", "perception":"wis", "survival":"wis",
	"deception":"cha", "intimidation":"cha", "performance":"cha", "persuasion":"cha"
}

# Standard array with fixed background bonuses. The adventure supplies the
# role definitions so the mechanics provider can also support custom roles.
static func scores(array: Array, boosts: Dictionary) -> Dictionary:
	var sorted := array.duplicate()
	for value in sorted:
		if not (value is int and value in [8,10,12,13,14,15]):
			return {}
	sorted.sort()
	if sorted != [8,10,12,13,14,15]:
		return {}
	var values := {}
	for i in ABILITIES.size():
		values[ABILITIES[i]] = array[i]
	for ability in boosts:
		if ability not in values or boosts[ability] not in [1,2]:
			return {}
		values[ability] += boosts[ability]
	return values

static func modifier(scores_by_ability: Dictionary, ability: String) -> int:
	return floori((scores_by_ability[ability] - 10) / 2.0)

static func proficiency(level: int) -> int:
	return 2 + floori((level - 1) / 4.0)

static func _test(member: Dictionary, ability: String, trained: bool, dc: int, rng: RandomNumberGenerator, disadvantage: bool, advantage := false, extra := 0, house_crits := false) -> Dictionary:
	var bonus := modifier(member.abilities, ability) + extra
	if trained:
		bonus += proficiency(member.level)
	var drawn := Rules.d20(rng, advantage, disadvantage)
	var result := Rules.check(drawn.die, bonus, dc, house_crits)
	result.report = "%s%s" % [result.report, drawn.note]
	return result

static func check(member: Dictionary, skill: String, dc: int, rng: RandomNumberGenerator, advantage := false, disadvantage := false, house_crits := false) -> Dictionary:
	if skill not in SKILLS:
		return {}
	var dis: bool = disadvantage or "Poisoned" in member.conditions or "Frightened" in member.conditions
	var expertise := proficiency(member.level) if member.role == "Rogue" and member.level >= 6 and skill in ["stealth","sleight of hand"] and skill in member.skills else 0
	var guidance := 0
	if "Guided" in member.conditions:
		guidance = Rules.roll(rng,1,4)
		member.conditions.erase("Guided")
		if member.get("concentration") == "guidance":
			member.erase("concentration")
	var result := _test(member, SKILLS[skill], skill in member.skills, dc, rng, dis, advantage, expertise + guidance, house_crits)
	if guidance:
		result.report += " (+%d Guidance)" % guidance
	result.report = "%s · %s" % [skill.capitalize(), result.report]
	return result

static func save(member: Dictionary, ability: String, dc: int, rng: RandomNumberGenerator, advantage := false, disadvantage := false, house_crits := false) -> Dictionary:
	if ability not in ABILITIES:
		return {}
	var bless := Rules.roll(rng, 1, 4) if "Blessed" in member.conditions else 0
	var result := _test(member, ability, ability in member.saves, dc, rng, disadvantage, advantage, bless, house_crits)
	var suffix := " (+%d Bless)" % bless if bless else ""
	result.report = "%s save · %s%s" % [ability.to_upper(), result.report, suffix]
	return result

static func slots(level: int, caster: bool) -> int:
	return mini(4, level + 1) if caster else 0

static func higher_capacity(level: int, role: String) -> Array:
	if role == "Paladin":
		return [mini(3,maxi(0,level-4)),0,0]
	if role not in ["Mage","Healer"]:
		return [0,0,0]
	return [mini(3,maxi(0,level-1)) if level >= 3 else 0, mini(3,maxi(0,level-3)) if level >= 5 else 0, mini(2,maxi(0,level-6))]

static func slot_count(member: Dictionary, tier: int) -> int:
	if tier == 1:
		return int(member.slots)
	return int(member.get("higher_slots",[0,0,0])[tier-2])

static func refill(member: Dictionary):
	member.slots = member.max_slots
	member.higher_slots = higher_capacity(member.level,member.role)

static func spend_slot(member: Dictionary, tier := 1) -> bool:
	if slot_count(member,tier) <= 0:
		return false
	if tier == 1:
		member.slots -= 1
	else:
		member.higher_slots[tier-2] -= 1
	return true

static func short_rest(member: Dictionary, hit_die: int, rng: RandomNumberGenerator) -> int:
	if member.hit_dice <= 0 or member.hp == member.max_hp:
		return 0
	member.hit_dice -= 1
	var points := maxi(1, Rules.roll(rng, 1, hit_die) + modifier(member.abilities, "con"))
	var gained := mini(member.max_hp - member.hp, points)
	member.hp += gained
	return gained

static func long_rest(member: Dictionary):
	member.hp = member.max_hp
	refill(member)
	member.hit_dice = mini(member.level, member.hit_dice + maxi(1, floori(member.level / 2.0)))
	member.conditions.clear()
	member.erase("concentration")

# Preserve each set of dice so the host can recompute all six totals after
# assignment, including equal scores. An empty dice list uses the standard array.
static func roll_abilities(rng: RandomNumberGenerator) -> Array:
	var draws := []
	for i in ABILITIES.size():
		var dice := []
		for j in 4:
			dice.append(Rules.roll(rng,1,6))
		draws.append(dice)
	return draws

static func kept(dice: Array) -> int:
	return int(dice[0]+dice[1]+dice[2]+dice[3]-dice.min())

static func assigned(values, dice, boosts: Dictionary) -> Dictionary:
	if not values is Array or values.size() != 6 or not dice is Array:
		return {}
	var base := []
	for value in values:
		if typeof(value) not in [TYPE_INT,TYPE_FLOAT] or not (3 <= value and value <= 18) or int(value) != value:
			return {}
		base.append(int(value))
	if dice.is_empty():
		return scores(base,boosts)
	if dice.size() != 6:
		return {}
	var result := {}
	for i in 6:
		if not dice[i] is Array or dice[i].size() != 4:
			return {}
		for die in dice[i]:
			if typeof(die) not in [TYPE_INT,TYPE_FLOAT] or not (1 <= die and die <= 6) or int(die) != die:
				return {}
		if kept(dice[i]) != base[i]:
			return {}
		result[ABILITIES[i]] = base[i] + boosts.get(ABILITIES[i],0)
	return result
