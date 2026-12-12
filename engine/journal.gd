extends RefCounted

const Store = preload("res://engine/store.gd")
const PAGE = 8
const SCAN_LIMIT = 512
const QUERY_LIMIT = 80

# The cursor is an exclusive turn number. Never accept a file name or digest
# from a client. Only immutable pages linked by this campaign can be read.
static func search(s: Dictionary, before: int, query: String) -> Dictionary:
	var result := {"before":before,"query":query,"rows":[],"next":-1,"error":""}
	if before < -1 or query.length() > QUERY_LIMIT:
		result.error = "Invalid history request."
		return result
	var cursor: int = s.turn if before == -1 else mini(before - 1,s.turn)
	var floor_turn := maxi(0,cursor-SCAN_LIMIT+1)
	var needle := query.strip_edges()
	var journal: Array = s.journal
	var start: int = s.turn + 1 - journal.size()
	while cursor >= floor_turn and result.rows.size() < PAGE:
		if cursor < start:
			start = cursor - cursor % Store.PAGE_SIZE
			journal = Store.page(s.pages[start / Store.PAGE_SIZE])
			if journal.is_empty():
				result.error = "A saved page is missing or damaged."
				return result
		var entry: String = journal[cursor-start]
		if needle.is_empty() or entry.findn(needle) >= 0:
			result.rows.append({"turn":cursor,"text":entry})
		cursor -= 1
	if cursor >= 0:
		result.next = cursor+1
	return result
