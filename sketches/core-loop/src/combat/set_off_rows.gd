extends RefCounted

# What each kind does when it is set off (set_off.gd). One row for each form, and which kind has which.
#   length, wide, speed: the lane it takes and how fast the blow runs along it.  radius: how far a blast reaches.
#   damage: to every machine it meets.  throw: how fast those fly.  spent: what it costs the machine itself.

const FORMS := {
	# It goes itself: the lunge, the charge, the dive.
	"dash": {"length": 14.0, "wide": 2.6, "speed": 30.0, "damage": 34.0, "throw": 22.0, "spent": 80.0},
	"charge": {"length": 22.0, "wide": 4.4, "speed": 26.0, "damage": 60.0, "throw": 30.0, "spent": 60.0},
	# It stands, and what it shoots flies along the lane.
	"shot": {"length": 20.0, "wide": 1.8, "speed": 44.0, "damage": 34.0, "throw": 22.0, "spent": 20.0},
	# A shell in a bow. `length` is where it comes down.
	"lob": {"length": 13.0, "wide": 0.0, "speed": 20.0, "radius": 5.0, "damage": 45.0, "throw": 26.0, "spent": 10.0},
	# A blast round itself.
	"burst": {"length": 0.0, "wide": 0.0, "speed": 26.0, "radius": 7.0, "damage": 40.0, "throw": 26.0, "spent": 40.0},
}

const KINDS := {
	"chaser": "dash", "prop_crew": "dash", "kite_drone": "dash", "burrower": "dash", "splitter": "dash",
	"plated_brute": "charge", "ballast_heavy": "charge",
	"hooker": "shot", "anchor_crew": "shot", "winch_drone": "shot", "line_cutter": "shot", "boom_tender": "shot",
	"lamp_swarm": "shot", "gap_net": "shot", "mind_hand": "shot", "drill_crew": "shot",
	"lobber": "lob", "bola_thrower": "lob", "netcaster": "lob", "mag_trapper": "lob", "dispatcher": "lob",
	"splitter_pod": "burst", "reactor_relic": "burst", "ramp_flipper": "burst", "pit_jaw": "burst", "foreman": "burst",
	"jolt_layer": "burst", "swatter": "burst",
}

# Hit in its wind-up a machine sets off this many. In the last part of the wind-up, from LATE on, that many, and each blow
# of the chain goes farther, wider and hits harder by LATE_REACH and LATE_FORCE.
const LINKS := Vector2i(4, 8)
const LATE := 0.6
const LATE_REACH := 1.5
const LATE_FORCE := 3.0
# One blow meets its machines one after the other, at least so far apart, or nobody sees who struck whom.
const APART_S := 0.12
# By the ball's speed (movement/speed_tier.gd: walk, cruise, fast, blazing): so many go off when it hits one that does
# not wind up.
const FAST_LINKS := [0, 0, 3, 5]
# Between a machine being met and its own blow going off.
const BEAT_S := 0.3
# How far a machine set off by another turns to reach the next one.
const TURNS_DEG := 40.0
# The first one leaves the way it was hit by less: which side it is hit from is the player's choice.
const FIRST_TURNS_DEG := 15.0
# In a chain that began late every machine finds the next one, wherever it stands.
const LATE_TURNS_DEG := 180.0
# So much a way counts that leads on from the ball. One more machine that a blow meets counts 1.
const AHEAD_WORTH := 0.75
# How far round the ball the machines are looked at, how many at most, and how often.
const LOOK_M := 34.0
const LOOK_MOST := 48
const LOOK_S := 0.1


# {} for a kind that nothing sets off: Wardens, bosses' pieces, and whoever fights alone.
static func row(kind: String) -> Dictionary:
	return FORMS.get(KINDS.get(kind, ""), {})


# The row of a chain that began late.
static func late_row(kind: String) -> Dictionary:
	var out := row(kind).duplicate()
	for key: String in ["length", "wide", "radius"]:
		if out.has(key):
			out[key] = float(out[key]) * LATE_REACH
	if not out.is_empty():
		out.damage = float(out.damage) * LATE_FORCE
	return out


static func form(kind: String) -> String:
	return KINDS.get(kind, "")
