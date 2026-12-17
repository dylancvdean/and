extends SceneTree

const Campaign = preload("res://tests/rules_fixture.gd")
const Entities = preload("res://engine/entities.gd")
const Effects = preload("res://game/effects.gd")

func _initialize():
	var s := Campaign.new_campaign("Barter")
	var site := Campaign.add_site(s, {"name":"Market"})
	var hero := Entities.create_actor(s, {"site_id":site,"control":"player","gold_gp":20})
	var trader := Entities.create_actor(s, {"site_id":site,"gold_gp":4})
	var other := Entities.create_actor(s, {"site_id":Campaign.add_site(s, {"name":"House"})})
	var key := Entities.spawn_item(s, "iron_key")
	assert(Entities.give_item(s, trader, key))
	var pay := {"op":"transfer_gold","from":hero,"to":trader,"amount":3.0}
	var take := {"op":"transfer_item","from":trader,"to":hero,"item_id":key}
	var check := {"kind":"skill","skill":"perception","risk":"severe","dc_tier":"very_hard"}
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var prev := s.duplicate(true)
	var state := rng.state
	var excess := []
	excess.resize(9)
	excess.fill(pay)
	var invalid := [
		null, [], {}, {"effects":null}, {"effects":excess},
		{"checks":[{"actor":"none"}],"on_success":[pay]},
		{"checks":[check,{"skill":"unknown"}],"on_success":[pay]},
		{"checks":[{"kind":"contested","skill":"stealth","contested_by":other}]},
		{"checks":[check],"effects":[pay,{"op":"invalid"}]},
		{"checks":[check],"on_failure":[false]},
		{"on_success":[pay]},
		{"effects":[pay, take, take]},
		{"effects":[pay, {"op":"transfer_gold","amount":2.1,"to":trader}]},
		{"effects":[pay, {"op":"transfer_gold","amount":2,"to":other}]},
		{"effects":[pay, {"op":"start_combat","aggressors":"foo"}]},
		{"effects":[pay, null]},
		{"effects":[{"op":"spawn_common_item","catalog_id":"torch"}, {"op":"move_actor","at":{}}]}
	]
	for plan in invalid:
		var res := Effects.execute_turn_plan(s, hero, plan, rng)
		assert(not res.ok and not res.all_passed and res.applied.is_empty() and res.summary == "", str(plan))
		assert(s == prev and rng.state == state, str(plan))

	var transaction := Effects.execute_turn_plan(s, hero, {"effects":[pay,take]}, rng)
	assert(transaction.ok and transaction.applied.size() == 2 and "3 gp" in transaction.summary)
	assert(s.actors[hero].gold_gp == 17 and s.actors[trader].gold_gp == 7)
	assert(key in s.actors[hero].inventory and key not in s.actors[trader].inventory)
	assert(Campaign.valid(s))

	var roll := Effects.execute_turn_plan(s, hero, {"checks":[check],"on_success":[pay],"on_failure":[take.merged({"from":hero,"to":trader},true)]}, rng)
	assert(roll.ok and roll.checks.size() == 1 and rng.state != state)
	assert(roll.all_passed == (key in s.actors[hero].inventory))
	assert(roll.all_passed == (s.actors[hero].gold_gp == 14))
	var private_fact := Effects.execute_turn_plan(s, hero, {"effects":[{"op":"record_fact","public":false,"summary":"Hidden key"}]}, rng)
	assert(private_fact.ok and "Hidden key" not in private_fact.summary and s.chronicle.facts.back().text == "Hidden key")
	print("PASS atomic effects, malformed plans, RNG rollback, local transfers and private receipts")
	quit()
