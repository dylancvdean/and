extends SceneTree
const Main = preload("res://main.tscn")
const C = preload("res://game/expedition.gd")
const Store = preload("res://engine/store.gd")
var app = Main.instantiate()
var slot := "composer_" + str(OS.get_process_id())
var live := "--live" in OS.get_cmdline_user_args()

func _initialize():
	app.args = PackedStringArray(["--menu","--live"] if live else ["--menu"])
	root.add_child(app)
	run.call_deferred()

func capture(title:String):
	await process_frame
	await process_frame
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/tmp/and6-"+title+".png")

func run():
	await capture("home")
	app.menu.open("new")
	var f = app.menu.controls
	var edit = app.menu.editor
	await capture("editor")
	assert(edit.current == 2 and edit.values() == C.Stories.TEMPLATES[0])
	edit.premise.text = "A city where the law changes at noon."
	edit.select(5)
	assert(edit.premise.text.is_empty())
	edit.select(2)
	assert("noon" in edit.premise.text)
	edit.select(0)
	assert(edit.classic())
	edit.premise.text += " A crow steals the key."
	assert(not edit.classic())
	edit.select(5)
	f.pack.select(5)
	f.slot.text = "songbook"
	f.hero.text = "Beryl"
	edit.title.text = "The Music Tax"
	edit.premise.text = "In the city of Orra, every visitor must pay for a meal with a song."
	edit.biome.select(1)
	if live:
		var prior: String = edit.premise.text
		await edit.draft()
		assert(edit.suggestion and edit.premise.text == prior)
		print("Draft: ",edit.suggestion)
		await capture("draft")
		edit.accept()
		assert(edit.premise.text == edit.suggestion)
	edit.tabs(true)
	edit.roster[0].background.select(1)
	edit.roster[0].bio.text = "Raised by a traveling troupe."
	var companion = edit.roster[1]
	companion.active.button_pressed = true
	companion.hero.text = "Beryl"
	assert(not edit.lineup())
	companion.hero.text = "Aster"
	companion.hero.text_changed.emit("Aster")
	companion.background.select(4)
	companion.bio.text = "I stole my master's forbidden songbook."
	edit.seat.select(1)
	edit.seat.item_selected.emit(1)
	await capture("party")
	f.slot.text = slot
	var seed = edit.values()
	app.menu.start()
	while not app.state:
		await process_frame
		assert(app.state or (app.menu and app.menu.page == "loading"))
	await capture("world")
	var s = app.store.read()
	assert(C.valid(s) and s.story.premise == seed.premise)
	assert(s.party.size()==2 and s.party.p2.ai and s.party.p2.name == "Aster" and s.party.p2.role == "Mage")
	assert(s.party.host.background=="Scout" and "perception" in s.party.host.skills)
	assert("songbook" in s.party.p2.bio and s.party.p2.voice=="profile2")
	assert(s.party.p2.appearance == C.Party.PALETTE[1])
	var data = C.snapshot(s,"host")
	print("Start: ",s.scene.name," / ",data.npcs.front().name)
	assert(not data.story.has("sites") and data.world.exits.size()==3)
	assert(not data.survey.props and data.props.size()==16 and not data.scene.has("shore"))
	for item in data.interactions:
		assert(item.id.begins_with("site_") and C.Grid.path(s.scene,56,item.at))
	var game = app.game
	var cache = data.interactions.filter(func(item): return item.kind == "cache")[0]
	var shrine = data.interactions.filter(func(item): return item.kind == "shrine")[0]
	assert(not await game.turn(s,"host","/use "+shrine.id+" offer","",-1))
	var command = "/use "+cache.id+" search"
	var got = await game.turn(s,"host",command,"",-1)
	assert(C.valid(got.state) and C.Sites.balance(got.state)==1)
	assert(not await game.turn(got.state,"host",command,"",-1))
	var offered = await game.turn(got.state,"host","/use "+shrine.id+" offer","",-1)
	assert(C.valid(offered.state) and C.Sites.balance(offered.state)==0)
	s = offered.state
	var visited = s.world.places.court.features.duplicate(true)
	for dest in ["archive","quay","fen","court"]:
		var tile = C.World.public_view(s).exits[dest]
		var move = await game.turn(s,"host","walk","",tile)
		var next = await game.turn(move.state,"host","/travel "+dest,"",-1)
		assert(next and C.valid(next.state) and app.store.write(next.state))
		s = app.store.read()
		assert(C.valid(s) and s.scene.name == s.story.sites[dest].name)
	assert(s.world.places.court.features == visited)
	var near = await game.turn(s,"host","walk","",s.scene.keeper)
	var talk = await game.turn(near.state,"host","Who are you?","",-1)
	assert(C.valid(talk.state) and s.story.sites.court.npc in talk.state.journal.back())
	print(talk.state.journal.back())
	var bad = s.duplicate(true)
	bad.world.places.court.features[0].at = 56
	assert(not C.valid(bad))
	DirAccess.remove_absolute(app.store.path)
	print("PASS premise editor, custom party, unrestricted routes, persistent discoveries, dialogue and reload")
	quit()
