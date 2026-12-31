extends RefCounted
# What rolls, burns and can be won in the two parks of the fourth world, by map.
#   ball   its round, see great_round.gd, and the "prize" that rides on it, see ball_prize.gd
#   heat   rows as a park's "heat_rows", for a park whose file has none of its own
#   prizes what hangs over the bottle kilns, see bottle_prizes.gd
#   bells  where the bells hang, see track_bells.gd: "at" [x, z], "mouth_m" half as wide as its mouth, "yaw_deg" the way a
#          ball goes through its frame, "note" in half tones from the middle one

# Three pairs of fire and water in the whole of the great track: the way in, the casting floor and the runner's corner.
const ROWS := {
	"park_kilns": {
		"prizes": {"bottles": ["bottle_1", "bottle_2", "bottle_3"], "rarities": ["rare"], "draught": "great_draught", "stronger": 0.35,
			"hearths": ["great_hearth_1", "great_hearth_2", "great_hearth_3", "great_hearth_4", "great_hearth_5", "great_hearth_6"]},
	},
	"park_track": {
		"ball": {"way": "round", "meets": [0, -345], "in_s": 4.0, "crew_damage": 400.0, "crew_toss": 24.0,
			"prize": {"id": "great_ball", "rings": 3, "knocks": 5, "rarities": ["rare"]}},
		# From the hill road over the pad to the back road, the smallest first.
		"bells": [
			{"at": [-124, -2], "mouth_m": 0.70, "yaw_deg": -49, "note": 12},
			{"at": [-133, 6], "mouth_m": 0.85, "yaw_deg": -47, "note": 9},
			{"at": [-142, 15], "mouth_m": 1.00, "yaw_deg": -43, "note": 7},
			{"at": [-150, 24], "mouth_m": 1.20, "yaw_deg": -38, "note": 4},
			{"at": [-157, 34], "mouth_m": 1.45, "yaw_deg": -31, "note": 2},
			{"at": [-163, 45], "mouth_m": 1.75, "yaw_deg": -23, "note": 0},
			{"at": [-167, 57], "mouth_m": 2.10, "yaw_deg": -13, "note": -3},
			{"at": [-169, 70], "mouth_m": 2.50, "yaw_deg": -2, "note": -5},
			{"at": [-168, 84], "mouth_m": 3.00, "yaw_deg": 6, "note": -12},
		],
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
