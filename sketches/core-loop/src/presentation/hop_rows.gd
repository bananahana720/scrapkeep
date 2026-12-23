extends RefCounted

# The small things that hop on the double beat, park by park. Nothing in a row lies on the ball's
# fastest line.
#   {"kind": "tin", "at"}            a lunch tin on the ground at (x, z), or on the highest solid
#                                    thing within `up` metres above it
#   {"kind": "prop", "model", "at"}  a bigger thing on the ground: "drum", "crate" or "cart"
#   {"kind": "rack", "at", "yaw_deg"} the hard hat rack with loose hats along its top
#   {"kind": "dust", "on", "from", "to"}  grit out of a seam of the park row `on`, in its own metres
#   {"kind": "wall", "at", "side", "height"}  grit off the first wall met going `side` in x from `at`
# `lift` scales how high a row's things go: small where the stage belongs to something else.
const ROWS := {
	"park_dam": [
		# The opening: what the first blow finds 20 to 40 m ahead of the ball, both sides of the line.
		{"kind": "prop", "model": "drum", "at": Vector2(135.5, -396), "lift": 1.8},
		{"kind": "prop", "model": "drum", "at": Vector2(119.5, -392), "lift": 1.8},
		{"kind": "prop", "model": "crate", "at": Vector2(137, -389), "lift": 1.8},
		{"kind": "prop", "model": "drum", "at": Vector2(117, -381), "lift": 1.8},
		{"kind": "prop", "model": "cart", "at": Vector2(138, -376), "lift": 1.8},
		{"kind": "prop", "model": "crate", "at": Vector2(118, -370), "lift": 1.8},
		# Lunches along the run through the intake gate.
		{"kind": "tin", "at": Vector2(122, -433)},
		{"kind": "tin", "at": Vector2(134, -427)},
		{"kind": "tin", "at": Vector2(122, -420)},
		{"kind": "tin", "at": Vector2(134, -398)},
		{"kind": "tin", "at": Vector2(122, -383)},
		{"kind": "rack", "at": Vector2(140, -384), "yaw_deg": 180, "lift": 2.0},
		# Hard hats just before the second drop.
		{"kind": "rack", "at": Vector2(108, -63), "yaw_deg": 90, "lift": 2.0},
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
		# And out of the chute walls ahead, so that the first blow is met in front of the ball.
		{"kind": "wall", "at": Vector2(128, -392), "side": 1, "height": 6.0},
		{"kind": "wall", "at": Vector2(128, -392), "side": -1, "height": 6.0},
		{"kind": "wall", "at": Vector2(128, -372), "side": 1, "height": 6.0},
		{"kind": "wall", "at": Vector2(128, -372), "side": -1, "height": 6.0},
		{"kind": "wall", "at": Vector2(128, -350), "side": 1, "height": 6.0},
		{"kind": "wall", "at": Vector2(128, -350), "side": -1, "height": 6.0},
	],
}


static func of(map_id: String) -> Array:
	return ROWS.get(map_id, [])
