extends SceneTree

const World = preload("res://game/world.gd")
const Reach = preload("res://game/reach.gd")
const Store = preload("res://engine/store.gd")

class Models:
	var private_calls := 0
	var layouts := 0
	var malformed := false

	func generate(chat, prompt):
		assert(not chat)
		assert(not "Private DM notes" in prompt)
		return "The rain falls in silver sheets."

	func structured(prompt):
		if "six JSON" in prompt:
			return {"premise":"The river changed course.", "guild":"Rush", "rival":"Willow",
				"quay":"Silt", "archive":"Stairs", "fen":"Flats"}
		if "outward effect" in prompt:
			private_calls += 1
			assert("test-secret" in prompt)
			return {"sign":"silence","event":"A hidden meeting opened the gate.","hp":99999} if malformed else {"sign":"shelter"}
		layouts += 1
		return {"keeper":19, "relic":36, "gate":4, "rocks":[23] if malformed else [13,45,51,22]}

func seed_game() -> Dictionary:
	var s := Reach.new_state(Reach.layout(Reach.SAMPLE),Reach.OPENING)
	s.merge({"combat":{}, "party":{}, "cleared":false})
	s.notes = "test-secret"
	return s

func cross(s, destination, models):
	var origin = s.world.id
	s.at = World.public_view(s).exits[destination]
	var line = await World.travel(s,destination,models)
	assert(line != "" and not "hidden meeting" in line)
	assert(s.at == World.public_view(s).exits[origin])
	for member in s.party.values():
		assert(member.at == s.at)
	s.turn += 1
	s.journal.append(line)
	assert(World.valid(s))
	assert(Reach.valid(s))
	assert(World.valid(JSON.parse_string(JSON.stringify(s))))

func _initialize():
	var s := seed_game()
	var models := Models.new()
	await World.initialize(s,models)
	assert(World.valid(s))
	assert(World.public_view(s).premise == "The river changed course.")
	assert(models.layouts == 0 and s.world.places.size() == 1)
	s.at = s.scene.gate
	assert(await World.travel(s,"quay",models) == "")
	s.open = true
	s.cleared = true
	assert(await World.travel(s,"archive",models) == "")
	s.combat = {"active":true}
	assert(await World.travel(s,"quay",models) == "")
	s.combat.clear()
	s.at = 56
	assert(await World.travel(s,"quay",models) == "")
	s.party = {"a":{"at":56,"hp":2,"max_hp":3},"b":{"at":56,"hp":0,"max_hp":4}}
	assert(World.explore(s) != "" and World.explore(s) == "")
	await cross(s,"quay",models)
	assert(s.at == 62 and not s.cleared and models.layouts == 1)
	assert(s.scene.rocks == [13,45,51,22])
	var quay = s.scene.duplicate(true)
	World.explore(s)
	await cross(s,"archive",models)
	assert(World.public_view(s).interior and s.at == 16)
	World.explore(s)
	s = Store.normalized(JSON.parse_string(JSON.stringify(s)))
	await World.initialize(s,models)
	await cross(s,"quay",models)
	assert(models.layouts == 2 and models.private_calls == 1 and s.scene == quay)
	assert(s.party.a.hp == 3 and s.party.b.hp == 0)
	assert(not "hidden meeting" in JSON.stringify(World.public_view(s)))
	assert("sign of shelter" in s.world.places.quay.private_event and "regains 1 HP" in s.world.places.quay.private_event)
	models.malformed = true
	await cross(s,"fen",models)
	assert("share the ferry" in World.explore(s))
	assert(World.public_view(s).scraps == 4)
	await cross(s,"quay",models)
	assert(not "hidden meeting" in s.world.places.quay.private_event)
	await cross(s,"court",models)
	assert(s.cleared and s.open and s.scene == Reach.layout(Reach.SAMPLE))
	assert(World.public_view(s).visits == 2)
	var bad = s.duplicate(true)
	bad.world.places.quay.away.scene.rocks.append(23)
	assert(not World.valid(bad))
	bad = s.duplicate(true)
	bad.world.places.archive.away.turn = s.turn + 1
	assert(not World.valid(bad))
	bad = s.duplicate(true)
	bad.world.places.quay.visits = 1.5
	assert(not World.valid(bad))
	bad = s.duplicate(true)
	bad.world.gate = 15
	assert(not World.valid(bad))
	for gate in [0,1,2,4,5,6,7,59]:
		var demo := seed_game()
		demo.scene.gate = gate
		demo.open = true
		await World.initialize(demo,null)
		await cross(demo,"quay",null)
		await cross(demo,"fen",null)
		await cross(demo,"quay",null)
		await cross(demo,"court",null)
		assert(demo.at == gate)
	print("PASS lazy maps, reciprocal crossings, private events, save/load, party, survey")
	quit()
