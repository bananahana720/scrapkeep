extends RefCounted

# The last scene of the Waking, as one clock that starts when the ball meets the bolt.
# It wins the fight at the end and asks nothing of the player: the ball rolls on throughout.
# The double beat, one long blow and one short, is the game's own signal. Other places may
# play it too, so its two lengths live here and nowhere else.

const WIND := [0.45, 0.85, 1.2, 1.48, 1.7, 1.86]
const STRIKE := 2.05
const LOOSE := 2.6
const PICK := 3.5
const PLACE := 5.1
# Three seconds in which nothing at all happens.
const LONG := PLACE + 3.0
const SHORT := LONG + 0.85
# The bolts lie still again before anybody says a word.
const SPEAK := SHORT + 1.2
const OVER := SPEAK + 2.6
const LONG_BEAT := 0.62
const SHORT_BEAT := 0.3

var clock := 0.0


func running() -> bool:
	return clock > 0.0


# Each beat once, in order, whatever the clock rate.
func tick(delta: float) -> Array[String]:
	var from := clock
	clock += delta
	var out: Array[String] = []
	for at: float in WIND:
		if from < at and at <= clock:
			out.append("wind")
	for beat: Array in [["strike", STRIKE], ["place", PLACE], ["long", LONG], ["short", SHORT], ["speak", SPEAK], ["over", OVER]]:
		if from < beat[1] and beat[1] <= clock:
			out.append(beat[0])
	return out


# How hard the ram is drawn back, 0..1, and 1 at the moment of the strike.
static func drawn(t: float) -> float:
	return smoothstep(0.3, STRIKE - 0.12, t) if t < STRIKE - 0.07 else 0.0


# Height of the floor's bolts. Two hops, the second half as long and half as high.
static func hop(t: float) -> float:
	if t >= LONG and t < LONG + LONG_BEAT:
		return 1.1 * _arch((t - LONG) / LONG_BEAT)
	if t >= SHORT and t < SHORT + SHORT_BEAT:
		return 0.5 * _arch((t - SHORT) / SHORT_BEAT)
	return 0.0


static func _arch(u: float) -> float:
	return 4.0 * u * (1.0 - u)
