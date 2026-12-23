extends RefCounted
# What rolls and burns in the park of the great ball, by map.
#   ball   its round, see great_round.gd
#   heat   rows as a park's "heat_rows", for a park whose file has none of its own

# Three pairs of fire and water in the whole of the great track: the way in, the casting floor and the runner's corner.
const ROWS := {
	"park_track": {
		"ball": {"way": "round", "meets": [0, -345], "from_m": 255.0, "in_s": 6.3},
		"heat": [
			{"id": "fall_hearth", "kind": "fire", "at": [0, -512], "size": [50, 4, 26], "yaw_deg": 0},
			{"id": "fall_pan", "kind": "pool", "at": [0, -420], "size": [50, 1, 10], "yaw_deg": 0},
			{"id": "cast_hearth", "kind": "fire", "at": [158, -44], "size": [60, 4, 13], "yaw_deg": 0},
			{"id": "cast_pan", "kind": "pool", "at": [158, -10], "size": [60, 1, 9], "yaw_deg": 0},
			{"id": "runner_hearth", "kind": "fire", "at": [190, 226], "size": [20, 4, 12], "yaw_deg": 0},
			{"id": "runner_pan", "kind": "pool", "at": [204, 286], "size": [20, 1, 14], "yaw_deg": 0},
		],
	},
}


static func of(map_id: String) -> Dictionary:
	return ROWS.get(map_id, {})
