extends RefCounted

# What the winch of the dam blows up out of the yard between two waters: the same beats every time for the pieces he has
# left, and nothing more once the last lamp is out until the water has run a while. While he blows, the relief valve on
# the drum turns: shoot it and he is out of steam until the next water, which comes sooner and runs longer.

# Steam where the ball will be.
const AIMED := 1
# Steam before the foot of the water, for whoever comes in before the lamps are out.
const FOOT := 2
# By the phase: when the ground begins to whistle on the clock of the lamps, and what it is. It blows Vent.WARNING later.
# The last beat blows with the second lamp, and the water opens with the third.
const CALLS := {
	1: [],
	2: [[-1.0, AIMED], [0.75, AIMED]],
	3: [[-2.75, AIMED], [-1.0, AIMED], [0.75, FOOT]],
}
# A water that runs long does not keep him quiet for ever.
const LINGERS := [[8.0, AIMED], [11.5, AIMED]]

# The water opens at this time of the lamps' clock.
const OPENS := 3.0

var shut := 0

var _turn := -1
var _next := 0
var _hushed := false
# Whether this turn's water has opened.
var _ran := false


static func calls(phase: int) -> Array:
	return CALLS[clampi(phase, 1, 3)] + (LINGERS if phase > 1 else [])


# What begins to whistle now, or 0. `turn` counts the waters and `time` is the clock of their lamps.
func due(phase: int, turn: int, time: float) -> int:
	var all := calls(phase)
	if turn != _turn:
		_turn = turn
		_next = 0
		# A water that a blow on the drum starts anew is still the one the valve was shot for.
		_hushed = _hushed and not _ran
		_ran = false
		# A water that was called sooner skips what would have come before.
		while _next < all.size() and time > float(all[_next][0]) + 0.1:
			_next += 1
	_ran = _ran or time >= OPENS
	if _next >= all.size() or time < float(all[_next][0]):
		return 0
	var call_now: int = all[_next][1]
	_next += 1
	return 0 if _hushed else call_now


# From the first beat before a water to the last. `steaming` is whether the ground whistles now.
func calling(phase: int, steaming: bool) -> bool:
	var own: Array = CALLS[clampi(phase, 1, 3)]
	var beats := own.size()
	return not _hushed and (steaming and _next <= beats or _next > 0 and _next < beats)


# The valve was shot: nothing more until the next water.
func hush() -> void:
	shut += 1
	_hushed = true
