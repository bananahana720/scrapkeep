extends RefCounted

# A park's own limit on the crowd round its beacon, read by director.gd. "groups": how many may be there or near the
# ball, each of another kind, from "from_m" before the beacon until it is full. "free": the side where none is ever placed, "toward" a point or along a "dir",
# "open_deg" wide. "start_m": how far from the ball a group starts while the beacon charges, nearest and farthest.
# A park without a row has no limit.
const ROWS := {
	"park_kilns": {"groups": 4, "from_m": 480.0, "free": {"toward": Vector2(0.0, 531.0), "open_deg": 70.0},
		"start_m": Vector2(28.0, 42.0)},
}


static func row(map_id: String) -> Dictionary:
	return ROWS.get(map_id, {})
