extends RefCounted
# The crews that work beside the great ball's round (world/great_ball.gd), as rows. Metres, seconds, metres a second.
# groove_walk.gd reads "walk", the crew's own file reads the rest.

const Tuning := preload("res://src/movement/tuning.gd")

# One beat of the double knock.
const BEAT_S := 120.0 / 172.0

const SWEEPERS := {
	# Metres of the lap: down the long slope, over the crossing and up the other side.
	"stretch": [560.0, 1440.0],
	"walk": {
		"speed": 10.0,
		# With a ball on the brush they are taken along at its speed, up to this.
		"rushed": 26.0,
		"gets_going": 70.0,
		# To the side, metres a second: at work, with a ball on the brush, and to get the brush under one that falls, no
		# farther than "reach_m" off the middle of the groove.
		"sidles": 7.0,
		"sidles_ridden": 2.5,
		"sidles_under": 16.0,
		"reach_m": 5.0,
		"turn_s": 1.3,
		# Off the groove two beats before the ball is there, standing on its rim after the first. Back one beat after it.
		"lead_s": BEAT_S * 2.0,
		# One beat before that the brush falls silent.
		"hush_s": BEAT_S,
		"step_s": 0.55,
		"back_after_s": BEAT_S,
		"step_m": 12.0,
		"hop_m": 1.3,
		# Half the ball and a hand's breadth: so far ahead of its middle and behind it nobody stands on the groove.
		"clear_m": 9.5,
	},
	# Each crew has its way of working, by its seed. Metres off the middle of the groove, seconds from heave to heave.
	"manners": [
		{"manner": "even"},
		{"manner": "swinging", "swing_m": 3.0, "swing_every_m": 46.0},
		{"manner": "to one side", "beside_m": 3.0},
		{"manner": "in heaves", "heave_s": BEAT_S * 4.0},
	],
	# Side by side behind the brush. "wide" is the skirt.
	"spots": [-2.0, 0.0, 2.0],
	"tall": 2.0,
	"wide": 1.9,
	"brush": {"radius": 3.0, "ahead": 4.2, "tall": 0.9, "upright_deg": 78.0},
	# Seen this long before the brush has you: it spins up and blows dust to the side it will throw you.
	"warn_s": 1.3,
	# The shove: to the side and a little up, more for a faster meeting, spread over a moment.
	"shove": {"side": 13.0, "side_per_speed": 0.2, "up": 6.0, "over_s": 0.12, "rest_s": 0.9, "early_s": 0.10,
		# Whoever has been swept touches nobody for so long.
		"free_s": 0.6},
	# Whoever runs into the skirts goes up over the heads, and from behind towards the middle of the brush, "side" at most.
	"skirt": {"up": 10.0, "least_up": 3.5, "on": 8.0, "side": 4.0, "over_s": 0.08, "rest_s": 0.6, "early_s": 0.12, "short_m": 1.0},
	# Closing this fast on a body, or slammed on, one of them breaks and the ball rolls straight on. The others stand for a
	# beat and look, then they sweep up the pieces.
	"breaks_at": 28.0,
	"break_early_s": 0.03,
	"look_s": BEAT_S,
	# On the brush: bristles carry the ball and take a slower one along. The brush keeps under a ball that does not drive.
	"ride": {"stiff": 90.0, "damp": 14.0, "most": 130.0, "on": 6.0, "on_most": 36.0, "under": 3.0, "side": 4.0, "turn_most": 45.0},
	# Off with the brush at the step: to the rim and up. In the air it is turned along the rim.
	"toss": {"side": 14.0, "up": 13.0, "side_most": 15.0, "turn_most": 130.0, "over_s": 1.6},
}

const STOKERS := {
	"count": 4,
	"tall": 1.8,
	"wide": 1.6,
	"run": 9.5,
	"cart": {"size": [2.0, 2.0, 3.0], "speed": 8.0, "turn_dps": 95.0, "down_gain": 45.0, "least": 4.0, "most": 15.0, "lie_s": 5.0, "right_s": 0.8},
	# Places round the cart, right and ahead as the cart points. The first two push it. Braced, all four are behind it.
	"spots": [[-0.6, -2.7], [0.6, -2.7], [-2.6, 0.4], [2.6, -0.8]],
	"braced": [[-0.8, -2.7], [0.8, -2.7], [-0.8, -4.4], [0.8, -4.4]],
	# They see a ball coming at them this long before it is there, and stay behind the cart so long after it has gone.
	"sees_s": 1.7,
	"sees_wide": 4.5,
	"stay_s": 0.8,
	# One pot after another, each in the air for "fly_s". It comes down in front of where the ball will be, never on it.
	"pots": {"every_s": 2.5, "reach_m": 20.0, "sees_m": 34.0, "fly_s": 1.15, "wind_s": 0.45, "ahead_s": 0.55, "ahead_least_m": 5.0},
	"fire": {"across": 5.0, "tall": 3.0, "burns_s": 6.0},
	# The coals of a cart that was hit, along the way the ball went, in pieces so that they lie on a slope.
	"hearth": {"across": 5.0, "long": 24.0, "pieces": 4, "tall": 3.0, "burns_s": 9.0, "from_m": 3.0},
	# So fast the ball itself has to run into the cart. Slower than that the cart moves you aside.
	"tips_at": 6.0,
	"shove": {"side": 9.0, "up": 2.5, "over_s": 0.12, "rest_s": 0.5},
	"down_s": 1.7,
	"up_s": 0.6,
}

# Where a crew works, in map metres (x, z): one row per place, and nothing about the place anywhere else. The cart goes to
# and fro between "from" and "to". "hearth" is the standing fire it starts from, eight metres clear of it.
const PLACES := {
	"top_yard": {"crew": STOKERS, "from": Vector2(-43.7, 482.9), "to": Vector2(-40.0, 505.0), "hearth": Vector2(-45.0, 475.0)},
}
