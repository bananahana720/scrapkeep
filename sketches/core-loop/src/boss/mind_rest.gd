extends RefCounted

# How the Mind stops. Four gloves come down, one on each of four half bars; the clock's hands are still by the first and
# a quarter of the red light goes out with each. Then nothing is heard for SILENCE and more, until something below beats twice, evenly. Where
# its third beat is due, every light goes down by a notch instead, and the beat comes far too late.

const GLOVES := 4
const FIRST := 1.0
const APART := 0.7
const FALL := 0.9
const FADE := 0.3
const DARK := 0.28
const SKY_SECONDS := 1.8
const SILENCE := 3.0
const BEATS := [7.0, 8.8, 12.4]
const BEAT_STRENGTH := [1.0, 1.0, 0.7]
const LOOKS_DOWN := 0.35
const LOOK_SECONDS := 0.9
const DUE := 10.6
const NOTCH := 0.7
const NOTCH_SECONDS := 0.3
const OFFER_AT := 13.0

var clock := -1.0
var lands: Array[float] = []

var _next := 0
var _beats := 0


# `stops` is when the band's parts stop, in seconds from now. Without a band the gloves keep their own time.
func begin(stops: Array[float]) -> void:
	clock = 0.0
	_next = 0
	_beats = 0
	lands = stops.duplicate()
	if lands.size() != GLOVES:
		lands.clear()
		for k in GLOVES:
			lands.append(FIRST + APART * k)


func on() -> bool:
	return clock >= 0.0


# The gloves that have to start down this tick to be on the floor in time.
func step(delta: float) -> Array[int]:
	var out: Array[int] = []
	if not on():
		return out
	clock += delta
	while _next < lands.size() and clock >= lands[_next] - FALL:
		out.append(_next)
		_next += 1
	return out


# The red light left, 1 to 0: it goes in quarters.
func red() -> float:
	var out := 1.0
	for at in lands:
		out -= smoothstep(at, at + FADE, clock) / lands.size()
	return maxf(0.0, out)


# How fast the hands of the clock still turn.
func turning() -> float:
	return 1.0 - smoothstep(0.0, lands[0], clock)


# How much of the sky's own light is back.
func sky() -> float:
	return smoothstep(BEATS[0], BEATS[0] + SKY_SECONDS, clock)


# How strong a beat from below falls this tick, 0 for none.
func beat_due() -> float:
	if not on() or _beats >= BEATS.size() or clock < BEATS[_beats]:
		return 0.0
	_beats += 1
	return BEAT_STRENGTH[_beats - 1]


# What is left of every light in sight.
func notch() -> float:
	return lerpf(1.0, NOTCH, smoothstep(DUE, DUE + NOTCH_SECONDS, clock))


# How far the machine has bent its face to the floor.
func looks_down() -> float:
	return smoothstep(BEATS[0] + LOOKS_DOWN, BEATS[0] + LOOKS_DOWN + LOOK_SECONDS, clock)


func offering() -> bool:
	return on() and clock >= OFFER_AT
