extends "res://src/core/stage_table.gd"

# The yard: one flat stage to try a pack on. Start it with --yard=<row>. Never in a player's menu.
#
# A row: "pilot" who rolls, "kinds" the pack, "at" its middle, "spread" the metres between two of them.
# "places" gives each one its own spot instead, in the order of "kinds".

const YardMap := preload("res://src/dev/yard_map.gd")

const ROWS := {
	"run_down": {"kinds": ["lobber", "chaser", "chaser", "chaser"]},
	"sluice_line": {"kinds": ["hooker", "chaser", "chaser"]},
	"flap_run": {"kinds": ["lobber", "ramp_flipper", "chaser"]},
	"float_line": {"kinds": ["boom_tender", "chaser", "chaser"]},
	"grounded": {"kinds": ["mag_trapper", "chaser", "chaser"]},
	"shield_wall": {"kinds": ["plated_brute", "chaser", "chaser"]},
	"trio": {"kinds": ["boom_tender", "ramp_flipper", "hooker"]},
	"one_chaser": {"kinds": ["chaser"]},
	"one_lobber": {"kinds": ["lobber"]},
	"one_hooker": {"kinds": ["hooker"]},
	"one_flipper": {"kinds": ["ramp_flipper"]},
	"one_tender": {"kinds": ["boom_tender"]},
	"one_trapper": {"kinds": ["mag_trapper"]},
	"one_brute": {"kinds": ["plated_brute"]},
	"grab_rest": {"kinds": ["mag_trapper", "pit_jaw", "winch_drone", "chaser", "chaser"]},
	"one_jaw": {"kinds": ["pit_jaw"]},
	"one_winch": {"kinds": ["winch_drone"]},
	"one_anchor": {"kinds": ["anchor_crew"]},
	"one_drill": {"kinds": ["drill_crew"]},
	"one_swarm": {"kinds": ["lamp_swarm"]},
	"one_prop": {"kinds": ["prop_crew"]},
	"hooker_pack": {"kinds": ["hooker", "chaser", "chaser", "chaser", "chaser"]},
	# No pack: the test room for prototypes puts out its own (src/dev/sandbox_room.gd).
	"sandbox": {"kinds": [], "room": true},
	"jaw_pack": {"kinds": ["pit_jaw", "pit_jaw", "burrower", "burrower"]},
	"lockhouse_bash": {"kinds": [], "bash_toy": "lockhouse", "at": Vector2(0.0, 8.0), "facing_yaw_deg": 180.0},
	"hoist_maw_bash": {"kinds": [], "bash_toy": "hoist_maw", "at": Vector2(0.0, 8.0), "facing_yaw_deg": 180.0},
	"gale_loom_bash": {"kinds": [], "bash_toy": "gale_loom", "at": Vector2(0.0, 8.0), "facing_yaw_deg": 180.0},
	"kiln_heart_bash": {"kinds": [], "bash_toy": "kiln_heart", "at": Vector2(0.0, 8.0), "facing_yaw_deg": 180.0},
	"bash_showcase": {"kinds": [], "bash_toy": "lockhouse", "at": Vector2(0.0, 8.0), "facing_yaw_deg": 180.0},
}
const PLACE := {"pilot": "pylon_engineer", "at": YardMap.MIDDLE, "spread": 6.0, "places": []}

const BOSS := ""
const COUNT := 1
const SYNERGIES := []
const PARTS := []
const PACKS := []
const DEFS := [
	{"stage": 1, "big_hit": 1.0, "world": 1, "music": {"theme": 0, "ace": "spillway"}, "warden_family": "reactor",
		"name": "The Yard", "map": "yard", "map_script": YardMap, "threat": 1.0,
		"unlock_base": 2, "ancient": "reactor_relic", "threat_reinforcements": false,
		"event_mix": {}, "scrap_density": 0.0, "kill_scrap": 4.0, "beacon_seconds": 25.0, "beacon_radius": 6.0,
		"warden_plating": 110.0, "warden_hp": 800.0, "warden_lesson": "",
		"posture": {"curve": POSTURE_CURVE, "ram_shatters": false}, "pressure": {"elite_rate": 0.0}, "warden_hint": ""},
]


static func row(id: String) -> Dictionary:
	return PLACE.merged(ROWS.get(id, {}), true) if ROWS.has(id) else {}


static func of(stage: int) -> Dictionary:
	return _of_defs(DEFS, stage)


static func is_last(stage: int) -> bool:
	return _is_last_in(DEFS, stage)


static func world_of(stage: int) -> int:
	return Worlds.world_of(DEFS, stage)


static func local(stage: int) -> int:
	return Worlds.local(DEFS, stage)


static func first_of(world: int) -> int:
	return Worlds.first_of(DEFS, world)


static func last_of(world: int) -> int:
	return Worlds.last_of(DEFS, world)


static func worlds() -> Array:
	return Worlds.worlds(DEFS)


static func is_world_last(stage: int) -> bool:
	return Worlds.is_world_last(DEFS, stage)


static func is_run_last(stage: int) -> bool:
	return Worlds.is_run_last(DEFS, stage)


static func synergy_in_play(synergy_id: String) -> bool:
	return _in_lists(synergy_id, [SYNERGIES])


static func part_in_play(part_id: String) -> bool:
	return _in_lists(part_id, [PARTS])


static func packs() -> Array:
	return PACKS
