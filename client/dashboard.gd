extends PanelContainer

signal requested(action: String)
signal walk(tile: int)

const Speech = preload("res://client/speech.gd")
const WHITE = Color("efe4cb")
const GOLD = Color("d8a95a")
const SEA = Color("9fb89a")
const OXBLOOD = Color("6b221b")
const WALNUT = Color("18130f")
const Party = preload("res://game/party.gd")
const ROLES = Party.ROLES

var actor: String
var snapshot: Dictionary
var speech: Speech
var body := VBoxContainer.new()
var page: String
var scroller := ScrollContainer.new()
var heading := Label.new()

static func serif_font() -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Palatino","Georgia","Baskerville","Times New Roman","Liberation Serif"])
	return f

static func style(color: Color, margin: int = 8, border := Color("6e5435")) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = color
	b.set_corner_radius_all(2)
	b.set_border_width_all(1)
	b.border_color = border
	b.content_margin_left = margin
	b.content_margin_right = margin
	b.content_margin_top = margin
	b.content_margin_bottom = margin
	return b

static func skin(control: Button):
	for mode in ["normal","hover","pressed","disabled","focus"]:
		var tint := Color("281f18") if mode == "normal" else Color("3e2f24")
		var rim := Color("7d603b") if mode == "normal" else GOLD
		if mode == "disabled":
			tint = Color("1a1410")
			rim = Color("3b2f24")
		if mode == "focus":
			tint = Color.TRANSPARENT
			rim = Color.TRANSPARENT
		control.add_theme_stylebox_override(mode,style(tint,8,rim))
	control.add_theme_font_size_override("font_size",15)
	control.add_theme_color_override("font_color",WHITE)
	control.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

static func crimson(control: Button):
	for mode in ["normal","hover","pressed","disabled","focus"]:
		var tint := OXBLOOD if mode == "normal" else Color("8a2e24")
		var rim := GOLD if mode != "disabled" else Color("4a3a28")
		if mode == "pressed":
			tint = Color("521813")
		if mode == "disabled":
			tint = Color("2a1a17")
		if mode == "focus":
			tint = Color.TRANSPARENT
			rim = Color.TRANSPARENT
		control.add_theme_stylebox_override(mode,style(tint,8,rim))
	control.add_theme_font_size_override("font_size",16)
	control.add_theme_color_override("font_color",WHITE)
	control.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

static func compact(control: Button):
	skin(control)
	for mode in ["normal","hover","pressed","disabled","focus"]:
		var frame := style(Color("221b15") if mode == "normal" else Color("382b21"),5)
		frame.set_corner_radius_all(1)
		frame.set_border_width_all(1)
		frame.border_color = Color("765a38") if mode == "normal" else GOLD
		if mode == "focus":
			frame.bg_color = Color.TRANSPARENT
			frame.border_color = Color.TRANSPARENT
		if mode == "disabled":
			frame.bg_color = Color("17120e")
			frame.border_color = Color("382d23")
		control.add_theme_stylebox_override(mode,frame)
	control.add_theme_font_size_override("font_size",14)

func _ready():
	position = Vector2(12,61)
	size = Vector2(898,590)
	var panel_box := style(WALNUT,16,Color("8d6d43"))
	panel_box.set_border_width_all(2)
	add_theme_stylebox_override("panel",panel_box)
	var layout := VBoxContainer.new()
	add_child(layout)
	layout.add_theme_constant_override("separation",8)
	var bar := HBoxContainer.new()
	layout.add_child(bar)
	bar.add_child(heading)
	heading.add_theme_font_override("font",serif_font())
	heading.add_theme_font_size_override("font_size",25)
	heading.add_theme_color_override("font_color",GOLD)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	action(bar,"Close  ×",hide)
	layout.add_child(HSeparator.new())
	layout.add_child(scroller)
	scroller.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroller.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_theme_constant_override("separation",8)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroller.add_child(body)
	hide()

func action(parent, text: String, callback) -> Button:
	var control := Button.new()
	control.text = text
	compact(control)
	control.pressed.connect(callback)
	parent.add_child(control)
	return control

func row() -> HBoxContainer:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation",12)
	body.add_child(line)
	return line

func note(value: String, color := WHITE, font := 16, parent = body):
	var title := Label.new()
	title.text = value
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_color_override("font_color",color)
	title.add_theme_font_size_override("font_size",font)
	parent.add_child(title)

func show_page(which: String, data: Dictionary, id: String, audio: Speech):
	for child in body.get_children():
		body.remove_child(child)
		child.queue_free()
	snapshot = data
	actor = id
	speech = audio
	page = which
	heading.text = page
	scroller.scroll_vertical = 0
	match page:
		"Party":
			party()
		"Region":
			region()
		"Voices":
			audio_settings()
		"Clarification":
			clarify()
	show()

func clarify():
	var item: Dictionary = snapshot.clarification
	note(item.question,GOLD,20)
	for i in item.options.size():
		var button := action(body,item.options[i],submit.bind("/clarify_pick %s %d" % [item.id,i]))
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var line := row()
	var answer := LineEdit.new()
	answer.placeholder_text = "Or describe what you mean…"
	answer.max_length = 450
	answer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(answer)
	var reply := func():
		if not answer.text.strip_edges().is_empty():
			submit("/clarify_reply %s %s" % [item.id,answer.text.strip_edges()])
	action(line,"Reply",reply)
	answer.text_submitted.connect(func(_text): reply.call())
	action(body,"Cancel clarification",submit.bind("/clarify_cancel " + item.id))

func submit(op: String):
	hide()
	requested.emit(op)

func party():
	if snapshot.get("shared",[]):
		note("SHARED PACK",GOLD,14)
		for item in snapshot.shared:
			var shared := row()
			note(item.name,SEA,17,shared)
			if item.command and not snapshot.combat:
				action(shared,item.use,submit.bind(item.command))
	if not snapshot.combat and (snapshot.can_create or snapshot.can_recruit):
		note("YOUR COMPANY", GOLD,14)
		note("Choose a class and name. Guardians rally, Mages burst, Healers mend and Rangers volley.")
		var line := row()
		var name_box := LineEdit.new()
		name_box.placeholder_text = "Character name"
		name_box.max_length = 32
		name_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(name_box)
		var role := OptionButton.new()
		for title in ROLES:
			role.add_item(title)
		compact(role)
		line.add_child(role)
		var feedback := Label.new()
		feedback.hide()
		for mode in ["create","recruit"]:
			if snapshot["can_" + mode]:
				action(line,"Create hero" if mode == "create" else "Recruit AI",func():
					var hero_name := name_box.text.strip_edges()
					if hero_name.is_empty():
						feedback.text = "Enter a name first."
						feedback.show()
						name_box.grab_focus()
						return
					submit("/%s %s %s" % [mode,ROLES[role.selected],hero_name])
				)
		feedback.add_theme_color_override("font_color",GOLD)
		body.add_child(feedback)
	if snapshot.get("can_ai",false):
		action(body,"Ask a companion to act",submit.bind("/ai"))
	var cards := GridContainer.new()
	cards.columns = 2
	cards.add_theme_constant_override("h_separation",12)
	body.add_child(cards)
	for id in snapshot.party:
		var m = snapshot.party[id]
		var card := VBoxContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cards.add_child(card)
		card.add_child(HSeparator.new())
		var suffix := "  ·  You" if id == actor else ("  ·  AI" if m.ai else "")
		note(m.name+suffix,Color.from_string(m.appearance,SEA).lightened(0.35),20,card)
		var site: String = m.get("site",snapshot.world.id)
		var leader: String = m.get("following","")
		note("%s · hex %d%s" % [snapshot.get("sites",{}).get(site,site),m.at,
			" · Following " + snapshot.party[leader].name if leader in snapshot.party else ""],WHITE,15,card)
		if not snapshot.combat and id in snapshot.get("controllable",[]):
			var controls := HBoxContainer.new()
			card.add_child(controls)
			if leader:
				action(controls,"Wait here",submit.bind("/detach " + id))
			if id != actor and m.hp > 0:
				if leader != actor:
					action(controls,"Link",submit.bind("/link " + id))
				action(controls,"Regroup",submit.bind("/regroup " + id))
		if m.get("background",""):
			note(m.background,GOLD,14,card)
		if m.get("bio",""):
			note(m.bio,WHITE,15,card)
		var sim: Dictionary = snapshot.get("simulation",{})
		var sheet: Dictionary = sim.get("actors",{}).get(id,{})
		note("%s   •   Level %d   •   %d XP   •   %d/%d HP   •   %d/%d focus" % [m.role,m.level,m.xp,m.hp,m.max_hp,m.focus,m.max_focus],WHITE,14,card)
		if sheet.has("weapon"):
			var w: Dictionary = sheet.weapon
			note("AC %d   •   %s   %+d to hit   •   %dd%d%+d damage" % [sheet.ac,w.name,w.attack_bonus,w.dice[0],w.dice[1],w.damage_bonus],WHITE,14,card)
		if id == actor and sim.has("short_rests_left"):
			note("Camp supplies here   %d   •   Short rests left   %d" % [sim.camp_supplies,sim.short_rests_left],GOLD,14,card)
		if m.has("abilities"):
			var scores := []
			for key in ["str","dex","con","int","wis","cha"]:
				scores.append("%s %d" % [key.to_upper(),m.abilities[key]])
			note("   ".join(scores),GOLD,14,card)
			var condition := ", ".join(m.conditions) if m.conditions else "Healthy"
			var spells := "   •   Spell slots " + Party.slot_summary(m) if m.max_slots else ""
			note("Hit dice %d%s   •   %s" % [m.hit_dice,spells,condition],WHITE,14,card)
			if m.has("skills"):
				note("Trained   " + ", ".join(m.skills).capitalize(),WHITE,15,card)
		if id == actor and sheet.get("sheet",{}).get("spells",[]):
			note("Exploration   /cast " + ", ".join(sheet.sheet.spells),GOLD,14,card)
		if Party.prepared(m):
			note("Prepared for combat   "+", ".join(Party.prepared(m)).capitalize(),GOLD,14,card)
			if id == actor and snapshot.combat.is_empty() and m.role in Party.SPELLBOOK:
				var spell_row := HFlowContainer.new()
				card.add_child(spell_row)
				var active_spells := Party.prepared(m)
				for sp in Party.available_spells(m):
					var btn := action(spell_row,("✓ " if sp in active_spells else "+ ") + sp.capitalize(),submit.bind("/prepare " + sp))
					btn.tooltip_text = Party.SPELLS[sp]
					if sp in active_spells:
						btn.disabled = true
						btn.add_theme_color_override("font_disabled_color",GOLD)
		var pack := ", ".join(sheet.get("pack",m.inventory))
		if not pack:
			pack = "Empty"
		var worn := ", ".join(sheet.get("worn",m.equipment))
		if not worn:
			worn = "None"
		note("Pack   %s\nEquipped   %s" % [pack,worn],SEA,14,card)
		var approval: Dictionary = snapshot.get("companions",{}).get(id,{})
		if approval:
			note("Approval  %+d" % approval.score,GOLD,14,card)
			if approval.choices:
				var dialogue := HFlowContainer.new()
				card.add_child(dialogue)
				for choice in approval.choices:
					action(dialogue,approval.choices[choice],submit.bind("/companion %s %s" % [id,choice]))
		if id == actor:
			var controls := HFlowContainer.new()
			card.add_child(controls)
			for op in ["equip","unequip","potion","draught","antitoxin","smoke","oil","phial","rest","short_rest"]:
				if op in snapshot.actions:
					var caption: String = {"rest":"Long rest (40 supplies)","potion":"Drink healing item","antitoxin":"Take antitoxin","smoke":"Smoke vial","oil":"Whetstone oil","phial":"Starlight phial"}.get(op,op.capitalize())
					action(controls,caption,submit.bind("/op "+op))

func region():
	var world = snapshot.world
	var story: Dictionary = snapshot.get("story",{})
	note(world.name,GOLD,22)
	var difficulty: String = snapshot.get("difficulty","standard").capitalize()
	var phase_label: String = world.get("phase",{}).get("label","")
	var prog: Dictionary = snapshot.get("site_progress",{})
	var threat_note := "Area secured" if snapshot.get("cleared",false) else "Threat lurking"
	if story:
		note(story.title,SEA,18)
		note(story.premise)
		var meta := "%s   ·   %s   ·   %s" % [story.biome.capitalize(),difficulty,threat_note]
		if phase_label:
			meta += "   ·   " + phase_label
		if prog.get("total",0) > 0:
			meta += "   ·   %d/%d landmarks" % [prog.done,prog.total]
		note(meta,SEA,15)
	else:
		note(world.premise)
		note("Survey scraps   %d/4    •    Difficulty   %s    •    %s" % [world.get("scraps",0),difficulty,threat_note],SEA)
	var quests: Dictionary = snapshot.get("quests",{})
	if quests:
		note("QUEST LEADS   ·   %d GOLD CROWNS" % int(quests.get("gold",0)),GOLD,14)
		for lead in quests.get("leads",[]):
			var st: String = str(lead.get("status","locked"))
			if st == "locked":
				continue
			var mark := "✓  " if st == "done" else "◆  "
			var col := Color("88b88a") if st == "done" else WHITE
			note(mark + str(lead.title) + " — " + str(lead.note), col, 14)
		var keys: Array = quests.get("keys",[])
		var evs: Array = quests.get("evidence",[])
		if keys or evs:
			var bag := PackedStringArray()
			for k in keys:
				bag.append("Key: " + str(k))
			for ev in evs:
				bag.append("Evidence: " + str(ev))
			note("   ·   ".join(bag), SEA, 14)
		var shop_arch: String = str(world.get("blueprint", {}).get("archetype", ""))
		if (world.id == "court" or shop_arch in ["tavern", "alchemist", "forge", "market", "harbor"]) and snapshot.combat.is_empty():
			note("LOCAL PROVISIONS & RUMORS",GOLD,14)
			var shop_row := HFlowContainer.new()
			shop_row.add_theme_constant_override("h_separation", 8)
			body.add_child(shop_row)
			for item in [["ale","Stew & Ale (3g)"],["rumor","Buy Round for Rumors (4g)"],["antitoxin","Antitoxin (5g)"],["oil","Whetstone Oil (6g)"],["draught","Healing Draught (8g)"]]:
				action(shop_row, item[1], submit.bind("/barter " + item[0]))
	var clues: Array = snapshot.get("clues",[])
	if clues:
		note("UNCOVERED SECRETS & CLUES",GOLD,14)
		for clue in clues:
			note("✦  " + str(clue),WHITE,15)
	if snapshot.get("npcs",[]):
		note("PEOPLE HERE",GOLD,14)
		for npc in snapshot.npcs:
			var line := row()
			var status := "Rapport %+d" % npc.rapport if npc.met else "Not yet met"
			note("%s   •   %s   •   %s" % [npc.name,npc.role.capitalize(),status],Color.from_string(npc.appearance,SEA).lightened(0.35),16,line)
			if snapshot.at == npc.at:
				action(line,"Talk",submit.bind("/talk " + npc.id)).disabled = not snapshot.combat.is_empty()
				if npc.get("invite",false):
					action(line,"Invite to party",submit.bind("/invite " + npc.id))
			else:
				action(line,"Approach",approach.bind(npc.at)).disabled = not snapshot.combat.is_empty()
	elif not story and snapshot.has("rapport"):
		note("Keeper rapport   %+d" % snapshot.rapport,SEA)
	if snapshot.get("summary",""):
		note("CAMPAIGN JOURNAL",GOLD,14)
		note(snapshot.summary)
	if world.get("event",""):
		note(world.event,SEA)
	note("ROUTES    /    VISIT %d" % world.get("visits",1),GOLD,14)
	note("Approach a crossing, then travel with the whole party. Select a route here or click its marker on the map.")
	for destination in world.exits:
		var tile := int(world.exits[destination])
		var route := row()
		note(world.destinations[destination],WHITE,17,route)
		if not story and world.id=="court" and not snapshot.open:
			note("Open the tide gate first.",GOLD,15,route)
		elif tile == snapshot.at:
			action(route,"Travel",submit.bind("/travel "+destination)).disabled = not snapshot.combat.is_empty()
		else:
			action(route,"Approach",approach.bind(tile)).disabled = not snapshot.combat.is_empty()
	if not story and world.get("factions",[]):
		note("FACTIONS",GOLD,14)
		for faction in world.factions:
			note(str(faction))
	var sites: Array = snapshot.get("props",[]).filter(func(prop): return prop.id.begins_with("site_"))
	if sites:
		var verbs := {}
		for inter in snapshot.get("interactions",[]):
			if inter.id.begins_with("site_") and inter.ops:
				verbs[inter.at] = inter.ops[0]
		sites.sort_custom(func(a,b): return int(a.lit) < int(b.lit))
		note("PLACES TO EXPLORE",GOLD,14)
		for prop in sites:
			var line := row()
			var verb_tag := "  ·  " + str(verbs[prop.at]).capitalize() if not prop.lit and prop.at in verbs and verbs[prop.at] != "inspect" else ""
			note(prop.label + verb_tag, Color("8a7c69") if prop.lit else WHITE, 15, line)
			if snapshot.at == prop.at:
				note("You are here",SEA,14,line)
			else:
				action(line,"Approach",approach.bind(prop.at)).disabled = not snapshot.combat.is_empty()

func approach(tile: int):
	hide()
	walk.emit(tile)

func audio_settings():
	speech.find_voices()
	if speech.voices.is_empty():
		note("No system voices were found. Install a local speech voice and reopen this panel.",GOLD)
		return
	var enabled := CheckButton.new()
	enabled.text = "Read new dialogue and narration aloud"
	enabled.button_pressed = speech.enabled
	enabled.toggled.connect(speech.toggle)
	body.add_child(enabled)
	note("Character profiles travel with the campaign. Specific system voice choices stay on this device.", SEA)
	var mine = snapshot.party[actor]
	var profile_line := row()
	note("My voice profile",GOLD,16,profile_line)
	var chooser := OptionButton.new()
	for profile in Speech.PROFILES:
		chooser.add_item(profile)
	chooser.selected = Speech.index(mine.voice)
	compact(chooser)
	profile_line.add_child(chooser)
	action(profile_line,"Save profile",func(): submit("/voice profile"+str(chooser.selected+1)))
	body.add_child(HSeparator.new())
	var speakers := Speech.profiles(snapshot)
	for speaker in speakers:
		var line := row()
		note(speaker,WHITE,16,line)
		var voice := OptionButton.new()
		voice.fit_to_longest_item = false
		voice.clip_text = true
		voice.custom_minimum_size.x = 270
		voice.add_item("Automatic")
		for v in speech.voices:
			voice.add_item(v.name + " · " + v.language)
		voice.selected = speech.selected_voice(speaker)+1
		voice.item_selected.connect(func(i): speech.select_voice(speaker, speech.voices[i-1].id if i else ""))
		compact(voice)
		line.add_child(voice)
		action(line,"Preview",func():
			var profile = "profile"+str(chooser.selected+1) if speaker == mine.name else speakers[speaker]
			speech.say(speaker,profile,"Another day begins. Shall we set out?",true)
		)
