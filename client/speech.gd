extends RefCounted

# Campaign profiles remain portable when a machine has different voices installed.
# Names and OS identifiers from the user's machine stay in client-local preferences.
const PREFS := "user://narration.cfg"
const PROFILES := ["Still", "Bright", "Reed", "Low", "Warm", "Airy", "Swift", "Deep"]
const PITCH := [1.0, 1.13, 1.08, 0.88, 0.95, 1.18, 1.04, 0.82]
const RATE := [0.96, 1.05, 0.94, 0.92, 0.98, 1.01, 1.15, 0.9]
var prefs := ConfigFile.new()
var voices := []
var enabled := false
var last_turn := -1

func _init():
	if DisplayServer.get_name() == "headless":
		return
	prefs.load(PREFS)
	enabled = prefs.get_value("speech","enabled",false) == true
	find_voices()

func find_voices():
	if DisplayServer.get_name() == "headless":
		return
	voices = DisplayServer.tts_get_voices()
	voices.sort_custom(func(a,b):
		if a.language.begins_with("en") != b.language.begins_with("en"):
			return a.language.begins_with("en")
		return a.id < b.id
	)

func toggle(value: bool):
	enabled = value
	prefs.set_value("speech","enabled",value)
	prefs.save(PREFS)
	if not value:
		DisplayServer.tts_stop()

func select_voice(key: String, value: String):
	prefs.set_value("voices",key,value)
	prefs.save(PREFS)

func selected_voice(key: String) -> int:
	var preferred = prefs.get_value("voices",key,"")
	for i in voices.size():
		if voices[i].id == preferred:
			return i
	return -1

static func index(profile: String) -> int:
	var number := profile.trim_prefix("profile").to_int()
	if number in range(1, PROFILES.size()+1):
		return number-1
	return profile.hash() % PROFILES.size()

static func profiles(data: Dictionary) -> Dictionary:
	var speakers := {"DM":"profile1"}
	if not data.has("npcs"):
		speakers["Keeper"] = "profile4"
	for npc in data.get("npcs",[]):
		speakers[npc.name] = npc.voice
	for member in data.party.values():
		speakers[member.name] = member.voice
	return speakers

func say(key: String, profile: String, line: String, interrupt := false):
	if voices.is_empty() or line.strip_edges().is_empty():
		return
	var n := index(profile)
	var voice := selected_voice(key)
	if voice == -1:
		voice = n % voices.size()
	# Some platform synthesizers interpret markup. Network text is always plain.
	var safe := line.replace("<"," ").replace(">"," ").replace("&"," and ")
	DisplayServer.tts_speak(safe, voices[voice].id, 75, PITCH[n], RATE[n], 0, interrupt)

func update(data: Dictionary):
	var turn := int(data.turn)
	var previous := last_turn
	last_turn = turn
	if turn == previous or not enabled or voices.is_empty() or data.journal.is_empty():
		return
	if previous == -1 and turn > 0:
		return
	var speakers := profiles(data)
	for entry in data.journal.slice(-mini(turn-previous, data.journal.size())):
		for line in entry.split("\n"):
			var name = line.get_slice(": ",0)
			if speakers.has(name) and ": " in line:
				say(name, speakers[name], line.substr(name.length()+2))
			elif turn == 0:
				say("DM","profile1",line)
