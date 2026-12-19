extends RefCounted

# Three-Tier Long-Horizon Memory Engine (zero extra embedding-model VRAM):
#   Tier 1: Unlimited indexed Chronicle Ledger (active tail + archived pages)
#   Tier 2: Living Entity / Faction / Quest Dossiers (<= 400 chars each)
#   Tier 3: Fast deterministic BM25 + Entity-Tag Episodic Retrieval (<5ms)

const ARCHIVE_CHUNK = 50
const ACTIVE_LIMIT = 80
const DOSSIER_MAX = 400

static func ensure(s: Dictionary) -> void:
	if not s.get("chronicle") is Dictionary:
		s.chronicle = {"version": 3, "next": 1, "facts": []}
	if not s.chronicle.has("archived_pages"):
		s.chronicle.archived_pages = [] # Array of {"page": int, "facts": Array}
	if not s.get("dossiers") is Dictionary:
		s.dossiers = {"actors": {}, "factions": {}, "quests": {}, "sites": {}}

static func record_fact(s: Dictionary, kind: String, text: String, meta := {}) -> Dictionary:
	ensure(s)
	var fid := int(s.chronicle.get("next", 1))
	s.chronicle.next = fid + 1
	var fact := {
		"id": fid,
		"turn": int(s.get("turn", 0)),
		"kind": kind.left(32),
		"site": str(meta.get("site", s.get("active_site", ""))),
		"actors": meta.get("actors", []).duplicate(),
		"factions": meta.get("factions", []).duplicate(),
		"quests": meta.get("quests", []).duplicate(),
		"public": bool(meta.get("public", true)),
		"text": text.strip_edges().left(240)
	}
	fact.source = str(meta.get("source","engine"))
	if meta.has("subject") and fact.public:
		if not s.chronicle.has("current"):
			s.chronicle.current = {}
		fact.subject = meta.subject
		fact.supersedes = s.chronicle.current.get(fact.subject,0)
		s.chronicle.current[fact.subject] = fid
	s.chronicle.facts.append(fact)
	# Auto-archive oldest chunk into Tier-1 archived pages so memory is unbounded
	if s.chronicle.facts.size() > ACTIVE_LIMIT:
		var chunk: Array = s.chronicle.facts.slice(0, ARCHIVE_CHUNK)
		s.chronicle.facts = s.chronicle.facts.slice(ARCHIVE_CHUNK)
		s.chronicle.archived_pages.append({
			"page": s.chronicle.archived_pages.size() + 1,
			"facts": chunk
		})
	# Auto-refresh Tier-2 dossiers for touched entities when fact is notable
	if fact.public and not fact.has("subject") and bool(meta.get("notable", kind in ["promise", "betrayal", "killed", "quest", "faction", "secret"])):
		for aid in fact.actors:
			update_dossier(s, "actors", str(aid), fact.text)
		for fac in fact.factions:
			update_dossier(s, "factions", str(fac), fact.text)
		for qid in fact.quests:
			update_dossier(s, "quests", str(qid), fact.text)
	return fact

static func total_facts(s: Dictionary) -> int:
	ensure(s)
	var total: int = s.chronicle.facts.size()
	for page in s.chronicle.archived_pages:
		total += page.facts.size()
	return total

static func update_dossier(s: Dictionary, bucket: String, entity_id: String, beat: String) -> String:
	ensure(s)
	if bucket not in s.dossiers or entity_id.is_empty():
		return ""
	var prev: String = str(s.dossiers[bucket].get(entity_id, ""))
	var clean := beat.strip_edges()
	if clean.is_empty():
		return prev
	var combined := clean if prev.is_empty() else (prev + " | " + clean)
	if combined.length() > DOSSIER_MAX:
		combined = combined.right(DOSSIER_MAX)
	s.dossiers[bucket][entity_id] = combined
	return combined

static func get_dossier(s: Dictionary, bucket: String, entity_id: String) -> String:
	ensure(s)
	return str(s.dossiers.get(bucket, {}).get(entity_id, ""))

static func _tokenize(text: String) -> PackedStringArray:
	var out := PackedStringArray()
	var cur := ""
	var low := text.to_lower()
	for i in low.length():
		var c := low.substr(i, 1)
		if (c >= "a" and c <= "z") or (c >= "0" and c <= "9"):
			cur += c
		elif not cur.is_empty():
			if cur.length() >= 3:
				out.append(cur)
			cur = ""
	if cur.length() >= 3:
		out.append(cur)
	return out

# Tier-3 BM25 + Entity-Tag Episodic Retriever across ALL active + archived facts.
static func retrieve(s: Dictionary, query_text: String, context_ids := {}, limit := 6) -> Array:
	ensure(s)
	var all_facts := []
	for page in s.chronicle.archived_pages:
		all_facts.append_array(page.facts)
	all_facts.append_array(s.chronicle.facts)
	# Exclude private facts before ranking, including from document frequencies.
	# Old bridge turn-zero entries were truncated prose that could omit the verdict.
	all_facts = all_facts.filter(func(f):
		if f.has("subject") and s.chronicle.get("current",{}).get(f.subject) != f.id:
			return false
		return f.get("public",false) == true and (f.kind != "turn" or int(f.turn) > 0))
	if all_facts.is_empty():
		return []

	var q_tokens := _tokenize(query_text)
	var q_set := {}
	for tok in q_tokens:
		q_set[tok] = true

	# Compute document frequencies for BM25 IDF
	var df := {}
	var doc_tokens := []
	var total_len := 0.0
	for f in all_facts:
		var toks := _tokenize(str(f.get("text", "")))
		doc_tokens.append(toks)
		total_len += float(toks.size())
		var seen := {}
		for t in toks:
			if t not in seen:
				seen[t] = true
				df[t] = int(df.get(t, 0)) + 1
	var n_docs := float(all_facts.size())
	var avg_dl := maxf(1.0, total_len / n_docs)
	var k1 := 1.5
	var b := 0.75

	var ctx_actors: Array = context_ids.get("actors", [])
	var ctx_site: String = str(context_ids.get("site", ""))
	var ctx_factions: Array = context_ids.get("factions", [])
	var ctx_quests: Array = context_ids.get("quests", [])

	var scored := []
	for i in all_facts.size():
		var f: Dictionary = all_facts[i]
		var toks: PackedStringArray = doc_tokens[i]
		var tf := {}
		for t in toks:
			tf[t] = int(tf.get(t, 0)) + 1
		var score := 0.0
		var dl := float(toks.size())
		for qt in q_set:
			var freq := float(tf.get(qt, 0))
			if freq > 0.0:
				var doc_f := float(df.get(qt, 1))
				var idf := log((n_docs - doc_f + 0.5) / (doc_f + 0.5) + 1.0)
				score += idf * ((freq * (k1 + 1.0)) / (freq + k1 * (1.0 - b + b * dl / avg_dl)))
		# Entity-tag boosts
		for aid in ctx_actors:
			if aid in f.get("actors", []):
				score += 2.5
		if not ctx_site.is_empty() and str(f.get("site", "")) == ctx_site:
			score += 1.0
		for fac in ctx_factions:
			if fac in f.get("factions", []):
				score += 1.5
		for qid in ctx_quests:
			if qid in f.get("quests", []):
				score += 2.0
		if f.get("kind") in ["promise", "betrayal", "killed", "secret"]:
			score += 1.25
		if score > 0.0:
			scored.append({"score": score, "fact": f})

	scored.sort_custom(func(a, b): return a.score > b.score if a.score != b.score else int(a.fact.id) > int(b.fact.id))
	var out := []
	for item in scored.slice(0, limit):
		out.append(item.fact)
	return out

static func format_recalled_block(s: Dictionary, query_text: String, context_ids := {}, limit := 6) -> String:
	var hits := retrieve(s, query_text, context_ids, limit)
	if hits.is_empty():
		return ""
	var lines := PackedStringArray()
	for f in hits:
		lines.append("[Turn %d · %s · %s] %s" % [int(f.turn), str(f.kind), str(f.get("source","history")), str(f.text)])
	return "Recalled History: Past reports may be obsolete. Current engine facts take priority.\n" + "\n".join(lines)
