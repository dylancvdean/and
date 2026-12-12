extends Control

const Party = preload("res://game/party.gd")
const Stories = preload("res://game/stories.gd")
const Models = preload("res://inference/models.gd")
const Dashboard = preload("res://client/dashboard.gd")
const BIOMES = ["grove","ember","frost"]
const GOLD = Color("ffca83")
const MINT = Color("8de2cf")
const CLASSICS = [
	{"title":"Lantern Reach","premise":"A pearl beats like a heart on the flooded steps. A keeper watches the last ferry trapped behind the tide gate. Two guilds dispute the final safe channel, and somewhere a courier is missing.","biome":"grove"},
	{"title":"Harbor of Moths","premise":"A ferry waits at the shut gate. Pale moths circle an unlit lamp by the keeper. The pearl on the opposite bank gives off a faint, steady glow.","biome":"grove"}
]
var setup: Dictionary
var live: bool
var story := Control.new()
var party := Control.new()
var page := story
var title := LineEdit.new()
var premise := TextEdit.new()
var biome := OptionButton.new()
var tip := Label.new()
var preview := RichTextLabel.new()
var story_tab := Button.new()
var party_tab := Button.new()
var draft_button := Button.new()
var use_button := Button.new()
var roster := []
var members := []
var seat := OptionButton.new()
var summary := Label.new()
var drafting := false
var current := -1
var edits := {}
var suggestion := ""

func put(control: Control,x,y,w,h,font:=17):
	page.add_child(control)
	control.position = Vector2(x,y)
	control.size = Vector2(w,h)
	control.add_theme_font_size_override("font_size",font)
	control.add_theme_color_override("font_color",Color("fff0d3"))
	if control is BaseButton:
		Dashboard.skin(control)
	if control is LineEdit or control is TextEdit:
		control.add_theme_stylebox_override("normal",Dashboard.style(Color("19383d"),10))
	return control

func label(text,x,y,w,sz:=16):
	var note := Label.new()
	note.text = text
	put(note,x,y,w,30,sz)
	note.add_theme_color_override("font_color",MINT)
	return note

func button(control:Button,text,x,y,w,callback):
	put(control,x,y,w,45)
	control.text = text
	control.pressed.connect(callback)

func tabs(show_party:bool):
	party_tab.add_theme_stylebox_override("normal",Dashboard.style(Color("32716c") if show_party else Color("19383d")))
	story_tab.add_theme_stylebox_override("normal",Dashboard.style(Color("19383d") if show_party else Color("32716c")))
	party.visible = show_party
	story.visible = not show_party

func build(fields:Dictionary,enabled:bool):
	setup = fields
	live = enabled
	position = Vector2(548,0)
	size = Vector2(732,800)
	page = self
	button(story_tab,"Campaign premise",40,41,307,tabs.bind(false))
	button(party_tab,"Build your party",362,41,324,tabs.bind(true))
	add_child(story)
	add_child(party)
	story.size = size
	party.size = size
	story.mouse_filter = MOUSE_FILTER_IGNORE
	party.mouse_filter = MOUSE_FILTER_IGNORE
	page = story
	label("Campaign title",40,108,405)
	put(title,40,142,414,45)
	title.max_length = 64
	label("Landscape",472,108,200)
	put(biome,472,142,214,45)
	for name in ["Wild grove","Ashlands","High frost"]:
		biome.add_item(name)
	label("Starting situation    /    Public to the party",40,207,610)
	put(premise,40,243,646,184,18)
	premise.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	premise.placeholder_text = "What is strange about this place? What do its people want? Write your own opening or seed a draft with a few words."
	put(tip,40,435,646,54,15)
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.add_theme_color_override("font_color",GOLD)
	button(draft_button,"Draft with base model",40,503,310,draft)
	button(use_button,"Use this draft",368,503,318,accept)
	put(preview,40,566,646,189,16)
	preview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	preview.add_theme_font_size_override("normal_font_size",16)
	preview.add_theme_color_override("default_color",Color("fff0d3"))
	preview.selection_enabled = true
	title.text_changed.connect(func(_v): describe())
	premise.text_changed.connect(describe)
	biome.item_selected.connect(func(_v): describe())
	setup.pack.item_selected.connect(select)
	select(setup.pack.selected)
	build_party()
	tabs(false)

func values() -> Dictionary:
	return {"title":title.text.strip_edges(),"premise":premise.text.strip_edges(),"biome":BIOMES[biome.selected]}

func classic() -> bool:
	return current in [0,1] and values() == CLASSICS[current]

func describe():
	if current < 0:
		return
	var message := "Open world. Follow a lead, leave town or invent your own goal."
	if classic():
		message = "Original adventure. Editing these fields creates an open world without the fixed quest."
	elif current == 2:
		message = "A mystery with several leads. Decide whom to trust."
	elif current == 3:
		message = "Competing interests. Pick a side or make your own bargain."
	tip.text = "%d / 1200    ·    %s" % [premise.text.length(),message]

func select(index:int):
	if current >= 0:
		edits[current] = values()
	current = index
	var options := CLASSICS + Stories.TEMPLATES + [{"title":"","premise":"","biome":"grove"}]
	var seed: Dictionary = edits.get(index,options[index])
	title.text = seed.title
	premise.text = seed.premise
	biome.select(BIOMES.find(seed.biome))
	suggestion = ""
	use_button.disabled = true
	draft_button.disabled = not live
	preview.text = "Drafting uses the pretrained model. Your text stays here until you accept a suggestion." if live else "Launch with ./play.sh to draft with the base model. You can write or edit a campaign offline."
	describe()
	tabs(false)

func draft():
	if drafting or not live:
		return
	drafting = true
	draft_button.disabled = true
	use_button.disabled = true
	setup.pack.disabled = true
	setup.go.disabled = true
	preview.text = "Writing an opening from your notes…"
	var models := Models.new()
	add_child(models)
	suggestion = await Stories.draft(title.text,premise.text.left(1200),models)
	models.queue_free()
	drafting = false
	setup.pack.disabled = false
	setup.go.disabled = false
	draft_button.disabled = false
	use_button.disabled = suggestion.is_empty()
	preview.text = suggestion if suggestion else "No usable draft returned. Your notes are unchanged."
	preview.scroll_to_line(0)

func accept():
	if suggestion:
		premise.text = suggestion
		use_button.disabled = true
		describe()

func build_party():
	page = party
	label("Starting roster",40,113,280)
	put(seat,40,150,646,44)
	for i in 4:
		seat.add_item("Your adventurer" if not i else "Companion %d" % i)
		var panel := Control.new()
		party.add_child(panel)
		panel.position = Vector2(40,209)
		panel.size = Vector2(646,405)
		panel.visible = i == 0
		members.append(panel)
		page = panel
		var active := CheckBox.new()
		put(active,0,0,610,38)
		active.text = "Your hero    ·    Set name and role on the left" if not i else "Start with this AI companion"
		active.button_pressed = i == 0
		active.disabled = not i
		var hero = setup.hero if not i else LineEdit.new()
		var role = setup.role if not i else OptionButton.new()
		if i:
			put(hero,0,48,309,44)
			hero.max_length = 32
			hero.text = ["","Lark","Tess","Orin"][i]
			put(role,328,48,318,44)
			for r in Party.ROLES:
				role.add_item(r)
			role.select(i%3)
		else:
			label("Choose a background for one additional trained skill.",0,50,640)
		label("Background    /    Trained skill",0,105,320)
		var background := OptionButton.new()
		put(background,0,141,310,44)
		background.add_item("No background")
		for key in Party.BACKGROUNDS:
			background.add_item(key + "   ·   " + Party.BACKGROUNDS[key].capitalize())
		label("Coat",328,105,120)
		var coat := ColorPickerButton.new()
		put(coat,328,141,105,44)
		coat.edit_alpha = false
		coat.color = Color(Party.PALETTE[i])
		label("Voice",450,105,190)
		var voice := OptionButton.new()
		put(voice,450,141,196,44)
		for n in 8:
			voice.add_item("Profile %d" % (n+1))
		voice.select(i)
		label("Backstory    /    Shared with the table",0,204,600)
		var bio := TextEdit.new()
		put(bio,0,241,646,102)
		bio.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		bio.placeholder_text = "A promise, a secret ambition, a tie to another adventurer…  (240 characters)"
		var stats = label("",0,356,646,16)
		roster.append({"active":active,"hero":hero,"role":role,"background":background,"coat":coat,"voice":voice,"bio":bio,"stats":stats})
		active.toggled.connect(func(_on): update_roster())
		hero.text_changed.connect(func(_v): update_roster())
		role.item_selected.connect(func(_v): update_roster())
		seat.item_selected.connect(func(index): panel.visible = index == i)
	page = party
	put(summary,40,623,646,88,16)
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label("Leave slots open for friends or companions you meet later.",40,727,646,15)
	update_roster()

func update_roster():
	var group := []
	for i in roster.size():
		var m: Dictionary = roster[i]
		seat.set_item_text(i,("Hero" if i==0 else "Companion %d" % i) + "    ·    " + (m.hero.text + "   /   " + m.role.text if m.active.button_pressed else "Open slot"))
		if i:
			m.active.text = "Joining your party    ·    AI companion" if m.active.button_pressed else "Include this AI companion"
		var stats: Dictionary = Party.STATS[m.role.text]
		m.stats.text = "%s   ·   %d HP   ·   AC %d   ·   %s" % [m.role.text,stats.hp,stats.ac,stats.skill.capitalize()]
		if m.active.button_pressed:
			group.append(m.hero.text + " (" + m.role.text + ")")
	summary.text = "Party   %d / 4\n%s" % [group.size(),"    ·    ".join(group)]

func lineup() -> Array:
	var group := []
	var names := ["table","dm","keeper","player"]
	for m in roster:
		if not m.active.button_pressed:
			continue
		var hero: String = m.hero.text.strip_edges()
		var bio: String = m.bio.text.replace("\n"," ").strip_edges()
		if not hero or hero.to_lower() in names or ":" in hero or bio.length() > 240:
			return []
		names.append(hero.to_lower())
		var bg: String = Party.BACKGROUNDS.keys()[m.background.selected-1] if m.background.selected else ""
		group.append({"name":hero,"role":m.role.text,"background":bg,"bio":bio,"appearance":m.coat.color.to_html(false),"voice":"profile%d" % (m.voice.selected+1)})
	return group
