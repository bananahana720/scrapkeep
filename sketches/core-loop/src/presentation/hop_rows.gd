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
