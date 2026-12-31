extends RefCounted

const Parks := preload("res://src/core/park_defs.gd")

# Where the frame with the short fuse can stand (short_fuse.gd) and the way through it, in the order of the parks in
# park_defs.gd. One of them in each run. Open ground on both sides, away from the start, from fights and from everything
# that always stands there.
const PLACES := [
	[{"at": Vector2(121.0, -119.0), "way": Vector2(0.12, 0.99)}, {"at": Vector2(98.0, 251.0), "way": Vector2(-0.61, 0.79)}],
	[{"at": Vector2(-205.0, -329.0), "way": Vector2(-0.31, 0.95)}, {"at": Vector2(-64.0, 39.0), "way": Vector2(0.63, 0.77)},
		{"at": Vector2(0.0, 287.0), "way": Vector2(0.12, 0.99)}],
	[{"at": Vector2(5.0, -394.0), "way": Vector2(0.24, 0.97)}, {"at": Vector2(-52.0, -114.0), "way": Vector2(-0.97, 0.26)},
		{"at": Vector2(46.0, 59.0), "way": Vector2(0.95, 0.33)}],
	[{"at": Vector2(-227.0, -348.0), "way": Vector2(-0.88, 0.48)}, {"at": Vector2(-131.0, -126.0), "way": Vector2(0.0, 1.0)},
		{"at": Vector2(-80.0, 28.0), "way": Vector2(0.24, 0.97)}],
	[{"at": Vector2(12.0, -455.0), "way": Vector2(0.29, 0.96)}, {"at": Vector2(0.0, 106.0), "way": Vector2(0.0, 1.0)}],
	[{"at": Vector2(52.0, -354.0), "way": Vector2(0.97, -0.26)}, {"at": Vector2(52.0, 6.0), "way": Vector2(0.97, -0.26)}],
]


static func of(map_id: String) -> Array:
	for i in PLACES.size():
		if Parks.PARKS[i].map == map_id:
			return PLACES[i]
	return []
