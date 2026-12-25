extends RefCounted

# How the Mind stops. Four gloves come down, one on each of four half bars; the clock's hands are still by the first and
# a quarter of the red light goes out with each. Then nothing is heard for SILENCE at least, until something below beats
# twice, evenly. Where its third beat is due, every light goes down by a notch instead, and the beat comes far too late.

const DeepBeat := preload("res://src/core/deep_beat.gd")

const GLOVES := 4
const FIRST := 1.0
const APART := 0.7
const FALL := 0.9
const FADE := 0.3
const DARK := 0.28
const SKY_SECONDS := 1.8
# The band stops on its own half bars, so the last glove can be this late, and its thud rings for TAIL.
const LATEST := 3.65
const TAIL := 0.6
const SILENCE := 3.0
# When each first blow falls. A pair and its free second have to be over before the next is asked for.
const BEATS := [7.3, 9.2, 12.65]
const BEAT_STRENGTH := [1.0, 1.0, 0.7]
# How long after its first blow a pair has been heard out.
const HEARD_OUT := 0.9
const LOOKS_DOWN := 0.35
const LOOK_SECONDS := 0.9
const DUE := 11.1
const NOTCH := 0.6
const NOTCH_SECONDS := 0.06
const OFFER_AT := 13.4
# How long the last glove is held out before the win is over.
const OFFER_SECONDS := 2.0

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


# How strong a beat from below has to be asked for this tick, 0 for none.
func beat_due() -> float:
	if not on() or _beats >= BEATS.size() or clock < BEATS[_beats] - DeepBeat.LEAD_S:
		return 0.0
	_beats += 1
	return BEAT_STRENGTH[_beats - 1]


# The third beat was due and has not come: every lamp of the run goes down to NOTCH, within NOTCH_SECONDS.
func lamps_sink() -> bool:
	return on() and clock >= DUE


# How far the machine has bent its face to the floor.
func looks_down() -> float:
	return smoothstep(BEATS[0] + LOOKS_DOWN, BEATS[0] + LOOKS_DOWN + LOOK_SECONDS, clock)


# The second pair from below has been heard out: from here on the machine may speak.
func silence_over() -> bool:
	return on() and clock >= BEATS[1] + HEARD_OUT


func offering() -> bool:
	return on() and clock >= OFFER_AT


func offer_left() -> float:
	return maxf(0.0, OFFER_AT + OFFER_SECONDS - clock)
