extends SceneTree

const Campaign = preload("res://game/expedition.gd")
const Rulings = preload("res://game/rulings.gd")
const Reach = preload("res://game/reach.gd")

class Advice:
	func structured(_text):
		return {"skill":"arcana","exception":"The inscription matches the tide chart."}

func _initialize():
	var game := Campaign.new(null)
	var s := Reach.new_state(Reach.layout(Reach.SAMPLE),Reach.OPENING)
	assert(await game.initialize(s,false,"standard"))
	assert(not Campaign.Director.is_narration(s,"Rowan: Walk to tile 40"))
	assert(not Campaign.Director.is_narration(s,"Player: Open the gate"))
	assert(not Campaign.Director.is_narration(s,"Quiet folklore, fair danger."))
	assert(Campaign.Director.is_narration(s,"Rowan hears a distant bell."))
	var ruling := await Rulings.adjudicate(s,"host","Read the chart",Advice.new(),0,game.rng)
	assert("DC 10" in ruling.text and "Rule of Cool" in ruling.text)
	s.discretion = false
	ruling = await Rulings.adjudicate(s,"host","Read the chart",Advice.new(),0,game.rng)
	assert("DC 12" in ruling.text and "Rule of Cool" not in ruling.text)
	assert(not Rulings.apply(s,"host","talk",{"bond":"warmer","xp":500}))
	assert(Rulings.apply(s,"host","talk",{"bond":"warmer"}))
	assert(Rulings.apply(s,"host","attempt",{"object":"River sign"}))
	assert(not Rulings.apply(s,"host","attempt",{"object":"Duplicate"}))
	var snapshot := Campaign.snapshot(s,"host")
	assert(snapshot.rapport == 1 and snapshot.props[0].label == "River sign")
	assert("inspect" in snapshot.actions and Campaign.valid(s))
	assert(await game.command(s,"host","/op inspect") != "")
	Campaign.push_entry(s,"Rowan: I draw on the stone.\nTable: Success.\nDM: A sign appears.\nTable: Left here: River sign")
	var edited := await game.revise(s,"/edit Pale chalk gleams.")
	assert("Pale chalk" in edited.state.journal.back() and "Left here" in edited.state.journal.back())
	assert("Pale chalk" not in s.journal.back() and edited.state.turn == s.turn)
	assert(edited.state.marks == s.marks and Campaign.valid(edited.state))
	print("PASS exception bounds, persistent effects, creative editing")
	quit()
