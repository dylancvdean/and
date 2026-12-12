extends RefCounted

static func check(die: int, bonus: int, dc: int) -> Dictionary:
	assert(die in range(1, 21))
	return {"success": die + bonus >= dc, "report": "d20 (%d) + %d vs DC %d" % [die, bonus, dc]}
