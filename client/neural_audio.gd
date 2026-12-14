extends Node

# Local Neural TTS Hook (Kokoro / Piper) + Layered Ambient Soundscape & Foley SFX Router.
# Falls back gracefully to OS TTS when no neural TTS endpoint is configured.

signal sfx_triggered(event_name: String)
signal speech_dispatched(backend: String, voice: String, text: String)

const SFX_EVENTS = [
	"dice_roll", "dice_crit", "sword_hit", "bow_twang",
	"spell_cast", "lock_click", "coin_clink", "footstep"
]
const AMBIENCE_BEDS = ["tavern_hearth", "rain_cobbles", "crypt_drips", "forge_embers", "forest_wind"]

var neural_tts_url := "" # e.g. "http://127.0.0.1:8880/v1/audio/speech" (Kokoro/Piper)
var current_bed := ""
var muted := false
var last_event := ""

func configure_neural_tts(endpoint_url: String) -> void:
	neural_tts_url = endpoint_url.strip_edges()

func set_ambience_bed(bed_name: String) -> bool:
	if bed_name not in AMBIENCE_BEDS:
		return false
	current_bed = bed_name
	return true

func play_sfx(event_name: String) -> bool:
	if muted or event_name not in SFX_EVENTS:
		return false
	last_event = event_name
	sfx_triggered.emit(event_name)
	return true

func speak(text: String, voice_profile := "profile1") -> Dictionary:
	var clean := text.strip_edges()
	if muted or clean.is_empty():
		return {"dispatched": false, "backend": "none"}
	var backend := "neural_local" if not neural_tts_url.is_empty() else "os_tts"
	speech_dispatched.emit(backend, voice_profile, clean)
	return {"dispatched": true, "backend": backend, "voice": voice_profile}
