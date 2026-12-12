extends SceneTree

const Content = preload("res://engine/content.gd")
const Reach = preload("res://game/reach.gd")
const Campaign = preload("res://game/expedition.gd")
const Store = preload("res://engine/store.gd")
const PATH = "res://content/harbor.xml"

func _initialize():
	var pack := Content.load_pack(PATH)
	assert(not pack.is_empty())
	assert(Content.valid(pack))
	assert(Reach.layout(pack.scene) == pack.scene)
	assert(pack.entities.beacon.asset == "lamp")
	assert(Content.actions(pack,18).has("light"))
	assert(Content.interact(pack,19,"light") == "")
	assert(Content.interact(pack,18,"dim") == "")
	assert(Content.interact(pack,18,"inspect") != "")
	assert(Content.interact(pack,18,"light") != "")
	assert(Content.interact(pack,18,"light") == "")
	assert(pack.entities.beacon.properties.lit == "yes")
	var saved = JSON.parse_string(JSON.stringify(pack))
	assert(Content.valid(saved))
	assert(Content.interact(saved,18,"dim") != "")
	assert(saved.entities.beacon.properties.lit == "no")
	saved.entities.beacon.interactions.dim.text = "changed"
	assert(not Content.valid(saved))
	var xml := FileAccess.get_file_as_string(PATH)
	for replacement in [
		['<pack version="1"','<pack version="2"'],
		['extends="fixture"','extends="harbor_lamp"'],
		['extends="fixture"','extends="missing"'],
		['id="fixture"','id="fixture" extends="harbor_lamp"'],
		['id="lamp"','id="fixture"'],
		['id="beacon"','id="crossing"'],
		['property="lit"','property="unknown"'],
		['role="gate"','role="relic"'],
		['at="18"','at="24"'],
		['at="45"','at="18"'],
		['at="45"','at="56"'],
		['at="45"','at="35"'],
		['at="45"','at="64"'],
		['at="45"','at="4.5"'],
		['at="45"','at="-1"'],
		['at="45"','at="NaN"'],
		['at="35"','at="36"'],
		['at="25"','at="22"'],
		['y="4"','y="3"'],
		['room="dock"','room="shore"'],
		['to="shore_steps"','to="missing"'],
		['from="dock_steps"','from="shore_steps"'],
		['<wall at="24"/>','<wall at="24"/><wall at="48"/><wall at="57"/>'],
		['<wall at="24"/>','<script/>'],
		['res://content/lamp.svg','res://content/no.svg'],
		['res://content/lamp.svg','res://main.gd'],
		['</pack>',''],
		['</pack>','</room>']
	]:
		var changed := xml.replace(replacement[0],replacement[1])
		assert(changed != xml)
		assert(Content.parse(changed.to_utf8_buffer()).is_empty(),str(replacement))
	var campaign := Campaign.new(null)
	var state := Campaign.authored(PATH)
	assert(await campaign.initialize(state,false,"standard"))
	for command in [18,"/op light",45,"take pearl",6,"open gate","/travel quay","/travel court",18]:
		var result := await campaign.turn(state,"host",str(command),"",command if command is int else -1)
		assert(result.has("state"),str(command))
		state = Store.normalized(JSON.parse_string(JSON.stringify(result.state)))
		assert(Campaign.valid(state))
	var snapshot := Campaign.snapshot(state,"host")
	assert("dim" in snapshot.actions and "light" not in snapshot.actions)
	assert(snapshot.props.any(func(p): return p.id == "beacon" and p.lit))
	print("PASS XML inheritance, links, topology, interaction state, travel and invalid content")
	quit()
