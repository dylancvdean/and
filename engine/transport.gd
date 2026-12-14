extends RefCounted

# Encrypted LAN & Internet Multiplayer Transport, Invite Codes, Seat Recovery,
# Turn-Contention Queue & Co-op Dialogue Eavesdropping.

const MAX_QUEUE = 16

var crypto := Crypto.new()
var server_key: CryptoKey
var server_cert: X509Certificate
var invite_secret := ""
var invite_code := ""
var seat_tokens := {}       # seat_id -> {"hash": sha256, "peer_id": int, "actor_id": String}
var companion_owners := {}  # companion_actor_id -> seat_id
var turn_queue := []        # FIFO queue of {"seat_id": String, "actor_id": String, "action": String}
var paused := false

func init_host_session(host_cn := "CN=and-rpg-host,O=AndEngine,C=US") -> Dictionary:
	server_key = crypto.generate_rsa(2048)
	server_cert = crypto.generate_self_signed_certificate(server_key, host_cn)
	invite_secret = crypto.generate_random_bytes(24).hex_encode()
	invite_code = generate_invite()
	return {
		"ok": server_key != null and server_cert != null,
		"invite_code": invite_code,
		"fingerprint": server_cert.save_to_string().sha256_text().left(16)
	}

func host_dtls_options() -> TLSOptions:
	if not server_key or not server_cert:
		return null
	return TLSOptions.server(server_key, server_cert)

func client_dtls_options(trusted_cert: X509Certificate = null) -> TLSOptions:
	if trusted_cert:
		return TLSOptions.client_unsafe(trusted_cert)
	return TLSOptions.client_unsafe()

func generate_invite(passphrase := "") -> String:
	var nonce := crypto.generate_random_bytes(4).hex_encode().to_upper()
	var sig := (invite_secret + ":" + nonce + ":" + passphrase).sha256_text().left(8).to_upper()
	invite_code = "%s-%s" % [nonce, sig]
	return invite_code

func verify_invite(code: String, passphrase := "") -> bool:
	var parts := code.strip_edges().to_upper().split("-", false)
	if parts.size() != 2 or invite_secret.is_empty():
		return false
	var expected := (invite_secret + ":" + parts[0] + ":" + passphrase).sha256_text().left(8).to_upper()
	return parts[1] == expected

func issue_seat(seat_id: String, peer_id: int, actor_id: String) -> String:
	var raw_token := crypto.generate_random_bytes(24).hex_encode()
	seat_tokens[seat_id] = {
		"hash": (invite_secret + ":" + raw_token).sha256_text(),
		"peer_id": peer_id,
		"actor_id": actor_id
	}
	return raw_token

func reclaim_seat(seat_id: String, raw_token: String, new_peer_id: int) -> bool:
	if seat_id not in seat_tokens:
		return false
	var expected_hash: String = str(seat_tokens[seat_id].hash)
	if (invite_secret + ":" + raw_token).sha256_text() != expected_hash:
		return false
	seat_tokens[seat_id].peer_id = new_peer_id
	return true

func assign_companion(companion_actor_id: String, seat_id: String) -> bool:
	if seat_id not in seat_tokens:
		return false
	companion_owners[companion_actor_id] = seat_id
	return true

func can_control(seat_id: String, actor_id: String) -> bool:
	if seat_id not in seat_tokens:
		return false
	if seat_tokens[seat_id].actor_id == actor_id:
		return true
	return companion_owners.get(actor_id, "") == seat_id

func enqueue_turn(seat_id: String, actor_id: String, action: String) -> bool:
	if paused or turn_queue.size() >= MAX_QUEUE or not can_control(seat_id, actor_id):
		return false
	turn_queue.append({"seat_id": seat_id, "actor_id": actor_id, "action": action})
	return true

func dequeue_turn() -> Dictionary:
	if paused or turn_queue.is_empty():
		return {}
	return turn_queue.pop_front()

# Co-op Dialogue Eavesdropping: returns all active seats whose actor is at the same site.
func dialogue_listeners(s: Dictionary, site_id: String) -> Array:
	var peers := []
	for seat_id in seat_tokens:
		var aid: String = str(seat_tokens[seat_id].actor_id)
		if aid in s.get("actors", {}) and str(s.actors[aid].site_id) == site_id and s.actors[aid].alive:
			peers.append({"seat_id": seat_id, "peer_id": int(seat_tokens[seat_id].peer_id), "actor_id": aid})
	return peers
