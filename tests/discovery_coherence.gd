extends SceneTree

const Sites = preload("res://game/sites.gd")
const Stories = preload("res://game/stories.gd")
const Quests = preload("res://game/quests.gd")
const Party = preload("res://game/party.gd")

func _initialize():
	run.call_deferred()

func run():
	var template: Dictionary = Stories.TEMPLATES[0]
	var story := await Stories.create(template.title, "Dolphins recover a lost song at sea.", template.biome, null)
	var pc := Party.create("Rowan", "Guardian", false)
	pc.site = "court"
	var s := {"story":story,"party":{"host":pc},"posts":{"keeper":"keeper","pilot":"pilot"},
		"world":{"id":"court","places":{"court":{"features":[]}}}}
	assert(Quests.ensure(s).leads.is_empty())
	assert("Aldric" not in Quests.brief(s) and "Aldric" not in Sites._secret_line(s, 1))
	for kind in ["notice_board","fallen","cellar_door","locked"]:
		assert(Quests.on_site(s,kind,pc).is_empty())
	assert("No gold spent" in Quests.barter(s,"host","rumor"))
	assert(s.quests.gold == 12 and s.quests.keys.is_empty() and s.quests.evidence.is_empty())
	Quests.on_fact(s,{"kind":"agenda","site":"court","faction":"threat"},{"site_name":"Shoals","faction_name":"Pirates"})
	assert("Shoals" in Quests.brief(s))

	s.secrets = {"clues":["A hidden score."]}
	var rng := RandomNumberGenerator.new()
	for kind in ["bookshelf","secret","fallen"]:
		var seen := []
		for i in 50:
			rng.seed = i
			var trial := s.duplicate(true)
			var f := {"kind":kind,"at":123,"used":false}
			trial.world.places.court.features = [f]
			var outcome := Sites.resolve(trial,f,Sites.KINDS[kind][1],"host",rng)
			assert(outcome)
			var revealed := "A hidden score." in outcome
			assert(f.used == revealed)
			trial.secrets.clues = ["New hidden message."]
			var reloaded = JSON.parse_string(JSON.stringify(trial))
			assert(Sites.discovered_lore(reloaded) == (["A hidden score."] if revealed else []))
			if revealed not in seen:
				seen.append(revealed)
			if seen.size() == 2:
				break
		assert(seen.size() == 2)

	s.story = await Stories.create(template.title,template.premise,template.biome,null)
	s.erase("quests")
	assert(Quests.on_site(s,"notice_board",pc))
	assert(not Quests.on_talk(s,"court",pc,"Hello","keeper"))
	assert(not Quests.has_key(s))
	assert(Quests.on_talk(s,"court",pc,"May I have the key?","keeper"))
	assert(Quests.on_site(s,"cellar_door",pc))
	s.world.id = "quay"
	for line in ["Hello","I won't present the evidence","I show the evidence if you pay me"]:
		assert(not Quests.on_talk(s,"quay",pc,line,"pilot"))
	assert(not Quests.on_talk(s,"quay",pc,"I present the evidence","bystander"))
	assert(Quests.on_talk(s,"quay",pc,"I present the evidence","pilot"))
	assert(not Quests.on_talk(s,"quay",pc,"I present the evidence","pilot"))
	print("PASS discoveries, campaign isolation and explicit quest handoffs")
	quit()
