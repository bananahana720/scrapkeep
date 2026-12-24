extends RefCounted

# When a choice that is still owed may open in a park. The first moments of a park belong to the view and the ball: the
# player has steered for STEERED_S since the ball first came down, and nothing has wanted their eyes for CALM_S.
# Every choice starts the wait again, so two never come in a row.

const STEERED_S := 10.0
const CALM_S := 1.0
const STEER_DEADZONE := 0.1

var _landed := false
var _steered := 0.0
var _calm := 0.0


func begin(landed := false) -> void:
	_landed = landed
	_steered = 0.0
	_calm = 0.0


func step(delta: float, down: bool, steer: float, calm: bool) -> void:
	_landed = _landed or down
	if _landed and steer > STEER_DEADZONE:
		_steered += delta
	_calm = _calm + delta if calm else 0.0


# Half a tick of slack: the sum of ten seconds of ticks may fall just short of ten.
func due() -> bool:
	var slack := 0.5 / Engine.physics_ticks_per_second
	return _steered >= STEERED_S - slack and _calm >= CALM_S - slack


func steered_s() -> float:
	return _steered
