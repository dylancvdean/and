extends RefCounted

# Campaign Presets (5 editable model roles with inline user documentation)
# and Session-Zero DM Secret Seeder.

const Campaign = preload("res://game/campaign.gd")

const ROLE_DOCS = {
	"dm_narrator": {
		"title": "DM Narrator (Base Model)",
		"summary": "Controls prose voice, sensory detail, pacing, and tabletop tone. Runs on the untuned Base model."
	},
	"rules_planner": {
		"title": "Rules & Turn Planner (Instruct)",
		"summary": "Controls how freeform player actions map to 5e checks, DCs, Rule-of-Cool leniency, and world effects."
	},
	"world_seeder": {
		"title": "World & Secret Seeder (Instruct)",
		"summary": "Controls session-zero generation of starting locations, multi-NPC casts, factions, and hidden DM secrets."
	},
	"npc_voices": {
		"title": "NPC & Companion Voices (Base / Instruct)",
		"summary": "Controls character dialogue cadence, regional dialect, and companion interjection style."
	},
	"offscreen_sim": {
		"title": "Offscreen World Simulator (Instruct)",
		"summary": "Controls how factions act while time passes, how rumors travel, and how unresolved threats escalate."
	}
}

const BUILTIN = {
	"dark_fantasy": {
		"id": "dark_fantasy",
		"name": "Gritty Dark Fantasy",
		"description": "Rain-slicked stone, fragile truces, hard consequences, and grounded low-to-mid magic.",
		"roles": {
			"dm_narrator": "Write grounded, tactile dark-fantasy tabletop DM prose—iron, mud, tallow smoke, weather, consequence. 2-3 vivid sentences. Never sound like an assistant.",
			"rules_planner": "Adjudicate actions fairly by 5e rules. Reward clever use of environment and leverage with Rule-of-Cool DC discounts, but enforce real risk on reckless stunts.",
			"world_seeder": "Seed a tense frontier region with morally gray factions, desperate locals, hidden betrayals, and ancient buried dangers.",
			"npc_voices": "Give every NPC a guarded, earthy voice shaped by trade, superstition, and self-interest. Companions speak plainly and remember slights.",
			"offscreen_sim": "Factions press advantages ruthlessly when unchecked. Rumors distort slightly as they travel from site to site."
		}
	},
	"high_magic": {
		"id": "high_magic",
		"name": "High-Magic Frontier",
		"description": "Arcane skyships, rival wizard enclaves, planar rifts, and bold heroic adventure.",
		"roles": {
			"dm_narrator": "Write vivid, wondrous high-fantasy DM prose full of arcane light, ancient ruins, and heroic momentum. 2-3 punchy sentences. Never sound like an assistant.",
			"rules_planner": "Encourage creative spellcraft and heroic stunts under 5e rules. Offer clear skill/arcana checks with meaningful magical consequences.",
			"world_seeder": "Seed a vibrant frontier of arcane academies, relic hunters, planar anomalies, and ambitious guild patrons with hidden agendas.",
			"npc_voices": "Give NPCs colorful, expressive voices—fast-talking artificers, proud archmages, bold sellswords. Companions banter warmly.",
			"offscreen_sim": "Arcane anomalies expand and rival expeditions race to claim relics when the party lingers."
		}
	},
	"city_intrigue": {
		"id": "city_intrigue",
		"name": "City of Masks & Knives",
		"description": "Noble conspiracies, thieves' guilds, courtroom leverage, and urban heists.",
		"roles": {
			"dm_narrator": "Write razor-sharp urban intrigue DM prose—whispered parlors, lantern-lit alleys, veiled threats, and social tells. 2-3 sentences. Never sound like an assistant.",
			"rules_planner": "Emphasize social checks (Persuasion, Deception, Insight), stealth, sleight of hand, witnesses, and leverage. Escalate cleanly when covers blow.",
			"world_seeder": "Seed a layered city ward with competing noble houses, a corrupt watch, an underground fence network, and interlocking blackmail.",
			"npc_voices": "NPCs speak in subtext, polite threats, and street cant. Every witness has a price or a grudge.",
			"offscreen_sim": "Political alliances shift, bounties rise, and witnesses talk if loose ends are left behind."
		}
	},
	"blank_sandbox": {
		"id": "blank_sandbox",
		"name": "Custom Blank Sandbox",
		"description": "Clean neutral tabletop defaults ready for your own setting and prompt instructions.",
		"roles": {
			"dm_narrator": "Write clear, evocative 5e tabletop DM narration grounded strictly in engine facts. 2-3 sentences. Never sound like an assistant.",
			"rules_planner": "Translate player intent into fair 5e checks and validated atomic world effects.",
			"world_seeder": "Generate an open-ended starting region, cast, factions, and hidden secrets matching the campaign title and premise.",
			"npc_voices": "Voice each NPC and companion distinctly according to their bio, role, and relationship to the party.",
			"offscreen_sim": "Advance faction agendas and spread news logically as campaign time passes."
		}
	}
}

static func list_builtin() -> Array:
	var out := []
	for id in BUILTIN:
		out.append(BUILTIN[id].duplicate(true))
	return out

static func get_builtin(id: String) -> Dictionary:
	return BUILTIN[id].duplicate(true) if id in BUILTIN else {}

static func create_custom(name: String, base_id := "blank_sandbox", overrides := {}) -> Dictionary:
	var preset := get_builtin(base_id)
	if preset.is_empty():
		preset = get_builtin("blank_sandbox")
	preset.id = "custom_" + name.to_snake_case().left(24)
	preset.name = name.strip_edges().left(64)
	if overrides.has("description"):
		preset.description = str(overrides.description).strip_edges().left(240)
	var role_ov: Dictionary = overrides.get("roles", {})
	for role in Campaign.PRESET_ROLES:
		if role in role_ov and str(role_ov[role]).strip_edges().length() > 0:
			preset.roles[role] = str(role_ov[role]).strip_edges().left(1200)
	return preset

static func update_role(preset: Dictionary, role: String, instruction: String) -> bool:
	if role not in Campaign.PRESET_ROLES or not preset.get("roles") is Dictionary:
		return false
	var clean := instruction.strip_edges().left(1200)
	if clean.is_empty():
		return false
	preset.roles[role] = clean
	return true

static func valid_preset(preset) -> bool:
	if not preset is Dictionary or str(preset.get("name", "")).strip_edges().is_empty():
		return false
	var roles = preset.get("roles")
	if not roles is Dictionary:
		return false
	for role in Campaign.PRESET_ROLES:
		var text = roles.get(role)
		if not text is String or text.strip_edges().is_empty() or text.length() > 1200:
			return false
	return true

static func valid_secrets(secrets) -> bool:
	if not secrets is Dictionary:
		return false
	return secrets.get("factions") is Array and secrets.get("npcs") is Dictionary \
		and secrets.get("clues") is Array and secrets.get("notes") is String

static func _fallback_secrets(s: Dictionary) -> Dictionary:
	var title: String = str(s.get("title", "the frontier"))
	var npc_secrets := {}
	for aid in s.get("actors", {}):
		var a: Dictionary = s.actors[aid]
		if a.get("control") == "npc":
			npc_secrets[aid] = {
				"name": a.name,
				"secret": "%s is quietly passing information about %s to an unseen patron." % [a.name, title],
				"reveal_dc": 14
			}
	return {
		"factions": [
			{"name": "The Red Ledger", "agenda": "Seize control of trade routes around %s by framing local authorities." % title}
		],
		"npcs": npc_secrets,
		"clues": [
			"A wax-sealed ledger hidden in a locked strongbox links the local watch to the smuggling ring."
		],
		"notes": "Private DM truth for %s: the surface crisis masks a deliberate power grab." % title
	}

# Session-Zero Secret Seeder: runs before Turn 1 to populate host-private `s.secrets`.
static func seed_secrets(s: Dictionary, models = null) -> Dictionary:
	var fallback := _fallback_secrets(s)
	if not models:
		s.secrets = fallback
		return s.secrets
	var roster := []
	for aid in s.get("party_ids", []):
		if aid in s.actors:
			var a: Dictionary = s.actors[aid]
			roster.append({"name": a.name, "species": a.species, "bio": a.bio})
	var npcs := []
	for aid in s.get("actors", {}):
		var a: Dictionary = s.actors[aid]
		if a.get("control") == "npc":
			npcs.append({"id": aid, "name": a.name, "disposition": a.disposition})
	var seeder_guide: String = str(s.get("preset", {}).get("roles", {}).get("world_seeder", ""))
	var prompt := """Session-Zero Secret Seeder.
Instructions: %s
Campaign title: %s
Party: %s
Known NPCs: %s
Generate private DM-only secrets to seed the campaign before Turn 1. Return ONLY JSON with keys:
- "factions": array of 1-3 {"name":"...","agenda":"hidden true goal"}
- "npcs": object mapping npc id -> {"name":"...","secret":"what they hide","reveal_dc":12..18}
- "clues": array of 2-4 hidden physical/social clues the party can uncover
- "notes": concise private DM truth (under 400 chars)""" % [
		seeder_guide, str(s.get("title", "")), JSON.stringify(roster), JSON.stringify(npcs)
	]
	var proposed = await models.structured(prompt)
	if valid_secrets(proposed) and not str(proposed.notes).strip_edges().is_empty():
		s.secrets = {
			"factions": proposed.factions.slice(0, 4),
			"npcs": proposed.npcs,
			"clues": proposed.clues.slice(0, 6),
			"notes": str(proposed.notes).strip_edges().left(800)
		}
		return s.secrets
	s.secrets = fallback
	return s.secrets

# Host-only helpers for optional "Peek / Edit Secrets" toggle at setup.
static func peek_secrets(s: Dictionary) -> Dictionary:
	return s.get("secrets", {}).duplicate(true)

static func edit_secrets(s: Dictionary, patch: Dictionary) -> bool:
	var merged: Dictionary = s.get("secrets", {}).duplicate(true)
	for key in ["factions", "npcs", "clues", "notes"]:
		if key in patch:
			merged[key] = patch[key]
	if not valid_secrets(merged):
		return false
	s.secrets = merged
	return true
