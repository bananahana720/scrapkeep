extends RefCounted
# What rolls, burns and can be won in the two parks of the fourth world, by map.
#   ball   its round, see great_round.gd, and the "prize" that rides on it, see ball_prize.gd
#   heat   rows as a park's "heat_rows", for a park whose file has none of its own
#   prizes what hangs over the bottle kilns, see bottle_prizes.gd
#   keep_out where no pack walks in, see keep_out.gd: in the foot of a bottle nobody could get out of their way

# Three pairs of fire and water in the whole of the great track: the way in, the casting floor and the runner's corner.
const ROWS := {
	"park_kilns": {
		"prizes": {"bottles": ["bottle_1", "bottle_2", "bottle_3"], "rarities": ["rare"], "draught": "great_draught", "stronger": 0.35,
			"hearths": ["great_hearth_1", "great_hearth_2", "great_hearth_3", "great_hearth_4", "great_hearth_5", "great_hearth_6"]},
		"keep_out": [
			{"id": "first bottle", "at": Vector2(-62.0, 26.0), "radius_m": 13.0, "y": [5.0, 24.0]},
			{"id": "second bottle", "at": Vector2(58.0, 40.0), "radius_m": 13.0, "y": [5.0, 24.0]},
			{"id": "third bottle", "at": Vector2(30.0, -62.0), "radius_m": 13.0, "y": [8.5, 28.0]},
		],
	},
	"park_track": {
		"ball": {"way": "round", "meets": [0, -345], "in_s": 4.0, "crew_damage": 400.0, "crew_toss": 24.0,
			"prize": {"id": "great_ball", "rings": 3, "knocks": 5, "rarities": ["rare"]}},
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
