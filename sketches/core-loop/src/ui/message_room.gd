extends RefCounted

# Five moving messages are what a player can follow. Above that the least important give way, the chain counter first,
# then the head of a machine met on the way, then the mark of a side job. The goal, danger and the fight never do.

const LIMIT := 5
# One that gave way comes back only when there has been room this long, so nothing blinks at the limit.
const BACK_S := 0.6
const SIDE := "side"
const ROGUE := "rogue"
const CHAIN := "chain"
const ORDER := [SIDE, ROGUE, CHAIN]
# In a fight a job's mark goes before the head of the machine that is at the ball.
const FIGHT_ORDER := [ROGUE, SIDE, CHAIN]

var _wait := {}


# `fixed` is how many messages stay whatever happens, `asking` one entry for each that could give way.
func step(delta: float, fixed: int, asking: Array, order := ORDER) -> void:
	var used := fixed
	for who: String in order:
		var wants := asking.count(who)
		if used + wants > LIMIT:
			_wait[who] = BACK_S
			continue
		used += wants
		_wait[who] = maxf(0.0, float(_wait.get(who, 0.0)) - delta)


func shows(who: String) -> bool:
	return float(_wait.get(who, 0.0)) <= 0.0
