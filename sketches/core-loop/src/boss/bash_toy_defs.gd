extends RefCounted

# Data-driven registry for Scrapkeep's 4 shipped world Bash Toy centerpieces.
# Maps World 1..4 to their signature mechanical centerpiece without `if map_id ==` switches.

const LockhouseBashToy := preload("res://src/boss/lockhouse_bash_toy.gd")
const HoistMawBashToy := preload("res://src/boss/hoist_maw_bash_toy.gd")
const GaleLoomBashToy := preload("res://src/boss/gale_loom_bash_toy.gd")
const KilnHeartBashToy := preload("res://src/boss/kiln_heart_bash_toy.gd")

const ROWS := [
	{
		"id": "lockhouse",
		"world": 1,
		"world_name": "Spillway Works",
		"stages": ["park_dam", "park_flume"],
		"name": "The Lockhouse",
		"subtitle": "Strongbox No. 4",
		"archetype": "Mechanical Fortress / Vault",
		"yard_row": "lockhouse_bash",
		"node_name": "LockhouseBashToy",
		"default_hit_part": "lock_l",
		"core_part": "core_drum",
		"at": Vector2(0.0, 8.0),
		"facing_yaw_deg": 180.0,
		"script": LockhouseBashToy,
		"aliases": ["w1", "1", "spillway", "vault", "strongbox"],
	},
	{
		"id": "hoist_maw",
		"world": 2,
		"world_name": "The Dig",
		"stages": ["park_pit", "park_sinkhole"],
		"name": "The Hoist-Maw",
		"subtitle": "Headframe No. 7",
		"archetype": "Kinetic Monster / Contraption",
		"yard_row": "hoist_maw_bash",
		"node_name": "HoistMawBashToy",
		"default_hit_part": "tendon_0",
		"core_part": "core_furnace",
		"at": Vector2(0.0, 8.0),
		"facing_yaw_deg": 180.0,
		"script": HoistMawBashToy,
		"aliases": ["w2", "2", "dig", "maw", "headframe", "crusher"],
	},
	{
		"id": "gale_loom",
		"world": 3,
		"world_name": "The Highdraft",
		"stages": ["park_islands", "park_crown"],
		"name": "The Gale-Loom",
		"subtitle": "Crown Anemometer No. 3",
		"archetype": "Chaotic Wind / Storm Machine",
		"yard_row": "gale_loom_bash",
		"node_name": "GaleLoomBashToy",
		"default_hit_part": "vane_storm",
		"core_part": "bell_core",
		"at": Vector2(0.0, 8.0),
		"facing_yaw_deg": 180.0,
		"script": GaleLoomBashToy,
		"aliases": ["w3", "3", "highdraft", "loom", "anemometer", "carousel"],
	},
	{
		"id": "kiln_heart",
		"world": 4,
		"world_name": "The Embers",
		"stages": ["park_kilns", "park_track"],
		"name": "The Kiln-Heart",
		"subtitle": "Crucible No. 6",
		"archetype": "Multi-Stage Bottle-Kiln Foundry",
		"yard_row": "kiln_heart_bash",
		"node_name": "KilnHeartBashToy",
		"default_hit_part": "flue_0",
		"core_part": "ingot_core",
		"at": Vector2(0.0, 8.0),
		"facing_yaw_deg": 180.0,
		"script": KilnHeartBashToy,
		"aliases": ["w4", "4", "embers", "kiln", "crucible", "foundry"],
	},
]


static func all_ids() -> Array[String]:
	var out: Array[String] = []
	for r: Dictionary in ROWS:
		out.append(String(r["id"]))
	return out


static func row(id_or_alias: String) -> Dictionary:
	var key := id_or_alias.strip_edges().to_lower()
	if key == "":
		return {}
	for r: Dictionary in ROWS:
		if String(r["id"]) == key or String(r["yard_row"]) == key:
			return r
		var aliases: Array = r.get("aliases", [])
		if key in aliases:
			return r
	return {}


static func for_world(world_id: int) -> Dictionary:
	for r: Dictionary in ROWS:
		if int(r["world"]) == world_id:
			return r
	return {}


static func for_stage(map_id: String) -> Dictionary:
	for r: Dictionary in ROWS:
		var stages: Array = r.get("stages", [])
		if map_id in stages:
			return r
	return {}


static func next_id(current_id: String) -> String:
	var ids := all_ids()
	if ids.is_empty():
		return ""
	var idx := ids.find(current_id)
	return ids[(idx + 1) % ids.size()] if idx >= 0 else ids[0]


static func spawn(id_or_alias: String) -> Node3D:
	var r := row(id_or_alias)
	if r.is_empty():
		return null
	var script_res: GDScript = r["script"]
	var node := script_res.new() as Node3D
	node.name = String(r["node_name"])
	return node
