extends RefCounted

# A check and a saving throw use the same comparison. Only attacks apply the
# natural-one and natural-twenty overrides.
static func check(die: int, bonus: int, dc: int) -> Dictionary:
	assert(die in range(1, 21))
	return {"success": die + bonus >= dc, "report": "d20 (%d) + %d vs DC %d" % [die, bonus, dc]}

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
		"report": "d20 (%d) + %d vs AC %d" % [die, bonus, ac]
	}

static func strike(rng: RandomNumberGenerator, bonus: int, ac: int, sides: int, modifier: int, disadvantage := false) -> Dictionary:
	var die := roll(rng, 1, 20)
	if disadvantage:
		die = mini(die, roll(rng, 1, 20))
	var result := attack(die, bonus, ac)
	result.damage = 0
	if result.hit:
		result.damage = maxi(0, roll(rng, 2 if result.critical else 1, sides) + modifier)
	return result

# The initial adventure has four levels of advancement.
static func level(xp: int) -> int:
	if xp >= 2700:
		return 4
	if xp >= 900:
		return 3
	if xp >= 300:
		return 2
	return 1
