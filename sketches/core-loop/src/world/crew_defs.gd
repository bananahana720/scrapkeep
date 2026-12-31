extends RefCounted
# The crews that work beside the great ball's round (world/great_ball.gd), as rows. Metres, seconds, metres a second.
# groove_walk.gd reads "walk", the crew's own file reads the rest.

const Tuning := preload("res://src/movement/tuning.gd")

# One beat of the double knock.
const BEAT_S := 120.0 / 172.0

# No pack is sent while the ball is nearer to a crew than "in", until it is farther off than "out", and none arrives nearer than
# "in". Measured from where the crew is now. A place that needs another distance says so under "differs".
const CALM_M := {"in": 60.0, "out": 70.0}

const SWEEPERS := {
	"calm_m": CALM_M,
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
	# Whoever runs into the skirts goes up over the heads, and from behind towards the middle of the brush, "side" at most,
	# and at least so high that it comes down on the bristles and not against their edge.
	"skirt": {"up": 10.0, "least_up": 3.5, "onto_up": 9.6, "on": 8.0, "side": 4.0, "over_s": 0.08, "rest_s": 0.6, "early_s": 0.12, "short_m": 1.0},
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
	"calm_m": CALM_M,
	"count": 4,
	"tall": 1.8,
	"wide": 1.6,
	"run": 9.5,
	"cart": {"size": [2.0, 2.0, 3.0], "speed": 8.0, "turn_dps": 95.0, "down_gain": 45.0, "least": 4.0, "most": 15.0, "lie_s": 5.0, "right_s": 0.8,
		# Pushed at the ball it goes no farther than this from its line.
		"strays": 8.0},
	# Places round the cart, right and ahead as the cart points. The first two push it. Braced, all four are behind it.
	"spots": [[-0.6, -2.7], [0.6, -2.7], [-2.6, 0.4], [2.6, -0.8]],
	"braced": [[-0.8, -2.7], [0.8, -2.7], [-0.8, -4.4], [0.8, -4.4]],
	# They see a ball coming at them this long before it is there, and stay behind the cart so long after it has gone.
	"sees_s": 1.7,
	"sees_wide": 4.5,
	"stay_s": 0.8,
	# Machines that fight nearer than this while the beacon charges: they stop the cart, get behind it and watch.
	"watch": {"near_m": 45.0, "stay_s": 2.5, "turn_dps": 60.0, "turn_from_deg": 25.0},
	# A cart that has pushed somebody aside where the ground falls this much gets away from them. It runs down until it tips.
	"runaway": {"falls": 0.04, "gains": 7.0, "most": 17.0, "for_s": 2.6, "turn_dps": 50.0, "weaves": 0.45, "weave_s": 0.8,
		# A ball that comes from above slower than "slower_than" does not find them behind the cart: it slips out of their hands
		# and starts at "starts", ahead of the ball, and runs longer. The same when a ball from above takes one of them off it.
		"slower_than": 20.0, "starts": 5.0, "ahead_for_s": 4.5,
		# So far beside them the ball may pass and still set it off, "above_s" before it is there.
		"wide_m": 4.5, "above_s": 1.7},
	# When it got away uphill of the ball, one of them comes by close beside it on the cart's side, so that you turn round.
	"passer": {"who": 3, "beside_m": 4.0, "late_s": 0.2, "past_m": 5.0},
	# What a fast ball knocks over lands so far to the side of its line that nothing of it is between ball and camera, which
	# hangs "behind_m" behind the ball, and little of it in the picture, which is wide. Whoever is nearer to the line than "split_m"
	# goes the way his own place is, so that they part.
	"flung": {"body_m": 9.0, "cart_m": 8.5, "split_m": 1.8, "behind_m": 8.0, "most_s": 0.45},
	# After it, one behind the other, faster than they ever run otherwise.
	"chase": [[-0.7, -5.0], [0.8, -6.2], [-1.0, -7.6], [0.6, -9.0]],
	"chase_run": 13.0,
	# One pot after another, each in the air for "fly_s". It comes down on the ball's way, "ahead_s" and "ahead_least_m" before
	# the ball is there, or it is not thrown. A fast ball is seen from as far as it rolls in "sees_s".
	"pots": {"every_s": 2.5, "again_s": 0.3, "bend_s": 0.25, "bend_most": 1.5, "reach_m": 20.0, "sees_m": 34.0, "sees_s": 3.4, "fly_s": 1.15, "wind_s": 0.45, "ahead_s": 0.55, "ahead_least_m": 5.0},
	"fire": {"across": 5.0, "tall": 3.0, "burns_s": 6.0},
	# The coals of a cart that was hit, along the way the ball went, in pieces so that they lie on a slope.
	"hearth": {"across": 5.0, "long": 24.0, "pieces": 4, "tall": 3.0, "burns_s": 9.0, "from_m": 3.0},
	# So fast the ball itself has to run into the cart. Slower than that the cart moves you aside.
	"tips_at": 6.0,
	"shove": {"side": 9.0, "up": 2.5, "over_s": 0.12, "rest_s": 0.5},
	# Who carries the shovel.
	"shovel": {"who": 2},
	"down_s": 1.7,
	"up_s": 0.6,
}

# Where a crew works, in map metres (x, z): one row per place, and nothing about the place anywhere else. The cart goes to
# and fro between "from" and "to". "hearth" is the standing fire it starts from, eight metres clear of it.
const PLACES := {
	"top_yard": {"map": "park_kilns", "at_work": true, "crew": STOKERS, "from": Vector2(-20.0, 446.0), "to": Vector2(-21.0, 474.0), "hearth": Vector2(-45.0, 475.0),
		# All of it is level.
		"level": {"at": Vector2(0.0, 440.0), "radius_m": 88.0}},
	# Beside the way down, below its last step, where the ground falls 7 in 100. Whoever comes by from above, as fast as that
	# way makes them, sees the cart run off in front of them. It tips before the door of the bottle further down.
	"below_the_steps": {"map": "park_kilns", "at_work": true, "crew": STOKERS, "from": Vector2(-20.0, -116.0), "to": Vector2(-20.0, -100.0),
		# "as_far_m" from the upper end of its line it tips at the latest.
		"runs": {"slower_than": 40.0, "wide_m": 30.0, "above_s": 2.2, "ahead_for_s": 3.5, "for_s": 3.5, "turn_dps": 75.0, "as_far_m": 48.0}},
}

# Where the great ball rolls to and fro in a round groove (groove_round.gd), with the crew that brushes the groove. Bearings
# in degrees: 0 is +z, 90 is +x. "turns" of the ball from end to end, "slows_m" the last metres before it stands.
const ROUNDS := {
	# Over the road up to the top yard, every twenty seconds.
	"over_the_road": {"map": "park_kilns", "at_work": true, "crew": SWEEPERS,
		"round": {"at": Vector2.ZERO, "radius_m": 215.0, "middle_deg": 0.0, "turns": 9, "speed": 28.0, "slows_m": 50.0, "least": 0.6},
		"stretch_deg": [-25.0, 25.0],
		# "stand_m" beside the road's edge nobody of the crew stands either. The sign on the side the great ball comes from
		# swings up "warn_s" before its front edge is at the road's near edge, the other one "then_s" before.
		"roads": [{"deg": 0.0, "half_m": 9.0, "stand_m": 6.0, "warn_s": BEAT_S * 5.0, "then_s": BEAT_S * 4.0}],
		"calm_m": CALM_M,
		# What a machine gets that it rolls over: a light one breaks. Who holds out flies aside, a machine of weight 1 at "throws",
		# a heavier one slower.
		"runs_over": {"damage": 120.0, "throws": 36.0},
		# What it costs the player to be thrown off its way.
		"hurts": 10.0},
}

# Where no crew goes, by map: a round spot each. Nothing of theirs burns there either, unless "fires" allows it. A place
# "in front of a door" is a strip as wide as the door's house: they may cross it, but no line ends there.
const KEEP_OUT := {
	"park_kilns": [
		{"id": "view from the gully", "at": Vector2(66.0, 386.0), "radius_m": 40.0},
		{"id": "clay stacks and where their chimney falls", "at": Vector2(-154.0, -33.0), "radius_m": 60.0},
		{"id": "foot of the climb", "at": Vector2(0.0, 386.0), "radius_m": 17.0},
		{"id": "mouth of the road", "at": Vector2(-72.0, 375.0), "radius_m": 25.0},
		# The brick bottles themselves. doors() below is only the strip in front of each. "packs": no pack walks in either (keep_out.gd),
		# in the foot of a bottle nobody could get out of their way.
		{"id": "first bottle", "at": Vector2(-62.0, 26.0), "radius_m": 13.0, "packs": true, "y": [5.0, 24.0]},
		{"id": "second bottle", "at": Vector2(58.0, 40.0), "radius_m": 13.0, "packs": true, "y": [5.0, 24.0]},
		{"id": "third bottle", "at": Vector2(30.0, -62.0), "radius_m": 13.0, "packs": true, "y": [8.5, 28.0]},
		{"id": "round glass in the middle", "at": Vector2.ZERO, "radius_m": 21.5},
		# Three gates or four stand in a row there, and each shows its price to a ball that comes near. "line_m": no line is nearer.
		{"id": "outer gate", "at": Vector2(-30.0, 508.0), "radius_m": 11.0, "fires": true, "line_m": 30.0},
		{"id": "left gate", "at": Vector2(-15.0, 508.0), "radius_m": 12.0, "fires": true, "line_m": 30.0},
		{"id": "middle gate", "at": Vector2(0.0, 508.0), "radius_m": 11.0, "fires": true, "line_m": 30.0},
		{"id": "right gate", "at": Vector2(15.0, 508.0), "radius_m": 12.0, "fires": true, "line_m": 30.0},
		{"id": "far gate", "at": Vector2(30.0, 508.0), "radius_m": 11.0, "fires": true, "line_m": 30.0},
	],
}
# So far in front of a bottle's door the ground is kept free.
const DOOR_FREE_M := 25.0


# The doors of the bottles among a park's "heat_rows", as they stand there.
static func doors(heat_rows: Array) -> Array:
	return heat_rows.filter(func(row: Dictionary) -> bool: return row.kind == "bottle").map(func(row: Dictionary) -> Dictionary:
		return {"at": Vector2(row.at[0], row.at[1]), "yaw_deg": float(row.yaw_deg), "house_m": float(row.size[0]), "free_m": DOOR_FREE_M})


# How far a spot is from the free strip in front of a door, 0 in it. The door looks along +z turned by its yaw.
static func off_the_door(door: Dictionary, at: Vector2) -> float:
	var off: Vector2 = at - door.at
	var look := Vector2.DOWN.rotated(-deg_to_rad(door.yaw_deg))
	var half: float = door.house_m * 0.5
	var ahead := off.dot(look)
	return Vector2(maxf(0.0, absf(off.dot(look.orthogonal())) - half), maxf(0.0, maxf(half - ahead, ahead - half - door.free_m))).length()


# The rows of the crew at a place: the crew's own, with what is different there.
static func crew_at(id: String) -> Dictionary:
	var place: Dictionary = PLACES[id]
	var crew: Dictionary = place.crew
	var row: Dictionary = crew.duplicate(true)
	row.merge(place.get("differs", {}), true)
	var runaway: Dictionary = row.runaway
	runaway.merge(place.get("runs", {}), true)
	var spots: Array = KEEP_OUT[place.map]
	row.cold = spots.filter(func(spot: Dictionary) -> bool: return not spot.get("fires", false))
	return row


# Where no pack walks in.
static func no_packs(map: String) -> Array:
	var spots: Array = KEEP_OUT.get(map, [])
	return spots.filter(func(spot: Dictionary) -> bool: return spot.get("packs", false))


# The places of a map where a crew is at work.
static func at_work(map: String) -> Array:
	return _at_work(PLACES, map)


# The same for the great balls of a map.
static func rounds(map: String) -> Array:
	return _at_work(ROUNDS, map)


static func _at_work(all: Dictionary, map: String) -> Array:
	return all.keys().filter(func(id: String) -> bool: return all[id].map == map and all[id].at_work)
