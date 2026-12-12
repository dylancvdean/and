extends SceneTree

const Reach = preload("res://game/reach.gd")
const Rules = preload("res://rules/fifth.gd")
const Grid = preload("res://engine/grid.gd")
const Store = preload("res://engine/store.gd")

func _initialize():
	var game := Reach.new(Rules)
	assert(Rules.check(12, 3, 15).success)
	assert(not Rules.check(11, 3, 15).success)
	assert(not Rules.check(20, 0, 21).success)
	assert(Rules.check(1, 5, 6).success)
	for bad in [null, "4", -1, 5.1, true, 64, {}]:
		assert(not Grid.cell(bad))
	var scene := Reach.layout(Reach.SAMPLE)
	assert(scene.size() == 5)
	for obstacles in [[56], [6], [4,4], [48,49,57], [5,7,13,14], ["foo"], [null]]:
		var invalid := scene.duplicate(true)
		invalid.rocks = obstacles
		assert(Reach.layout(invalid).is_empty())
	assert(Grid.route(7,8,[]).size() == 8)
	assert(Grid.route(7,8,[14,15,6]).is_empty())
	var state := Reach.new_state(scene,Reach.OPENING)
	assert(Reach.valid(state))
	assert(not "notes" in Reach.public_view(state))
	assert(game.resolve(state,"grant",20).is_empty())
	assert(game.resolve(state,"move",20,3).is_empty())
	assert(game.resolve(state,"take",20).state.inventory.is_empty())
	var at_gate = game.resolve(state,"move",1,scene.gate).state
	assert(not game.resolve(at_gate,"open",11).state.open)
	assert(game.resolve(at_gate,"open",12).state.open)
	var here = game.resolve(state,"move",1,scene.relic).state
	var picked = game.resolve(here,"take",1).state
	assert(here.inventory.is_empty())
	assert(game.resolve(picked,"take",1).state.inventory == ["pearl"])
	var final = game.resolve(picked,"move",1,scene.gate).state
	final = game.resolve(final,"open",1).state
	assert(final.open and final.inventory.is_empty())
	var store := Store.new("test_" + str(OS.get_process_id()))
	assert(store.write(state))
	assert(store.write(final))
	var saved = store.read()
	assert(Reach.valid(saved))
	assert(saved.open == final.open and saved.at == final.at and saved.inventory == final.inventory)
	assert(Reach.layout(saved.scene) == final.scene and saved.journal == final.journal)
	saved.at = 3
	assert(not Reach.valid(saved))
	DirAccess.remove_absolute(store.path)
	print("PASS mechanics, paths, validation, privacy, state transitions and save replacement")
	quit()
