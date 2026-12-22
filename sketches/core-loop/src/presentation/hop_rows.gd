extends RefCounted

# The small things that hop on the double beat, park by park. Nothing in a row lies on the ball's
# fastest line.
#   {"kind": "tin", "at"}            a lunch tin on the ground at (x, z), or on the highest solid
#                                    thing within `up` metres above it
#   {"kind": "rack", "at", "yaw_deg"} the hard hat rack with loose hats along its top
#   {"kind": "dust", "on", "from", "to"}  grit out of a seam of the park row `on`, in its own metres
# `lift` scales how high a row's things go: small where the stage belongs to something else.
const ROWS := {
	"park_dam": [
		# The opening: lunches left along the run down to the intake gate, both sides of the line.
		{"kind": "tin", "at": Vector2(118, -433)},
		{"kind": "tin", "at": Vector2(138, -429)},
		{"kind": "tin", "at": Vector2(120, -420)},
		{"kind": "tin", "at": Vector2(136, -411)},
		{"kind": "tin", "at": Vector2(120, -407)},
		{"kind": "tin", "at": Vector2(136, -399)},
		{"kind": "tin", "at": Vector2(120, -394)},
		{"kind": "tin", "at": Vector2(136, -387)},
		{"kind": "tin", "at": Vector2(120, -380)},
		{"kind": "tin", "at": Vector2(136, -372)},
		{"kind": "tin", "at": Vector2(120, -364)},
		{"kind": "tin", "at": Vector2(136, -356)},
		{"kind": "rack", "at": Vector2(139, -419), "yaw_deg": 180},
		# Hard hats just before the second drop.
		{"kind": "rack", "at": Vector2(108, -63), "yaw_deg": 90},
		{"kind": "tin", "at": Vector2(110, -54)},
		{"kind": "tin", "at": Vector2(111, -72)},
		# The Stoplogs, on the ledge and at its foot.
		{"kind": "tin", "at": Vector2(110, 96), "up": 14},
		{"kind": "tin", "at": Vector2(146, 96), "up": 14},
		{"kind": "tin", "at": Vector2(108, 82)},
		{"kind": "tin", "at": Vector2(144, 76)},
		# The last quiet stretch before the Warden.
		{"kind": "tin", "at": Vector2(113, 322)},
		{"kind": "tin", "at": Vector2(146, 330)},
		{"kind": "tin", "at": Vector2(115, 338)},
		{"kind": "tin", "at": Vector2(148, 336)},
		# The intake gate's foot and two lift joints of each pier, on the faces the ball comes to.
		{"kind": "dust", "on": "intake_headworks", "from": Vector3(-11.2, 21.1, -0.45), "to": Vector3(11.2, 21.1, -0.45)},
		{"kind": "dust", "on": "intake_headworks", "from": Vector3(-18.2, 15.2, -4.0), "to": Vector3(-11.8, 15.2, -4.0)},
		{"kind": "dust", "on": "intake_headworks", "from": Vector3(11.8, 15.2, -4.0), "to": Vector3(18.2, 15.2, -4.0)},
		{"kind": "dust", "on": "intake_headworks", "from": Vector3(-18.4, 7.55, -4.1), "to": Vector3(-11.6, 7.55, -4.1)},
		{"kind": "dust", "on": "intake_headworks", "from": Vector3(11.6, 7.55, -4.1), "to": Vector3(18.4, 7.55, -4.1)},
	],
}


static func of(map_id: String) -> Array:
	return ROWS.get(map_id, [])
