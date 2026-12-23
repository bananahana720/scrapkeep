extends RefCounted

# Fields of old barge fenders on spring posts, by map. `drums` are struck in any order, and each keeps its flag up.
# `sign` is one more, leaning toward the field from where the road splits. It gives way like the rest and counts for nothing.
const ROWS := {
	"park_flume": {
		"id": "flume_fenders", "drums": [[138, 274], [159, 286], [178, 300], [196, 316]],
		"sign": {"at": [88, 212], "toward": [138, 274]}, "cogs": 150, "throw_m": [10.0, 46.0],
	},
}


static func of(map_id: String) -> Dictionary:
	return ROWS.get(map_id, {})
