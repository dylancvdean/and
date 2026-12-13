extends RefCounted

const POSTS = {"court":"keeper","quay":"pilot","archive":"archivist","fen":"tender"}
const COLORS = ["c98b5b","7da38c","9c87c4","c47b7b","7a65ef","a27852"]
const VOICES = ["profile1","profile2","profile3","profile4","profile5","profile6","profile7","profile8"]
const GOALS = [
	"Keep this place open to anyone caught on the road after dark.",
	"Put aside enough provisions to see the next hard season through.",
	"Make a fair living without owing favors to the neighboring crews.",
	"Leave a record of who passed through and what they learned.",
	"Find a dependable apprentice before the roads close.",
	"Keep the peace long enough to bring the local families together.",
	"Repair the old tools before taking on any new obligations.",
	"Earn a reputation for keeping promises to travelers."
]

static func post_at(site: String) -> String:
	return POSTS.get(site,site)

static func site_of(post: String) -> String:
	return POSTS.find_key(post) if post in POSTS.values() else post

static func current(s: Dictionary, site: String) -> String:
	return s.get("posts",{}).get(post_at(site),"")

static func home(s: Dictionary, person: String) -> String:
	var post: String = s.get("residents",{}).get(person,{}).get("post","")
	return site_of(post)

static func on_duty(s: Dictionary, person: String) -> bool:
	return not person.is_empty() and current(s,home(s,person)) == person and not s.get("chronicle",{}).get("fates",{}).has(person)

static func add(s: Dictionary, post: String, person: Dictionary) -> String:
	var id := post
	var number := 1
	while id in s.residents:
		number += 1
		id = "%s:%d" % [post,number]
	person.post = post
	s.residents[id] = person
	return id

static func successor(s: Dictionary, id: String, name: String, index: int) -> String:
	var previous: Dictionary = s.residents[id]
	var color: String = COLORS[index % COLORS.size()]
	if color == previous.appearance:
		color = COLORS[(index + 1) % COLORS.size()]
	var voice: String = VOICES[index % VOICES.size()]
	if voice == previous.voice:
		voice = VOICES[(index + 1) % VOICES.size()]
	var goal: String = GOALS[index % GOALS.size()]
	if goal == previous.goal:
		goal = GOALS[(index + 1) % GOALS.size()]
	var successor_id := add(s,previous.post,{"name":name,"role":previous.role,"goal":goal,
		"appearance":color,"voice":voice,"contacts":{},"bonds":{}})
	s.posts[previous.post] = successor_id
	return successor_id
