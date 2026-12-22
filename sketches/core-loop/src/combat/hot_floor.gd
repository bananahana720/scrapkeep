extends RefCounted
# A hot floor burns a ball that stays on it: one big hit after FIRST_S in
# contact, then one every EVERY_S in contact. Only time touching counts. A gap
# of up to GAP_S stops the count and a longer one starts it again, so hopping
# off is a good answer.

const FIRST_S := 0.5
const EVERY_S := 1.2
const GAP_S := 0.25
# Summed ticks fall a hair short of round seconds.
const SLACK_S := 0.0001

var _held := 0.0
var _away := 0.0
var _next := FIRST_S


# True on the tick a burn lands.
func step(delta: float, touching: bool) -> bool:
	if not touching:
		_away += delta
		if _away > GAP_S + SLACK_S:
			_held = 0.0
			_next = FIRST_S
		return false
	_away = 0.0
	_held += delta
	if _held < _next - SLACK_S:
		return false
	_next = _held + EVERY_S
	return true
