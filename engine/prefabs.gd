extends RefCounted

# Prefab-First + Custom-Parametric 2.5D Location Generator.
# Curated modular 3D architectural & wilderness prefabs with typed population
# sockets, plus on-demand custom parametric synthesis validated for reachability.

const Entities = preload("res://engine/entities.gd")
const Campaign = preload("res://game/campaign.gd")

const ELEVATION_TIERS = [0, 5, 10, 15]

const PREFABS = {
	"tavern_hearth": {
		"name": "Hearth Tavern", "indoors": true, "lighting": "hearth", "floor": "oak",
		"width": 12, "height": 10, "elevation_tiers": [0, 5],
		"sockets": {
			"hearth": [18], "merchant_stall": [26], "guard_post": [42],
			"patron_seat": [35, 38, 52, 55], "loot_niche": [21], "secret_hatch": [68]
		},
		"portal_anchors": [4, 114]
	},
	"market_plaza": {
		"name": "Market Plaza", "indoors": false, "lighting": "daylight", "floor": "cobble",
		"width": 14, "height": 12, "elevation_tiers": [0, 5],
		"sockets": {
			"merchant_stall": [32, 38, 86], "guard_post": [18, 120],
			"patron_seat": [50, 54, 72], "loot_niche": [104]
		},
		"portal_anchors": [6, 84, 97, 160]
	},
	"watchtower": {
		"name": "Stone Watchtower", "indoors": true, "lighting": "torch", "floor": "flagstone",
		"width": 10, "height": 10, "elevation_tiers": [0, 10, 15],
		"sockets": {
			"guard_post": [15, 45, 75], "ambush_ledge": [12, 18], "loot_niche": [55], "secret_hatch": [85]
		},
		"portal_anchors": [5, 95]
	},
	"prison_cells": {
		"name": "Stone Gaol", "indoors": true, "lighting": "torch", "floor": "flagstone",
		"width": 12, "height": 8, "elevation_tiers": [0],
		"sockets": {
			"guard_post": [28, 32], "loot_niche": [44], "secret_hatch": [76]
		},
		"portal_anchors": [6, 90]
	},
	"noble_manor": {
		"name": "Noble Manor", "indoors": true, "lighting": "hearth", "floor": "marble",
		"width": 14, "height": 12, "elevation_tiers": [0, 10],
		"sockets": {
			"hearth": [20], "guard_post": [30, 110], "patron_seat": [48, 52], "loot_niche": [24, 90], "secret_hatch": [66]
		},
		"portal_anchors": [7, 161]
	},
	"temple_nave": {
		"name": "Sanctuary Nave", "indoors": true, "lighting": "hearth", "floor": "marble",
		"width": 12, "height": 12, "elevation_tiers": [0, 5],
		"sockets": {
			"hearth": [18], "patron_seat": [42, 45, 66, 69], "loot_niche": [22], "secret_hatch": [102]
		},
		"portal_anchors": [6, 138]
	},
	"crypt_wing": {
		"name": "Crypt Wing", "indoors": true, "lighting": "torch", "floor": "flagstone",
		"width": 12, "height": 12, "elevation_tiers": [0, 5],
		"sockets": {
			"ambush_ledge": [30, 34], "loot_niche": [20, 88], "secret_hatch": [110]
		},
		"portal_anchors": [6, 138]
	},
	"sewer_junction": {
		"name": "Sewer Junction", "indoors": true, "lighting": "darkness", "floor": "brick",
		"width": 14, "height": 10, "elevation_tiers": [0, 5],
		"sockets": {
			"ambush_ledge": [24, 70], "loot_niche": [52], "secret_hatch": [96]
		},
		"portal_anchors": [7, 69, 70, 133]
	},
	"forest_crossroads": {
		"name": "Forest Crossroads", "indoors": false, "lighting": "daylight", "floor": "moss",
		"width": 14, "height": 14, "elevation_tiers": [0, 5, 10],
		"sockets": {
			"ambush_ledge": [20, 110], "patron_seat": [64, 68], "loot_niche": [90]
		},
		"portal_anchors": [7, 98, 111, 189]
	},
	"cliff_pass": {
		"name": "Cliffside Pass", "indoors": false, "lighting": "daylight", "floor": "basalt",
		"width": 14, "height": 10, "elevation_tiers": [0, 5, 10, 15],
		"sockets": {
			"ambush_ledge": [18, 32, 80], "loot_niche": [62]
		},
		"portal_anchors": [7, 133]
	},
	"harbor_dock": {
		"name": "Harbor Pier", "indoors": false, "lighting": "daylight", "floor": "timber",
		"width": 14, "height": 10, "elevation_tiers": [0, 5],
		"sockets": {
			"merchant_stall": [30, 48], "guard_post": [20], "loot_niche": [88], "secret_hatch": [102]
		},
		"portal_anchors": [7, 133]
	},
	"bandit_camp": {
		"name": "Raider Encampment", "indoors": false, "lighting": "hearth", "floor": "dirt",
		"width": 14, "height": 12, "elevation_tiers": [0, 5],
		"sockets": {
			"hearth": [64], "guard_post": [22, 118], "ambush_ledge": [34, 92], "loot_niche": [78]
		},
		"portal_anchors": [7, 161]
	},
	"arcane_sanctum": {
		"name": "Arcane Sanctum", "indoors": true, "lighting": "arcane", "floor": "slate",
		"width": 12, "height": 12, "elevation_tiers": [0, 5, 10],
		"sockets": {
			"hearth": [18], "loot_niche": [30, 42], "secret_hatch": [90]
		},
		"portal_anchors": [6, 138]
	},
	"smithy_forge": {
		"name": "Iron Forge", "indoors": true, "lighting": "ember", "floor": "basalt",
		"width": 12, "height": 10, "elevation_tiers": [0],
		"sockets": {
			"hearth": [16], "merchant_stall": [30], "loot_niche": [54]
		},
		"portal_anchors": [6, 114]
	},
	"ancient_ruins": {
		"name": "Shattered Ruins", "indoors": false, "lighting": "moonlit", "floor": "flagstone",
		"width": 14, "height": 14, "elevation_tiers": [0, 5, 10],
		"sockets": {
			"ambush_ledge": [26, 84], "loot_niche": [68, 122], "secret_hatch": [140]
		},
		"portal_anchors": [7, 189]
	},
	"camp_clearing": {
		"name": "Camp Clearing", "indoors": false, "lighting": "hearth", "floor": "moss",
		"width": 12, "height": 10, "elevation_tiers": [0],
		"sockets": {
			"hearth": [54], "patron_seat": [42, 44, 64, 66]
		},
		"portal_anchors": [6]
	}
}

static func list_prefabs() -> Array:
	return PREFABS.keys()

static func populate_prefab(s: Dictionary, prefab_id: String, spec: Dictionary) -> String:
	if prefab_id not in PREFABS:
		return ""
	var pf: Dictionary = PREFABS[prefab_id]
	var sid := Campaign.add_site(s, {
		"id": str(spec.get("id", "")),
		"name": str(spec.get("name", pf.name)),
		"description": str(spec.get("description", "")),
		"prefab": prefab_id,
		"indoors": bool(pf.indoors),
		"biome": str(spec.get("biome", "temperate")),
		"lighting": str(spec.get("lighting", pf.lighting))
	})
	if sid.is_empty():
		return ""
	var site: Dictionary = s.sites[sid]
	site.layout = {
		"mode": "prefab",
		"width": int(pf.width),
		"height": int(pf.height),
		"floor": str(pf.floor),
		"elevation_tiers": pf.elevation_tiers.duplicate(),
		"sockets": pf.sockets.duplicate(true),
		"portal_anchors": pf.portal_anchors.duplicate()
	}
	# Auto-place thematic hearth/light sources and loot niches from sockets
	for h_hex in pf.sockets.get("hearth", []):
		Entities.add_prop(s, sid, {"kind": "hearth", "label": "Warm Hearth", "at": int(h_hex), "tags": ["light_source"], "lit": true})
	for l_hex in pf.sockets.get("loot_niche", []):
		var coin := Entities.spawn_item(s, "silver_goblet")
		Entities.add_prop(s, sid, {"kind": "chest", "label": "Banded Chest", "at": int(l_hex), "tags": ["container", "lockable"], "locked_dc": 13, "open": false, "contents": [coin] if coin else [], "gold_gp": 15})
	return sid

# On-demand Custom Layout Mode: Instruct synthesizes a bespoke parametric 2.5D site.
# Enforces structural validity and reachability between spawn & all portals before commit.
static func synthesize_custom_site(s: Dictionary, blueprint: Dictionary) -> String:
	var name: String = str(blueprint.get("name", "")).strip_edges().left(64)
	var width := clampi(int(blueprint.get("width", 10)), 6, 20)
	var height := clampi(int(blueprint.get("height", 10)), 6, 20)
	var total := width * height
	if name.is_empty():
		return ""
	var blocked := {}
	for w in blueprint.get("walls", []):
		var wi := int(w)
		if wi >= 0 and wi < total:
			blocked[wi] = true
	var spawn := clampi(int(blueprint.get("spawn", 0)), 0, total - 1)
	if spawn in blocked:
		return ""
	# BFS reachability validation from spawn to every declared portal/prop tile
	var reachable := _bfs(width, height, spawn, blocked)
	for p in blueprint.get("portals", []):
		if p is Dictionary and int(p.get("at", -1)) not in reachable:
			return ""
	for pr in blueprint.get("props", []):
		if pr is Dictionary and int(pr.get("at", -1)) not in reachable:
			return ""
	var tiers := []
	for t in blueprint.get("elevation_tiers", [0]):
		if int(t) in ELEVATION_TIERS and int(t) not in tiers:
			tiers.append(int(t))
	if tiers.is_empty():
		tiers = [0]

	var sid := Campaign.add_site(s, {
		"name": name,
		"description": str(blueprint.get("description", "")),
		"prefab": "custom",
		"indoors": bool(blueprint.get("indoors", true)),
		"biome": str(blueprint.get("biome", "temperate")),
		"lighting": str(blueprint.get("lighting", "torch"))
	})
	if sid.is_empty():
		return ""
	s.sites[sid].layout = {
		"mode": "custom",
		"width": width,
		"height": height,
		"floor": str(blueprint.get("floor", "flagstone")),
		"walls": blocked.keys(),
		"elevation_tiers": tiers,
		"spawn": spawn
	}
	for pr in blueprint.get("props", []):
		if pr is Dictionary:
			Entities.add_prop(s, sid, pr)
	for p in blueprint.get("portals", []):
		if p is Dictionary:
			Entities.add_portal(s, sid, p)
	return sid

static func _bfs(w: int, h: int, start: int, blocked: Dictionary) -> Dictionary:
	var seen := {start: true}
	var q := [start]
	while not q.is_empty():
		var cur: int = q.pop_front()
		var cx := cur % w
		var cy := int(cur / w)
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nx: int = cx + d.x
			var ny: int = cy + d.y
			if nx >= 0 and nx < w and ny >= 0 and ny < h:
				var nxt: int = ny * w + nx
				if nxt not in seen and nxt not in blocked:
					seen[nxt] = true
					q.append(nxt)
	return seen
