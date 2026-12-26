extends RefCounted

# Five moving messages are what a player can follow. Above that the least important give way, the chain counter first,
# then the head of a machine met on the way, then the mark of a side job. The goal and danger never do.
# In a fight what is drawn in the park counts too, and the order is another: red marks and the way out of them always
# stay, then the place to hit or roll to, then what is out of the picture, then a key, then the hook's ring, and who
# dealt the last blow goes first.

const LIMIT := 5
# One that gave way comes back only when there has been room this long, so nothing blinks at the limit.
const BACK_S := 0.6
const SIDE := "side"
const ROGUE := "rogue"
const CHAIN := "chain"
const SPOT := "spot"
const HEAD := "head"
const KEY := "key"
const HOOK := "hook"
const HURT := "hurt"
const ORDER := [SIDE, ROGUE, CHAIN]
const FIGHT_ORDER := [SPOT, HEAD, KEY, HOOK, HURT, SIDE, CHAIN]

var _wait := {}


# `fixed` is how many messages stay whatever happens, `asking` one entry for each that could give way.
func step(delta: float, fixed: int, asking: Array, order := ORDER) -> void:
	var used := fixed
	for who: String in order:
		var wants := asking.count(who)
		if used + wants > LIMIT:
			_wait[who] = BACK_S
			continue
		_wait[who] = maxf(0.0, float(_wait.get(who, 0.0)) - delta)
		used += wants


# A new park begins with room for everybody: what waited in the last one's fight has nothing to do with it.
func clear() -> void:
	_wait.clear()


func shows(who: String) -> bool:
	return float(_wait.get(who, 0.0)) <= 0.0
