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

static func _test(member: Dictionary, ability: String, trained: bool, dc: int, rng: RandomNumberGenerator, disadvantage: bool) -> Dictionary:
	var bonus := modifier(member.abilities, ability)
	if trained:
		bonus += proficiency(member.level)
	var die := Rules.roll(rng, 1, 20)
	if disadvantage:
		die = mini(die, Rules.roll(rng, 1, 20))
	var result := Rules.check(die, bonus, dc)
	result.report = "%s%s" % [result.report, " (disadvantage)" if disadvantage else ""]
	return result

static func check(member: Dictionary, skill: String, dc: int, rng: RandomNumberGenerator) -> Dictionary:
	if skill not in SKILLS:
		return {}
	var result := _test(member, SKILLS[skill], skill in member.skills, dc, rng, "Poisoned" in member.conditions)
	result.report = "%s · %s" % [skill.capitalize(), result.report]
	return result

static func save(member: Dictionary, ability: String, dc: int, rng: RandomNumberGenerator) -> Dictionary:
	if ability not in ABILITIES:
		return {}
	var result := _test(member, ability, ability in member.saves, dc, rng, false)
	result.report = "%s save · %s" % [ability.to_upper(), result.report]
	return result

# Only first-level spells are available in this adventure.
static func slots(level: int, caster: bool) -> int:
	return mini(4, level + 1) if caster else 0

static func spend_slot(member: Dictionary) -> bool:
	if member.slots <= 0:
		return false
	member.slots -= 1
	return true

static func short_rest(member: Dictionary, hit_die: int, rng: RandomNumberGenerator) -> int:
	if member.hit_dice <= 0 or member.hp == member.max_hp:
		return 0
	member.hit_dice -= 1
	var points := maxi(0, Rules.roll(rng, 1, hit_die) + modifier(member.abilities, "con"))
	var gained := mini(member.max_hp - member.hp, points)
	member.hp += gained
	return gained

static func long_rest(member: Dictionary):
	member.hp = member.max_hp
	member.slots = member.max_slots
	member.hit_dice = mini(member.level, member.hit_dice + maxi(1, floori(member.level / 2.0)))
	member.conditions.clear()
