extends Node

var context_full := false

func setting(key: String, fallback: String) -> String:
	return OS.get_environment(key) if OS.has_environment(key) else fallback

func generate(chat: bool, prompt: String) -> String:
	context_full = false
	var role := "INSTRUCT" if chat else "BASE"
	var url := setting(role + "_URL", "http://127.0.0.1:8291/v1")
	var model := setting(role + "_MODEL", "thinkingmachines/Inkling-2-Mini" + ("" if chat else "-Base"))
	var headers := PackedStringArray(["Content-Type: application/json"])
	if OS.has_environment(role + "_KEY"):
		headers.append("Authorization: Bearer " + OS.get_environment(role + "_KEY"))
	var body := {"model":model, "temperature":0.1 if chat else 0.75, "max_tokens":400 if chat else 144}
	if chat:
		body.messages = [{"role":"user","content":prompt}]
		url += "/chat/completions"
	else:
		body.prompt = prompt
		body.stop = ["\nPlayer", "\nDM:", "\n\n", "\nGM:", "\nTable:"]
		url += "/completions"
	var http := HTTPRequest.new()
	add_child(http)
	http.timeout = 1800
	http.body_size_limit = 1048576
	if http.request(url, headers, HTTPClient.METHOD_POST, JSON.stringify(body)) != OK:
		http.queue_free()
		return ""
	var response = await http.request_completed
	http.queue_free()
	if response[1] == 413:
		context_full = true
		return ""
	if response[1] != 200:
		push_warning(role + " HTTP " + str(response[1]))
		return ""
	var obj = JSON.parse_string(response[3].get_string_from_utf8())
	if not obj is Dictionary or not obj.get("choices") is Array or obj.choices.is_empty():
		return ""
	var choice = obj.choices[0]
	if not choice is Dictionary:
		return ""
	var data = choice.get("message") if chat else choice
	if not data is Dictionary:
		return ""
	var value = data.get("content" if chat else "text")
	return value.strip_edges().left(1200) if value is String else ""

func structured(prompt: String) -> Dictionary:
	var result := await generate(true, prompt + "\nReturn ONLY a JSON object. No commentary.")
	var parser := JSON.new()
	if parser.parse(result.trim_prefix("```json").trim_suffix("```").strip_edges()) != OK:
		return {}
	return parser.data if parser.data is Dictionary else {}
