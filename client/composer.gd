extends Control

const Simulation = preload("res://game/simulation.gd")
const Party = preload("res://game/party.gd")
const Stories = preload("res://game/stories.gd")
const Models = preload("res://inference/models.gd")
const Dashboard = preload("res://client/dashboard.gd")
const Presets = preload("res://game/presets.gd")
const BIOMES = ["grove","ember","frost"]
const GOLD = Color("d8a95a")
const MINT = Color("b69c74")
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
var preset_picker := OptionButton.new()
var grounding_picker := OptionButton.new()
var role_picker := OptionButton.new()
var role_desc := Label.new()
var role_edit := TextEdit.new()
var seed_secrets_chk := CheckBox.new()
var active_preset := Presets.get_builtin("dark_fantasy")
var active_role_key := "dm_narrator"
var active_grounding := "balanced"
var draft_button := Button.new()
var use_button := Button.new()
var roster := []
var members := []
const Glyph = preload("res://client/glyph.gd")
const Character = Party.Character
var settings := []
var selected := 0
var rng := RandomNumberGenerator.new()
var original_fields := []
var problem := ""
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
	if control is BaseButton and not control is CheckBox:
		Dashboard.skin(control)
	if control is LineEdit or control is TextEdit:
		control.add_theme_stylebox_override("normal",Dashboard.style(Color("16110d"),10,Color("664e32")))
	return control

func label(text,x,y,w,sz:=16) -> Label:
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
	open_tab("party" if show_party else "story")

func open_tab(which: String):
	var show_party := which == "party"
	var show_story := not show_party
	story_tab.add_theme_stylebox_override("normal",Dashboard.style(Color("6b221b") if show_story else Color("241b15"),8,GOLD if show_story else Color("6e5435")))
	party_tab.add_theme_stylebox_override("normal",Dashboard.style(Color("6b221b") if show_party else Color("241b15"),8,GOLD if show_party else Color("6e5435")))
	for control in settings:
		control.visible = not show_party
	for field in original_fields:
		var parent = members[0] if show_party else field.parent
		if field.control.get_parent() != parent:
			field.control.reparent(parent,false)
			field.control.position = field.at if show_party else field.origin
			field.control.size = field.dimensions if show_party else field.size
	if show_party:
		update_roster()
	party.visible = show_party
	story.visible = show_story

func build(fields:Dictionary,enabled:bool):
	setup = fields
	live = enabled
	position = Vector2(548,0)
	size = Vector2(732,800)
	page = self
	button(story_tab,"Campaign & Presets",40,41,318,open_tab.bind("story"))
	button(party_tab,"Build your party",368,41,318,open_tab.bind("party"))
	add_child(story)
	add_child(party)
	story.size = size
	party.size = size
	story.mouse_filter = MOUSE_FILTER_IGNORE
	party.mouse_filter = MOUSE_FILTER_IGNORE
	page = story
	label("Campaign preset   /   Story + 5 model roles",40,98,320,15)
	put(preset_picker,40,126,310,40,16)
	Dashboard.compact(preset_picker)
	for p in Presets.list_builtin():
		preset_picker.add_item(str(p.name))
		preset_picker.set_item_metadata(preset_picker.item_count - 1, str(p.id))
	preset_picker.item_selected.connect(_on_preset_picked)

	label("Grounding mode",372,98,314,15)
	put(grounding_picker,372,126,314,40,16)
	Dashboard.compact(grounding_picker)
	for m in Presets.GROUNDING_MODES:
		grounding_picker.add_item(m)
	grounding_picker.item_selected.connect(func(idx: int): active_grounding = Presets.GROUNDING_MODES[idx])

	label("Campaign title",40,174,405,15)
	put(title,40,202,414,40,16)
	title.max_length = 64
	label("Landscape",472,174,200,15)
	put(biome,472,202,214,40,16)
	for name in ["Wild grove","Ashlands","High frost"]:
		biome.add_item(name)
	label("Starting situation    /    Public to the party",40,248,610,15)
	put(premise,40,276,646,126,16)
	premise.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	premise.placeholder_text = "What is strange about this place? What do its people want? Write your own opening or seed a draft with a few words."
	put(tip,40,406,646,32,14)
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.add_theme_color_override("font_color",GOLD)
	button(draft_button,"Draft with base model",40,442,310,draft)
	draft_button.size.y = 38
	button(use_button,"Use this draft",368,442,318,accept)
	use_button.size.y = 38
	put(preview,40,486,646,62,14)
	preview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	preview.add_theme_font_size_override("normal_font_size",14)
	preview.add_theme_color_override("default_color",Color("fff0d3"))
	preview.selection_enabled = true

	label("Model role instructions   /   Customize any role",40,554,320,15)
	put(role_picker,40,582,310,38,15)
	Dashboard.compact(role_picker)
	for r in Presets.PRESET_ROLES:
		role_picker.add_item(str(Presets.ROLE_DOCS[r].title))
		role_picker.set_item_metadata(role_picker.item_count - 1, r)
	role_picker.item_selected.connect(_on_role_picked)

	seed_secrets_chk.text = "Seed hidden DM secrets before Turn 1"
	seed_secrets_chk.button_pressed = true
	put(seed_secrets_chk,366,584,320,34,15)

	put(role_desc,40,624,646,28,13)
	role_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	role_desc.add_theme_color_override("font_color",GOLD)

	put(role_edit,40,654,646,116,15)
	role_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	role_edit.text_changed.connect(func():
		Presets.update_role(active_preset, active_role_key, role_edit.text))
	_sync_role_editor()

	title.text_changed.connect(func(_v): describe())
	premise.text_changed.connect(describe)
	biome.item_selected.connect(func(_v): describe())
	setup.pack.item_selected.connect(select)
	select(setup.pack.selected)
	build_party()
	open_tab("story")

func _on_preset_picked(idx: int):
	var pid: String = str(preset_picker.get_item_metadata(idx))
	var chosen := Presets.get_builtin(pid)
	if not chosen.is_empty():
		active_preset = chosen
		_sync_role_editor()
		if chosen.has("title") and chosen.has("premise") and chosen.has("biome"):
			title.text = str(chosen.title)
			premise.text = str(chosen.premise)
			var bi := BIOMES.find(str(chosen.biome))
			if bi >= 0:
				biome.select(bi)
			describe()

func _on_role_picked(idx: int):
	active_role_key = str(role_picker.get_item_metadata(idx))
	_sync_role_editor()

func _sync_role_editor():
	var doc: Dictionary = Presets.ROLE_DOCS.get(active_role_key, {})
	role_desc.text = str(doc.get("summary", ""))
	role_edit.text = str(active_preset.get("roles", {}).get(active_role_key, ""))

func preset_config() -> Dictionary:
	return {
		"preset": active_preset.duplicate(true),
		"grounding": active_grounding,
		"seed_secrets": seed_secrets_chk.button_pressed
	}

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
	preview.text = "Drafting uses the pretrained model. Your text stays here until you accept a suggestion." if live else "Waiting for local models. Drafting will unlock once your models are ready."
	describe()
	tabs(false)

func set_live(enabled: bool):
	live = enabled
	if not drafting:
		draft_button.disabled = not live
		if suggestion.is_empty():
			preview.text = "Drafting uses the pretrained model. Your text stays here until you accept a suggestion." if live else "Waiting for local models. Drafting will unlock once your models are ready."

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
	setup.go.disabled = not live
	draft_button.disabled = not live
	use_button.disabled = suggestion.is_empty()
	preview.text = suggestion if suggestion else "No usable draft returned. Your notes are unchanged."
	preview.scroll_to_line(0)

func accept():
	if suggestion:
		premise.text = suggestion
		use_button.disabled = true
		describe()

func small(text: String,x,y,w,callback) -> Button:
	var control := Button.new()
	put(control,x,y,w,34)
	Dashboard.compact(control)
	control.text = text
	control.pressed.connect(callback)
	return control

func choice(options: Array,x,y,w) -> OptionButton:
	var control := OptionButton.new()
	put(control,x,y,w,36)
	Dashboard.compact(control)
	control.fit_to_longest_item = false
	control.clip_text = true
	for text in options:
		control.add_item(text)
	return control

func build_party():
	page = party
	# The roster occupies the campaign settings column while editing a party.
	put(summary,-492,253,436,30,15)
	small("Fill party",-492,604,210,fill_party)
	small("Roll active party",-272,604,216,roll_party).tooltip_text = "Replace all active characters’ ability rolls."
	for i in 4:
		build_member(i)
	select_member(0)

func build_member(i: int):
	page = party
	var y := 286+i*78
	var portrait := Glyph.new()
	put(portrait,-492,y,62,75)
	portrait.pressed.connect(select_member.bind(i))
	var card := small("",-425,y,369,select_member.bind(i))
	card.size.y = 75
	card.alignment = HORIZONTAL_ALIGNMENT_LEFT
	card.clip_text = true
	var panel := Control.new()
	party.add_child(panel)
	panel.position = Vector2(40,101)
	panel.size = Vector2(646,686)
	members.append(panel)
	page = panel
	var active := CheckBox.new()
	put(active,0,0,330,31,15)
	active.text = "Your adventurer" if not i else "Include this AI companion"
	active.button_pressed = true
	active.disabled = not i
	var stats := label("",320,0,326,15)
	stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label("Name",0,33,220,14)
	label("Class",244,33,165,14)
	label("Voice",425,33,140,14)
	label("Coat",582,33,64,14)
	var hero: LineEdit = setup.hero if not i else LineEdit.new()
	var role: OptionButton = setup.role if not i else choice(Party.ROLES,244,63,171)
	if i:
		put(hero,0,63,234,40,16)
		hero.max_length = 32
		hero.text = ["","Lark","Tess","Orin"][i]
		role.select(i)
	else:
		for field in [hero,role]:
			original_fields.append({"control":field,"parent":field.get_parent(),"origin":field.position,"size":field.size,
				"at":Vector2(0 if field == hero else 244,63),"dimensions":Vector2(234 if field == hero else 171,40)})
	var voice := choice(Party.VOICES.map(func(n): return "Profile "+n.substr(7)),425,63,147)
	voice.select(i)
	var coat := ColorPickerButton.new()
	put(coat,582,63,64,36)
	coat.edit_alpha = false
	coat.color = Color(Party.PALETTE[i])
	var description := label("",0,107,646,14)
	description.add_theme_color_override("font_color",GOLD)
	label("Background",0,145,106,14)
	var background := choice(["No background"]+Party.BACKGROUNDS.keys().map(func(k): return k+"  ·  "+Party.BACKGROUNDS[k].capitalize()),108,144,250)
	if i:
		background.select([0, 4, 6, 1][i])
	var training := label("",368,145,278,14)
	training.clip_text = true
	var source := label("",0,197,212,15)
	source.add_theme_color_override("font_color",GOLD)
	small("Roll 4d6",221,194,128,roll_member.bind(i)).tooltip_text = "Roll six sets of four dice. Drop the lowest die in each set."
	small("Auto-assign",358,194,134,optimize.bind(i))
	small("Standard array",501,194,145,reset_scores.bind(i))
	var scores := []
	var results := []
	var names := []
	for n in 6:
		var x := n*109
		var heading := label("",x,234,100,14)
		heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		names.append(heading)
		var score := choice([],x,266,100)
		score.item_selected.connect(swap.bind(i,n))
		scores.append(score)
		var result := label("",x,305,100,18)
		result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		result.add_theme_color_override("font_color",GOLD)
		results.append(result)
	label("Select a score to swap it. Hover for dice. Gold shows totals and modifiers.",0,337,646,14)
	label("Equipped accessory",0,375,298,15)
	label("Starting supplies",326,375,320,15)
	var gear := choice(Party.GEAR.keys().map(func(k): return k+"   ·   "+Party.GEAR[k]),0,407,314)
	var kits := []
	for key in Party.SUPPLIES:
		var items: Array = Party.SUPPLIES[key]
		kits.append(key+"  ·  "+("2 × "+items[0] if items[0] == items[1] else " + ".join(items)))
	var kit := choice(kits,326,407,320)
	kit.tooltip_text = "Tonic restores 2d4 + 2 HP. Focus draught restores 1 focus."
	var spells := []
	var spell_title := label("",0,454,646,15)
	var spell_count := Party.SPELLS.size()
	var cols := 4
	var spell_step := int(652 / cols)
	for n in spell_count:
		var spell := Party.SPELLS.keys()[n] as String
		var col := n % cols
		var row_idx := int(n / cols)
		var control := small(spell.capitalize(), col * spell_step, 478 + row_idx * 36, spell_step - 6, prepare.bind(i, spell))
		control.size.y = 32
		control.tooltip_text = Party.SPELLS[spell]
		spells.append(control)
	var detail := label("",0,552,646,14)
	detail.add_theme_color_override("font_color",GOLD)
	label("Backstory    /    Shared with the table",0,582,646,15)
	var bio := TextEdit.new()
	put(bio,0,612,646,68,15)
	bio.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	bio.placeholder_text = "A promise, a secret ambition, a tie to another adventurer…  (240 characters)"
	if i:
		bio.text = [
			"",
			"Expelled from the lantern college for copying a forbidden star-chart; travels to prove the margin notes were right.",
			"Tended plague-ward beds until the abbey closed its doors; keeps an oath to leave no traveler bleeding in the mud.",
			"Mapped three lost caravan roads before losing a brother to the border fog; never sleeps with his back to a door."
		][i]
	var m := {"active":active,"hero":hero,"role":role,"background":background,"coat":coat,"voice":voice,"bio":bio,
		"stats":stats,"card":card,"portrait":portrait,"description":description,"training":training,"source":source,
		"scores":scores,"results":results,"names":names,"gear":gear,"kit":kit,"spells":spells,"spell_title":spell_title,
		"detail":detail,"prepared":[],"base":[],"dice":[],"last_role":""}
	roster.append(m)
	active.toggled.connect(func(_on): update_roster())
	hero.text_changed.connect(func(_v): update_roster())
	coat.color_changed.connect(func(_v): update_roster())
	for field in [role,background,gear,kit]:
		field.item_selected.connect(func(_v): update_roster())

func select_member(index:int):
	selected = index
	for i in members.size():
		members[i].visible = i == index
	update_roster()

func fill_party():
	for m in roster:
		m.active.button_pressed = true

func roll_party():
	for i in roster.size():
		if roster[i].active.button_pressed:
			roll_member(i)

func roll_member(i:int):
	var m = roster[i]
	m.dice = Character.roll_abilities(rng)
	m.base = m.dice.map(Character.kept)
	optimize(i)

func reset_scores(i:int):
	var m = roster[i]
	m.dice = []
	m.base = Party.STATS[m.role.text].array.duplicate()
	update_roster()

func optimize(i:int):
	var m = roster[i]
	var priorities: Array = Party.STATS[m.role.text].array
	var order := range(6)
	order.sort_custom(func(a,b): return m.base[a] > m.base[b])
	var ranks := priorities.duplicate()
	ranks.sort()
	ranks.reverse()
	var indices := priorities.map(func(v): return order[ranks.find(v)])
	m.base = indices.map(func(n): return m.base[n])
	if m.dice:
		m.dice = indices.map(func(n): return m.dice[n])
	update_roster()

func swap(other:int,i:int,n:int):
	var m = roster[i]
	for values in [m.base,m.dice]:
		if values:
			var previous = values[n]
			values[n] = values[other]
			values[other] = previous
	update_roster()

func prepare(i:int,spell:String):
	var m = roster[i]
	if spell in m.prepared:
		m.prepared.erase(spell)
	elif m.prepared.size() < 2:
		m.prepared.append(spell)
	else:
		return
	update_roster()

func loadout(m: Dictionary) -> Dictionary:
	return {"base":m.base.duplicate(),"dice":m.dice.duplicate(true),"gear":Party.GEAR.keys()[m.gear.selected],
		"kit":Party.SUPPLIES.keys()[m.kit.selected],"spells":m.prepared.duplicate()}

func update_roster():
	var count := 0
	for i in roster.size():
		var m: Dictionary = roster[i]
		var role: String = m.role.text
		var stats: Dictionary = Party.STATS[role]
		if role != m.last_role:
			var use_default: bool = not m.last_role or (not m.dice and m.base == Party.STATS[m.last_role].array)
			m.last_role = role
			m.prepared = Party.SPELLBOOK.get(role,[]).slice(0,2)
			if use_default:
				m.base = stats.array.duplicate()
		var build := loadout(m)
		var abilities := Character.assigned(m.base,m.dice,stats.boosts)
		var hp := Party.health(role,1,abilities,build.gear)
		var pc := {"role":role,"abilities":abilities,"level":1,"equipment":[build.gear]}
		var preview := {"party":{"host":pc},"items":{},"loadouts":{}}
		Simulation.prepare(preview)
		var ac := Party.defense(preview,"host")
		var joined: bool = m.active.button_pressed
		count += int(joined)
		var who := ("YOU" if not i else "AI") if joined else "OPEN"
		var tint: Color = m.coat.color
		m.portrait.member = {"appearance":tint.to_html(false),"role":role,"ai":i>0,"hp":hp,"max_hp":hp}
		m.portrait.active = i == selected
		m.portrait.modulate.a = 1.0 if joined else 0.45
		m.portrait.queue_redraw()
		m.card.text = "  %s    ·    %s    /    %s\n  AC %d    ·    %s    ·    %s" % [who,m.hero.text.left(18),role,ac,build.gear,build.kit]
		m.card.add_theme_color_override("font_color",tint.lightened(0.4) if joined else Color("9aa7ae"))
		m.card.get_theme_stylebox("normal").border_color = GOLD if i == selected else Color("5e4830")
		m.card.get_theme_stylebox("normal").bg_color = Color("30231b") if i == selected else Color("1c1510")
		if i != selected:
			continue
		m.stats.text = "%d HP    ·    AC %d    ·    Initiative %+d" % [hp,ac,Character.modifier(abilities,"dex")]
		var attack := Party.weapon(preview,"host")
		m.description.text = "%s    ·    Range %d    ·    %s attack %+d    ·    Saves  %s" % [stats.skill.capitalize(),attack.range[0],attack.ability.to_upper(),attack.attack_bonus," / ".join(stats.saves).to_upper()]
		m.training.text = "Trained   "+", ".join(stats.skills).capitalize()
		m.source.text = "4D6   /   DROP LOWEST" if m.dice else "STANDARD ARRAY"
		for n in 6:
			var ability: String = Character.ABILITIES[n]
			var bonus: int = stats.boosts.get(ability,0)
			m.names[n].text = ability.to_upper()+("  +%d" % bonus if bonus else "")
			var score: OptionButton = m.scores[n]
			score.clear()
			for j in 6:
				score.add_item("%d  ·  %s" % [m.base[j],Character.ABILITIES[j].to_upper()])
			score.select(n)
			score.tooltip_text = "Dice  "+str(m.dice[n])+"   Drop "+str(m.dice[n].min()) if m.dice else "Swap with another ability"
			m.results[n].text = "%d  (%+d)" % [abilities[ability],Character.modifier(abilities,ability)]
		var caster := role in Party.SPELLBOOK
		m.spell_title.text = "Spells   %d / 2    ·    Uncheck to swap    ·    2 slots per long rest" % m.prepared.size() if caster else "Class ability    ·    2 focus per long rest"
		for j in m.spells.size():
			var control: Button = m.spells[j]
			var spell: String = Party.SPELLS.keys()[j]
			control.visible = caster and spell not in Party.SPELL_TIERS
			control.text = ("✓  " if spell in m.prepared else "") + spell.capitalize()
			control.disabled = spell not in m.prepared and m.prepared.size() == 2
			control.add_theme_color_override("font_color",MINT if spell in m.prepared else GOLD)
		if caster:
			m.detail.text = "   ·   ".join(m.prepared.map(func(k): return Party.SPELLS[k])) if m.prepared.size()==2 else "Choose another spell to complete this build."
		else:
			m.detail.text = "Rally heals each ally for 1d6 + 1 and draws the next attack." if role == "Guardian" else "Volley deals 2d6 + DEX modifier damage to a target in range."
		m.detail.position.y = 526 if caster else 491
	summary.text = "PARTY    %d / 4      ·      %d seats open" % [count,4-count]

func lineup() -> Array:
	update_roster()
	var group := []
	var names := ["table","dm","keeper","player"]
	for m in roster:
		if not m.active.button_pressed:
			continue
		var hero: String = m.hero.text.strip_edges()
		var bio: String = m.bio.text.replace("\n"," ").strip_edges()
		if not hero or hero.to_lower() in names or ":" in hero:
			problem = "Use a unique character name without a colon or a reserved speaker name."
			select_member(roster.find(m))
			return []
		if not Party.bio_ok(bio):
			problem = "Use up to 240 characters of plain text for "+hero+"’s backstory."
			select_member(roster.find(m))
			return []
		names.append(hero.to_lower())
		var bg: String = Party.BACKGROUNDS.keys()[m.background.selected-1] if m.background.selected else ""
		if not Party.build_scores(m.role.text,loadout(m)):
			problem = "Prepare two different spells for "+hero+"."
			select_member(roster.find(m))
			return []
		group.append({"build":loadout(m),"name":hero,"role":m.role.text,"background":bg,"bio":bio,"appearance":m.coat.color.to_html(false),"voice":"profile%d" % (m.voice.selected+1)})
	return group
