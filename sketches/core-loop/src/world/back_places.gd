extends RefCounted

# Places a lost ball comes back to by name, keyed by the park, for roads along a drop where SafeGround's own rule finds
# none: rock close on one side, a fall on the other. Each lies on the rock's side of its road. These are kept out of the
# park's layout file on purpose: an edit there makes the park's baked maps stale.
#   at    x, z
#   way   x, z: the way the ball rolls off, along the road
const ROWS := {
	"park_dam": [
		{"at": Vector2(-221.0, 280.0), "way": Vector2(0.0, 1.0)},
		{"at": Vector2(-221.0, 328.0), "way": Vector2(0.0, 1.0)},
		{"at": Vector2(-221.0, 384.0), "way": Vector2(0.0, 1.0)},
		{"at": Vector2(-221.0, 432.0), "way": Vector2(0.0, 1.0)},
	],
}


static func of(park: String) -> Array:
	return ROWS.get(park, [])
