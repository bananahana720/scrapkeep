extends RefCounted

# When a choice that is still owed may open in a park. The first moments of a park belong to the view and the ball: the
# player has steered for STEERED_S since the ball first came down, and nothing has wanted their eyes for CALM_S.
# Every choice starts the wait again, so two never come in a row.
# A choice never opens while the ball is steered hard: braked, or its course turning faster than HARD_DEG_S. Holding on
# straight ahead is not that, and neither is a course that turns because the ball hardly moves.

const STEERED_S := 10.0
const CALM_S := 1.0
const STEER_DEADZONE := 0.1
const HARD_DEG_S := 30.0
const HARD_FROM_MPS := 4.0
# A hard turn is over this long after the course has last turned hard.
const HARD_AFTER_S := 0.3

var _landed := false
var _steered := 0.0
var _calm := 0.0
var _course := Vector2.ZERO
var _hard_left := 0.0


func begin(landed := false) -> void:
	_landed = landed
	_steered = 0.0
	_calm = 0.0


func step(delta: float, down: bool, steer: float, calm: bool) -> void:
	_landed = _landed or down
	if _landed and steer > STEER_DEADZONE:
		_steered += delta
	_calm = _calm + delta if calm and not steered_hard() else 0.0


# Every tick the ball is the player's, in a park and after a win.
func watch(delta: float, velocity: Vector3, braked: bool) -> void:
	var course := Vector2(velocity.x, velocity.z)
	_hard_left = maxf(0.0, _hard_left - delta)
	var moves: bool = course.length() >= HARD_FROM_MPS and _course.length() >= HARD_FROM_MPS
	if moves and (braked or absf(_course.angle_to(course)) > deg_to_rad(HARD_DEG_S) * delta):
		_hard_left = HARD_AFTER_S
	_course = course


func steered_hard() -> bool:
	return _hard_left > 0.0


# Half a tick of slack: the sum of ten seconds of ticks may fall just short of ten.
func due() -> bool:
	var slack := 0.5 / Engine.physics_ticks_per_second
	return _steered >= STEERED_S - slack and _calm >= CALM_S - slack


func steered_s() -> float:
	return _steered
