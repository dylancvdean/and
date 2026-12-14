extends RefCounted

# Keep the opaque reconnect credential out of public snapshots and URLs.
# ENet is plaintext. Only use this prototype on a trusted LAN.
var peers := {}
var pending := {}

static func credential(address: String, profile: String) -> String:
	var path := "user://seat_" + (address + "/" + profile).sha256_text()
	if FileAccess.file_exists(path):
		return FileAccess.get_file_as_string(path)
	var key := Crypto.new().generate_random_bytes(32).hex_encode()
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return ""
	file.store_string(key)
	file.close()
	return key

func enqueue(peer: int, key: String):
	if peer > 1 and not peers.has(peer) and key.length() == 64 and key.is_valid_hex_number(false):
		pending[peer] = key.sha256_text()

func leave(peer: int):
	pending.erase(peer)
	peers.erase(peer)

func assign(peer: int, claims: Dictionary, party: Dictionary, combat: bool) -> String:
	if not pending.has(peer):
		return ""
	var fingerprint = pending[peer]
	var actor = claims.find_key(fingerprint)
	if actor == null:
		if combat:
			return ""
		if not claims.has("host"):
			actor = "host"
		else:
			# Replace an unclaimed AI companion first if one exists, otherwise open a new slot up to 4.
			for id in party:
				if id != "host" and id not in claims and party[id].get("ai", false):
					actor = id
					break
			if actor == null:
				if party.size() < 4:
					actor = "p" + str(party.size()+1)
				else:
					return ""
	if actor in peers.values():
		return ""
	claims[actor] = fingerprint
	peers[peer] = actor
	return actor
