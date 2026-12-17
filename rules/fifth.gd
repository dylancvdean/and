extends RefCounted

# A check and a saving throw use the same comparison. Only attacks apply the
# natural-one and natural-twenty overrides unless house_crits (Rule of Cool /
# tabletop crits) is enabled.
static func check(die: int, bonus: int, dc: int, house_crits := false) -> Dictionary:
	assert(die in range(1, 21))
	var critical := die == 20
	var fumble := die == 1
	var success := (die == 20) or (die != 1 and die + bonus >= dc) if house_crits else (die + bonus >= dc)
	return {
		"success": success,
		"critical": critical,
		"fumble": fumble,
		"report": "d20 (%d) + %d vs DC %d" % [die, bonus, dc]
	}

static func roll(rng: RandomNumberGenerator, count: int, sides: int) -> int:
	assert(count > 0 and sides > 0)
	var total := 0
	for i in count:
		total += rng.randi_range(1, sides)
	return total

static func attack(die: int, bonus: int, ac: int) -> Dictionary:
	assert(die in range(1, 21))
	return {
		"hit": die == 20 or (die != 1 and die + bonus >= ac),
		"critical": die == 20,
		"fumble": die == 1,
		"report": "d20 (%d) + %d vs AC %d" % [die, bonus, ac]
	}

static func d20(rng: RandomNumberGenerator, advantage := false, disadvantage := false) -> Dictionary:
	var a := roll(rng, 1, 20)
	if advantage == disadvantage:
		return {"die": a, "note": ""}
	var b := roll(rng, 1, 20)
	if advantage:
		return {"die": maxi(a, b), "note": " (advantage)"}
	return {"die": mini(a, b), "note": " (disadvantage)"}

static func strike(rng: RandomNumberGenerator, bonus: int, ac: int, sides: int, modifier: int, disadvantage := false, advantage := false, extra_attack := 0, extra_damage := 0, dice_count := 1) -> Dictionary:
	var drawn := d20(rng, advantage, disadvantage)
	var result := attack(drawn.die, bonus + extra_attack, ac)
	result.report += drawn.note
	result.damage = 0
	if result.hit:
		result.damage = maxi(0, roll(rng, dice_count * (2 if result.critical else 1), sides) + modifier + extra_damage)
	return result

static func death_save(rng: RandomNumberGenerator) -> Dictionary:
	var die := roll(rng, 1, 20)
	if die == 20:
		return {"die": die, "revive": true, "success": 0, "fail": 0, "report": "Death save · d20 (20) · Natural 20!"}
	if die == 1:
		return {"die": die, "revive": false, "success": 0, "fail": 2, "report": "Death save · d20 (1) · Two failures!"}
	if die >= 10:
		return {"die": die, "revive": false, "success": 1, "fail": 0, "report": "Death save · d20 (%d) · Success." % die}
	return {"die": die, "revive": false, "success": 0, "fail": 1, "report": "Death save · d20 (%d) · Failure." % die}

const LEVEL_XP = [0,300,900,2700,6500,14000,23000,34000]

static func level(xp: int) -> int:
	for i in range(LEVEL_XP.size()-1,0,-1):
		if xp >= LEVEL_XP[i]:
			return i + 1
	return 1
