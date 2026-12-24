extends RefCounted

const RADIUS := Vector2(20.0, 120.0)
# What a rest holds back comes within seconds once the ball has left it, so none stands beside a beacon's yard.
# A row with "hut" keeps packs away from a person who stands there. The others are rests on the riding lines.
const ROWS := {
	"park_dam": [
		{"id": "intake_breather", "at": Vector2(128.0, -380.0), "radius_m": 60.0},
	],
	"park_pit": [
		{"id": "upper_haul_breather", "at": Vector2(20.0, -420.0), "radius_m": 25.0},
		{"id": "weigh_hut_breather", "at": Vector2(-36.0, -335.0), "radius_m": 60.0, "hut": true},
	],
	"park_sinkhole": [
		{"id": "cenote_rim_breather", "at": Vector2(-8.0, -240.0), "radius_m": 60.0},
	],
	"park_islands": [
		{"id": "lee_span_breather", "at": Vector2(-120.0, 70.0), "radius_m": 40.0},
	],
}


static func rows(map_id: String) -> Array:
	return ROWS.get(map_id, [])
