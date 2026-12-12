extends SceneTree

const Survey = preload("res://game/survey.gd")
const Campaign = preload("res://game/expedition.gd")
const Store = preload("res://engine/store.gd")
const Reach = preload("res://game/reach.gd")
const World = preload("res://game/world.gd")
const Grid = preload("res://engine/grid.gd")

func _initialize():
	run.call_deferred()

func seeded(authored: bool) -> Dictionary:
	var s := Campaign.authored("res://content/harbor.xml") if authored else Reach.new_state(Reach.layout(Reach.SAMPLE),Reach.OPENING)
	s.merge({"combat":{},"cleared":false,"party":{"host":{"at":56,"hp":2,"max_hp":3}},"marks":{"court":[{"at":42}]}})
	await World.initialize(s,null)
	Survey.initialize(s)
	return s

func check(ok: bool, why: String):
	if not ok:
		push_error(why)
		quit(1)
		assert(false,why)

func crossing(s: Dictionary, dest: String):
	s.at = World.public_view(s).exits[dest]
	var travel := await World.travel(s,dest,null)
	check(travel != "","Cannot travel to "+dest)
	Survey.initialize(s)
	check(World.valid(s) and Survey.valid(s),"Invalid arrival at "+dest)
	var tile: int = s.survey.props[dest].at
	check(tile not in World.public_view(s).exits.values(),"Overlapping exit")
	check(not Grid.route(s.at,tile,s.scene.rocks).is_empty(),"Unreachable quest landmark")

func choose(s: Dictionary, op: String):
	var tile: int = s.survey.props[s.world.id].at
	s.at = tile
	check(op in Survey.actions(s,tile),"Missing option "+op)
	var narrative := Survey.resolve(s,tile,op)
	check(narrative != "" and Survey.valid(s),"Rejected "+op)
	check(Survey.resolve(s,tile,op) == "","Repeated "+op)
	check(Survey.valid(JSON.parse_string(JSON.stringify(s))),"Bad save after "+op)

func integrated(ending: String):
	var game := Campaign.new(null)
	var s := Campaign.authored("res://content/harbor.xml")
	check(await game.initialize(s,false,"standard"),"Campaign load")
	var steps := ["hear_bell","take pearl","open gate","quay","hire_pilot","archive","copy_chart","quay","fen","guide_boat"]
	if ending == "bell":
		steps.append("recover_bell")
	steps.append_array(["quay","court","sound_bell" if ending == "bell" else "keep_watch"])
	for step in steps:
		var view := Campaign.snapshot(s,"host")
		var tile: int = s.survey.props[s.world.id].at
		var action: String = "/op " + step
		if step in view.world.exits:
			tile = view.world.exits[step]
			action = "/travel " + step
		elif step in ["take pearl","open gate"]:
			tile = s.scene.relic if step == "take pearl" else s.scene.gate
			action = step
		var move := await game.turn(s,"host","walk","",tile)
		check(move.has("state"),"Cannot walk to "+step)
		if action.begins_with("/op "):
			check(step in Campaign.snapshot(move.state,"host").actions,"Missing action "+step)
		var turn := await game.turn(move.state,"host",action,"",-1)
		check(turn.has("state"),"Cannot resolve "+step)
		s = Store.normalized(JSON.parse_string(JSON.stringify(turn.state)))
		check(Campaign.valid(s),"Invalid save after "+step)
	check(Campaign.snapshot(s,"host").survey.ending == ending,"Ending missing from snapshot")
	var check_roll := await Campaign.Rulings.adjudicate(s,"host","Study the channel",null,0,game.rng)
	check(("DC 11" if ending == "watch" else "DC 12") in check_roll.text,"Incorrect watch DC")
	s.party.host.hp = 4
	var move := await game.turn(s,"host","walk","",s.scene.gate)
	var travel := await game.turn(move.state,"host","/travel quay","",-1)
	check(travel.has("state"),"Return trip")
	var expected := 4 + int(ending == "bell") + int(travel.state.world.places.quay.sign == "shelter")
	check(travel.state.party.host.hp == expected,"Incorrect ferry healing")

func run():
	await integrated("bell")
	await integrated("watch")
	for warden in [true,false]:
		for ending in ["bell","watch"]:
			var s := await seeded(warden)
			var original: Dictionary = s.survey.duplicate(true)
			Survey.initialize(s)
			check(s.survey == original,"Non-idempotent initialization")
			var mast: int = s.survey.props.court.at
			check(mast not in [42,56,s.scene.gate,s.scene.relic,s.scene.keeper],"Blocked mast")
			if warden:
				for door in s.pack.doors.values():
					check(mast != door.at,"Mast blocks an XML door")
			check(Survey.resolve(s,mast,"hear_bell") == "","Out of reach")
			s.at = mast
			s.combat = {"active":true}
			check(Survey.actions(s,mast).is_empty(),"Interaction during combat")
			s.combat.clear()
			choose(s,"hear_bell")
			s.open = true
			await crossing(s,"quay")
			choose(s,"call_warden" if warden else "hire_pilot")
			if warden:
				await crossing(s,"fen")
				choose(s,"recover_bell")
				await crossing(s,"quay")
			await crossing(s,"archive")
			choose(s,"copy_chart")
			await crossing(s,"quay")
			await crossing(s,"fen")
			choose(s,"guide_boat")
			if not warden and ending == "bell":
				choose(s,"recover_bell")
			await crossing(s,"quay")
			await crossing(s,"court")
			s = Store.normalized(JSON.parse_string(JSON.stringify(s)))
			Survey.initialize(s)
			check(mast == s.survey.props.court.at,"Landmark moved")
			if not warden and ending == "watch":
				check("sound_bell" not in Survey.actions(s,mast),"Bell requires salvage")
			choose(s,"sound_bell" if ending == "bell" else "keep_watch")
			var view := Survey.public_view(s)
			check(view.ending == ending and view.alliance == ("warden" if warden else "pilot"),"Wrong ending")
			check(Survey.actions(s,mast).is_empty(),"Ending unlocked again")
			await crossing(s,"quay")
			check(Survey.public_view(s).props[0].label == ("Mail ferry" if ending == "bell" else "Watch post"),"Missing permanent change")
			var invalid = s.duplicate(true)
			invalid.survey.history = ["hear_bell","hire_pilot","copy_chart","guide_boat","recover_bell","recover_bell"]
			check(not Survey.valid(invalid),"Duplicate recovery accepted")
			invalid.survey.history = ["hear_bell","sound_bell"]
			check(not Survey.valid(invalid),"Impossible ending accepted")
			invalid.survey.history = []
			invalid.survey.props.court.at = s.world.gate
			check(not Survey.valid(invalid),"Portal collision accepted")
			s.erase("survey")
			Survey.initialize(s)
			check(Survey.valid(s) and s.survey.props.size() == 4,"Legacy migration failed")
	print("PASS courier branches, endings, XML placement, save migration and action rejection")
	quit()
