extends Node

const CONFIG_PATH = "user://model_config.json"
const DEFAULTS = {
	"base_temp": 0.72,
	"base_min_p": 0.06,
	"base_top_p": 0.90,
	"base_rep_penalty": 1.05,
	"base_rep_window": 96,
	"base_presence": 0.00,
	"base_max_tokens": 100,
	"instruct_temp": 0.10,
	"loom_branches": 3,
	"review_guard": true
}
const PRESETS = {
	"Balanced DM":    {"base_temp":0.72,"base_min_p":0.06,"base_top_p":0.90,"base_rep_penalty":1.05,"base_rep_window":96, "base_presence":0.00,"base_max_tokens":100,"instruct_temp":0.10,"loom_branches":3,"review_guard":true},
	"Tight & Grounded":{"base_temp":0.60,"base_min_p":0.07,"base_top_p":0.88,"base_rep_penalty":1.04,"base_rep_window":96, "base_presence":0.00,"base_max_tokens":96, "instruct_temp":0.08,"loom_branches":3,"review_guard":true},
	"Wild Loom":      {"base_temp":0.92,"base_min_p":0.04,"base_top_p":0.95,"base_rep_penalty":1.06,"base_rep_window":128,"base_presence":0.05,"base_max_tokens":160,"instruct_temp":0.10,"loom_branches":4,"review_guard":false},
	"Deterministic":  {"base_temp":0.20,"base_min_p":0.10,"base_top_p":0.85,"base_rep_penalty":1.02,"base_rep_window":96, "base_presence":0.00,"base_max_tokens":96, "instruct_temp":0.00,"loom_branches":2,"review_guard":true}
}

var context_full := false
var config := DEFAULTS.duplicate()

func _ready():
	load_config()

static func default_config() -> Dictionary:
	var cfg := DEFAULTS.duplicate()
	if OS.has_environment("AND_LOOM_BRANCHES"):
		cfg.loom_branches = int(OS.get_environment("AND_LOOM_BRANCHES"))
	return cfg

static func sanitize(raw) -> Dictionary:
	var cfg := default_config()
	if not raw is Dictionary:
		return cfg
	cfg.base_temp = clampf(float(raw.get("base_temp", cfg.base_temp)), 0.0, 1.8)
	cfg.base_min_p = clampf(float(raw.get("base_min_p", cfg.base_min_p)), 0.0, 0.35)
	cfg.base_top_p = clampf(float(raw.get("base_top_p", cfg.base_top_p)), 0.5, 1.0)
	cfg.base_rep_penalty = clampf(float(raw.get("base_rep_penalty", cfg.base_rep_penalty)), 1.0, 1.6)
	cfg.base_rep_window = clampi(int(raw.get("base_rep_window", cfg.base_rep_window)), 16, 512)
	cfg.base_presence = clampf(float(raw.get("base_presence", cfg.base_presence)), 0.0, 1.5)
	cfg.base_max_tokens = clampi(int(raw.get("base_max_tokens", cfg.base_max_tokens)), 64, 400)
	cfg.instruct_temp = clampf(float(raw.get("instruct_temp", cfg.instruct_temp)), 0.0, 1.0)
	var branches := int(raw.get("loom_branches", cfg.loom_branches))
	cfg.loom_branches = 0 if branches == 0 else clampi(branches, 2, 5)
	cfg.review_guard = bool(raw.get("review_guard", cfg.review_guard))
	return cfg

func load_config():
	if FileAccess.file_exists(CONFIG_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(CONFIG_PATH))
		config = sanitize(parsed)
	else:
		config = default_config()

func apply_config(raw) -> Dictionary:
	config = sanitize(raw)
	var file := FileAccess.open(CONFIG_PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(config, "\t"))
	return config

func setting(key: String, fallback: String) -> String:
	return OS.get_environment(key) if OS.has_environment(key) else fallback

func generate(chat: bool, prompt: String) -> String:
	return await generate_with(chat, prompt, {})

func generate_with(chat: bool, prompt: String, overrides: Dictionary = {}) -> String:
	context_full = false
	var role := "INSTRUCT" if chat else "BASE"
	var url := setting(role + "_URL", "http://127.0.0.1:8291/v1")
	var model := setting(role + "_MODEL", "thinkingmachines/Inkling-2-Mini" + ("" if chat else "-Base"))
	var headers := PackedStringArray(["Content-Type: application/json"])
	if OS.has_environment(role + "_KEY"):
		headers.append("Authorization: Bearer " + OS.get_environment(role + "_KEY"))
	var temp: float = float(overrides.get("temperature", config.instruct_temp if chat else config.base_temp))
	var max_tok: int = int(overrides.get("max_tokens", 400 if chat else config.base_max_tokens))
	var body := {
		"model": model,
		"temperature": clampf(temp, 0.0, 1.8),
		"max_tokens": clampi(max_tok, 1, 800)
	}
	if chat:
		body.messages = [{"role":"user","content":prompt}]
		url += "/chat/completions"
	else:
		body.prompt = prompt
		body.stop = ["\nPlayer", "\nDM:", "\n\n", "\nGM:", "\nTable:"]
		body.top_p = float(overrides.get("top_p", config.base_top_p))
		body.min_p = float(overrides.get("min_p", config.base_min_p))
		var rep_p: float = float(overrides.get("repetition_penalty", config.base_rep_penalty))
		var rep_w: int = int(overrides.get("repetition_context_size", config.base_rep_window))
		body.repetition_penalty = rep_p
		body.repeat_penalty = rep_p
		body.repetition_context_size = rep_w
		body.repeat_last_n = rep_w
		body.presence_penalty = float(overrides.get("presence_penalty", config.base_presence))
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

func stream_generate(chat: bool, prompt: String, on_chunk := Callable(), overrides: Dictionary = {}) -> String:
	context_full = false
	var role := "INSTRUCT" if chat else "BASE"
	var root := setting(role + "_URL", "http://127.0.0.1:8291/v1")
	var model := setting(role + "_MODEL", "thinkingmachines/Inkling-2-Mini" + ("" if chat else "-Base"))
	var endpoint := root + ("/chat/completions" if chat else "/completions")
	var stripped := endpoint.trim_prefix("http://").trim_prefix("https://")
	var use_tls := endpoint.begins_with("https://")
	var slash := stripped.find("/")
	var host_port := stripped.left(slash) if slash >= 0 else stripped
	var path := stripped.substr(slash) if slash >= 0 else "/"
	var colon := host_port.rfind(":")
	var host := host_port.left(colon) if colon >= 0 else host_port
	var port := int(host_port.substr(colon + 1)) if colon >= 0 else (443 if use_tls else 80)
	var temp: float = float(overrides.get("temperature", config.instruct_temp if chat else config.base_temp))
	var max_tok: int = int(overrides.get("max_tokens", 400 if chat else config.base_max_tokens))
	var body := {
		"model": model,
		"temperature": clampf(temp, 0.0, 1.8),
		"max_tokens": clampi(max_tok, 1, 800),
		"stream": true
	}
	if chat:
		body.messages = [{"role": "user", "content": prompt}]
	else:
		body.prompt = prompt
		body.stop = ["\nPlayer", "\nDM:", "\n\n", "\nGM:", "\nTable:"]
		body.top_p = float(overrides.get("top_p", config.base_top_p))
		body.min_p = float(overrides.get("min_p", config.base_min_p))
	var headers := PackedStringArray(["Content-Type: application/json", "Accept: text/event-stream"])
	if OS.has_environment(role + "_KEY"):
		headers.append("Authorization: Bearer " + OS.get_environment(role + "_KEY"))
	var client := HTTPClient.new()
	if client.connect_to_host(host, port, TLSOptions.client() if use_tls else null) != OK:
		return await generate_with(chat, prompt, overrides)
	while client.get_status() in [HTTPClient.STATUS_CONNECTING, HTTPClient.STATUS_RESOLVING]:
		client.poll()
		await get_tree().process_frame
	if client.get_status() != HTTPClient.STATUS_CONNECTED:
		return await generate_with(chat, prompt, overrides)
	if client.request(HTTPClient.METHOD_POST, path, headers, JSON.stringify(body)) != OK:
		return await generate_with(chat, prompt, overrides)
	while client.get_status() == HTTPClient.STATUS_REQUESTING:
		client.poll()
		await get_tree().process_frame
	var code := client.get_response_code()
	if code == 413:
		context_full = true
		return ""
	if code != 200:
		return await generate_with(chat, prompt, overrides)
	var assembled := ""
	var buf := ""
	while client.get_status() == HTTPClient.STATUS_BODY:
		client.poll()
		var chunk := client.read_response_body_chunk()
		if chunk.is_empty():
			await get_tree().process_frame
			continue
		buf += chunk.get_string_from_utf8()
		var nl := buf.find("\n")
		while nl >= 0:
			var line := buf.left(nl).strip_edges()
			buf = buf.substr(nl + 1)
			if line.begins_with("data: "):
				var payload := line.substr(6).strip_edges()
				if payload != "[DONE]":
					var parsed = JSON.parse_string(payload)
					if parsed is Dictionary and parsed.get("choices") is Array and not parsed.choices.is_empty():
						var c = parsed.choices[0]
						var piece := ""
						if c is Dictionary:
							if chat and c.get("delta") is Dictionary:
								piece = str(c.delta.get("content", ""))
							elif not chat:
								piece = str(c.get("text", ""))
						if not piece.is_empty():
							assembled += piece
							if on_chunk.is_valid():
								on_chunk.call(piece)
			nl = buf.find("\n")
	client.close()
	return assembled.strip_edges().left(1200)
