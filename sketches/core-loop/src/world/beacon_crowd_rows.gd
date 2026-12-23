extends RefCounted

# A park's own limit on the crowd round its beacon, read by director.gd. "groups": how many may stand there while it
# charges, each of another kind. "free": the side where none is ever placed, "toward" a point or along a "dir",
# "open_deg" wide. A park without a row has no limit.
const ROWS := {
	"park_kilns": {"groups": 4, "free": {"toward": Vector2(0.0, 531.0), "open_deg": 70.0}},
}


static func row(map_id: String) -> Dictionary:
	return ROWS.get(map_id, {})
