extends RefCounted

# What the Warden of the caisson calls on a ball that crosses his bowl to a lit mouth: the same calls every time for the
# pieces he has left, then a quiet. While he calls, the relief valve over the lit mouth turns: shoot it and it spins shut,
# what is still to come does not come, and the quiet is longer.

# Water shoots up on the seam to the mouth, the first time, and from then on where the ball is going.
const VENT := 1
# A piece of roof where the ball is going.
const ROOF := 2
# Roof on both sides of the ball's line, which stays free.
const GATE := 3
# Water where the ball is going and roof on the line behind it.
const BOTH := 4
# Seconds to the next call, then the call, by the pieces he has left.
const CALLS := {
	4: [[1.4, VENT], [0.0, ROOF]],
	3: [[1.3, ROOF], [0.0, GATE]],
	2: [[1.3, ROOF], [1.3, GATE], [0.0, VENT]],
	1: [[1.3, BOTH], [1.3, GATE], [0.0, ROOF]],
}
const QUIET := {4: 2.8, 3: 2.5, 2: 2.2, 1: 2.0}
# How much longer the quiet is that a shot has earned.
const EARNED := 3.0

var shut := 0

var _call := 0


# What he calls now, with this many pieces left.
func now(left: int) -> int:
	return CALLS[clampi(left, 1, 4)][_call][1]


# The call is out. Seconds until the next one.
func done(left: int) -> float:
	var calls: Array = CALLS[clampi(left, 1, 4)]
	var wait: float = calls[_call][0]
	_call += 1
	if _call < calls.size():
		return wait
	_call = 0
	return QUIET[clampi(left, 1, 4)]


# In the middle of a phrase.
func calling() -> bool:
	return _call > 0


func begin() -> void:
	_call = 0


# The valve was shot. Seconds until the next phrase.
func hush(left: int) -> float:
	shut += 1
	_call = 0
	return float(QUIET[clampi(left, 1, 4)]) + EARNED
