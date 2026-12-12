extends SceneTree

const Stories = preload("res://game/stories.gd")

class Models:
	var prompts := []
	var calls := []
	var result := "A baker has opened a shop on a cloud. The price of bread is a song."
	var bad := ""

	func generate(chat,prompt):
		assert(not chat)
		prompts.append(prompt)
		return result

	func structured(prompt):
		calls.append(prompt)
		var pair := {}
		var index := 2 if "A is an interior" in prompt else 0
		for i in range(index,index+2):
			pair["A" if i == index else "B"] = {"name":["Cloud Shop","Song Market","Mill","Sun Hill"][i],
				"npc":["Noma","Ashe","Gwen","Finn"][i],"role":"Singer","goal":"I want to sing.",
				"description":"A songbird listens."}
		if index == 2:
			if bad == "duplicate":
				pair.B.npc = "noma"
			elif bad == "extra":
				pair.A.grant = "bread"
		return pair

func _initialize():
	run.call_deferred()

func run():
	assert(Stories.TEMPLATES.size() == 3)
	for template in Stories.TEMPLATES:
		var story := await Stories.create(template.title,template.premise,template.biome,null)
		assert(Stories.valid(story))
		assert(Stories.valid(JSON.parse_string(JSON.stringify(story))))
		assert(story.premise == template.premise and story.title == template.title)
		assert(story.sites.court.npc == Stories.CASTS[template.biome][0][1])
		var first: String = story.sites.court.npc
		story.sites.court.npc = "Rowan"
		assert(not Stories.valid(story) and Stories.CASTS[template.biome][0][1] == first)
		var empty := await Stories.create("","",template.biome,null)
		assert(Stories.valid(empty))
	var models := Models.new()
	assert(await Stories.draft("","",null) == "")
	assert(await Stories.draft("","",models) == models.result)
	assert("D&D 5e" in models.prompts[0] and models.prompts[0].ends_with("DM:"))
	models.result += "\nPlayer: I leave."
	var inspiration := await Stories.draft("Cloud","Flying ovens",models)
	assert("Flying ovens" in models.prompts.back() and not "Player" in inspiration)
	models.result = "DM notes: This is a test"
	assert(await Stories.draft("","",models) == "")
	models.result = "The mill lies to the east."
	var premise := "Ovens hang from the clouds.\nBread costs one song."
	var custom := await Stories.create("The Sky Loaf",premise,"grove",models)
	assert(custom.premise == premise and custom.sites.court.name == "Cloud Shop")
	assert(models.calls.size() == 2 and "Cloud Shop" in models.calls[1])
	assert(premise in models.prompts.back() and premise in models.calls[0] and premise in models.calls[1])
	for bad in ["duplicate","extra"]:
		models.bad = bad
		var fallback := await Stories.create("The Sky Loaf",premise,"grove",models)
		assert(Stories.valid(fallback) and fallback.premise == premise)
		assert(fallback.sites.court.name == "Cloud Shop" and fallback.sites.quay.npc == "Ashe")
		assert(fallback.sites.fen.npc != "noma" and not fallback.sites.archive.has("grant"))
	for name in ["", "Rowan", "rowan", "Lark", "Tess", "Orin", "Noma", "DM", "Table: forced", "A\nB", "A".repeat(33)]:
		var changed: Dictionary = custom.duplicate(true)
		changed.sites.fen.npc = name
		assert(not Stories.valid(changed),name)
	for bad in [null,{},[],{"biome":"frost","title":"A","premise":"B","sites":[] }]:
		assert(not Stories.valid(bad))
	assert((await Stories.create("x","y","bog",null)).is_empty())
	assert((await Stories.create("x".repeat(65),"y","frost",null)).is_empty())
	assert((await Stories.create("x","y".repeat(1201),"frost",null)).is_empty())
	assert((await Stories.create("x","y".repeat(1200),"frost",null)).premise.length() == 1200)
	assert(await Stories.draft("x","y".repeat(1198)+"\nz",models) == models.result)
	if "--live" in OS.get_cmdline_user_args():
		var provider = preload("res://inference/models.gd").new()
		root.add_child(provider)
		var blank := await Stories.draft("","",provider)
		assert(blank,"No freeform draft")
		print("From scratch: ",blank)
		var seed := await Stories.draft("The Sky Loaf",premise,provider)
		assert(seed,"No draft from a seed")
		print("From seed: ",seed)
		var live := await Stories.create("The Sky Loaf",premise,"grove",provider)
		print("Generated locations: ",JSON.stringify(live))
		assert(Stories.valid(live) and live.premise == premise)
		if live.sites.court.name == "The Sky Loaf Approach":
			push_error("Model fell back to authored sites")
			quit(1)
			return
	print("PASS templates, editable pitch, raw generation, structured region, fallback and validation")
	quit()
