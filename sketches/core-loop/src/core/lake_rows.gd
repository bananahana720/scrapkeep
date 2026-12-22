extends RefCounted
## Still water a finger deep, by park. What draws it and what each word means: src/presentation/still_lake.gd.

# The strings of the Sinkhole's lake run where its road runs, so a lamp always means a way on.
const ROWS := {
	"park_sinkhole": {
		"level": -101.66, "box": Rect2(-98, 116, 206, 98),
		# Of all that lies about on the ground, only this stands in the water. The rest would float on the mirror.
		"stands": ["hose_reel"],
		"strings": [
			{"way": [Vector2(-68, 122), Vector2(-38, 151), Vector2(5, 164), Vector2(50, 180), Vector2(80, 207)], "high": 7.6, "sag": 1.3, "span": 17.0, "every": 2.3},
			{"way": [Vector2(-80, 134), Vector2(-50, 160), Vector2(0, 177), Vector2(45, 193), Vector2(70, 208)], "high": 8.6, "sag": 1.6, "span": 21.0, "every": 2.6},
			{"way": [Vector2(-54, 126), Vector2(-28, 141), Vector2(10, 152), Vector2(52, 166), Vector2(90, 196)], "high": 8.8, "sag": 1.7, "span": 20.0, "every": 2.5},
			{"way": [Vector2(-34, 130), Vector2(4, 137), Vector2(46, 148), Vector2(88, 170)], "high": 9.8, "sag": 2.0, "span": 24.0, "every": 3.0},
			{"way": [Vector2(-80, 160), Vector2(-42, 184), Vector2(8, 197), Vector2(58, 204)], "high": 9.6, "sag": 1.9, "span": 23.0, "every": 3.0},
		],
		# Two mouths stay free: the short way to the shaft round (-20, 206) and the crosscut round (-12, 133).
		"posts": [
			Vector2(24, 133), Vector2(62, 135), Vector2(92, 152), Vector2(93, 180),
			Vector2(42, 203), Vector2(6, 203), Vector2(-52, 200), Vector2(-84, 170),
		],
	},
}


static func of(map_id: String) -> Dictionary:
	return ROWS.get(map_id, {})


## Whether a lake covers the ground at this place, whose height is `foot`.
static func wet(map_id: String, at: Vector2, foot: float) -> bool:
	var row := of(map_id)
	return not row.is_empty() and foot < float(row["level"]) and (row["box"] as Rect2).has_point(at)
