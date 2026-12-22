extends RefCounted

# How the Mind stops: four gloves come down, one on each of four half bars. The clock's hands are still by the first,
# a quarter of the red light goes out with each, and on the last the sky is given back.

const GLOVES := 4
const FIRST := 1.0
const APART := 0.7
const FALL := 0.9
const FADE := 0.3
const DARK := 0.28
const SKY_AFTER := 0.1
const SKY_SECONDS := 1.5
const OFFER_AFTER := 0.45

var clock := -1.0
var lands: Array[float] = []

var _next := 0


# `stops` is when the band's parts stop, in seconds from now. Without a band the gloves keep their own time.
func begin(stops: Array[float]) -> void:
	clock = 0.0
	_next = 0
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
	return smoothstep(lands[-1] + SKY_AFTER, lands[-1] + SKY_AFTER + SKY_SECONDS, clock)


func offering() -> bool:
	return on() and clock >= lands[-1] + OFFER_AFTER
