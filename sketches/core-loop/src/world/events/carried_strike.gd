extends RefCounted

const StormSeek := preload("res://src/world/events/storm_seek.gd")

signal launched(id: String, source: String)

const FUSE_S := 9.0
const JUMP_S := 1.5
const HUM_S := 1.0
# A warning whose beat moved away goes on until the next beat, but no longer than this.
const WAIT_S := 1.0
const LIVE_S := 3.0
const RESCUE_S := 20.0
const TAKE_M := 8.0
const HEIGHT_M := 26.0
const CHAIN_M := 15.0
const CLOCK_EPS := 0.000001

# (hum_s, step_s) -> bool: whether a needle that starts to hum on this step strikes on the park's tick. Unset, any moment will do.
var on_tick := Callable()

var _needles: Array[Vector3] = []
var _needle := Vector3.INF
var _rate := 1.0
var _age := 0.0
var _waited := 0.0
var _left := 0.0
# A thrower took the ball with its bolt: the fuse rests until the ball is down again.
var _rests := false
# How often the fuse ran out on the ball. A spent or delivered bolt does not count.
var burnt_out := 0
var _dry := 0.0
var _latched := {}
var _rescue := ""
var _retry := false


func _init(points: Array[Vector3] = []) -> void:
	_needles = points


func reset() -> void:
	_left = 0.0
	_rests = false
	_dry = 0.0
	_rescue = ""
	_age = 0.0
	_waited = 0.0
	_needle = Vector3.INF
	_latched.clear()
	_retry = false


func free_kites() -> void:
	_rate = 2.0


func add(point: Vector3) -> void:
	if not _needles.has(point):
		_needles.append(point)


func fell(point: Vector3) -> void:
	_needles.erase(point)
	if _needle == point:
		_needle = Vector3.INF


func needle() -> Vector3:
	return _needle


func live() -> bool:
	return _needle.is_finite() and _age + CLOCK_EPS >= HUM_S


# True while the full warning is over and the needle still waits for its beat.
func waiting() -> bool:
	return _needle.is_finite() and _waited > 0.0


func seconds_left() -> float:
	return _left


# Whether the bolt on the ball keeps, and its fuse does not burn.
func rests() -> bool:
	return _rests and _left > 0.0


# The ball is down: its fuse burns on.
func landed() -> void:
	_rests = false


func take() -> bool:
	if _left > 0.0:
		return false
	_needle = Vector3.INF
	_left = FUSE_S
	_dry = 0.0
	_rescue = ""
	_retry = false
	return true


# A last short jump empties the fuse without an expiry backlash.
func jump() -> bool:
	if _left <= 0.0:
		return false
	_left = maxf(0.0, _left - JUMP_S)
	return true


func spend() -> bool:
	if _left <= 0.0:
		return false
	_left = 0.0
	return true


# The hand selects the source during the summit fight. A hop never
# replaces a charge already riding on the ball.
func mark_perch(point: Vector3) -> void:
	_needle = point if _left == 0.0 else Vector3.INF
	_age = HUM_S
	_waited = 0.0


func tick_fuse(delta: float) -> bool:
	if _left <= 0.0 or _rests:
		return false
	_left -= delta
	if _left > CLOCK_EPS:
		return false
	_left = 0.0
	_retry = true
	burnt_out += 1
	return true


# True only on the tick the fuse runs out. Pickup measures to the shaft,
# so a glider and a roller can take the very same strike. A resting storm ends the strike it has begun and picks no other.
func step(delta: float, ball: Vector3, velocity: Vector3, resting := false) -> bool:
	if _left > 0.0:
		return tick_fuse(delta)
	_dry += delta
	if not _needle.is_finite():
		if resting:
			return false
		# Asked only with a needle in reach: the question keeps the park's late beat away.
		var next := StormSeek.ahead(_needles, ball, velocity, _retry)
		if not next.is_finite() or (on_tick.is_valid() and not on_tick.call(HUM_S, delta)):
			return false
		_needle = next
		_age = 0.0
		_waited = 0.0
		_retry = false
	if _beat_moved_away(delta):
		_waited += delta
		if _waited > WAIT_S:
			_needle = Vector3.INF
		return false
	_waited = 0.0
	# Free kites hurry the strike itself, never its warning. A tick that crosses into it hurries only its last part.
	var warned := minf(delta, maxf(0.0, HUM_S - _age))
	_age += warned + (delta - warned) * _rate
	if _age + CLOCK_EPS >= HUM_S + LIVE_S:
		_needle = Vector3.INF
	elif live():
		var closest := Geometry3D.get_closest_point_to_segment(ball, _needle, _needle + Vector3.UP * HEIGHT_M)
		if ball.distance_squared_to(closest) <= TAKE_M * TAKE_M:
			take()
	return false


# True on a step that would end the warning although no beat falls on it.
func _beat_moved_away(delta: float) -> bool:
	var left := HUM_S - _age
	return left > CLOCK_EPS and left <= delta + CLOCK_EPS and on_tick.is_valid() and not on_tick.call(left - CLOCK_EPS, delta)


func rescue_due() -> bool:
	return _rescue.is_empty() and _dry + CLOCK_EPS >= RESCUE_S


func rescue(id: String) -> void:
	_rescue = id


func rescued() -> String:
	return _rescue


func powered(id: String) -> bool:
	return _left > 0.0 or _latched.has(id) or _rescue == id


# A bolt lights the thrower and stays on the ball, through the air and down again.
func fire(id: String, once: bool) -> void:
	_rests = _left > 0.0
	if _latched.has(id):
		launched.emit(id, "lit")
		return
	launched.emit(id, "carry" if _rests else "storm")
	_dry = 0.0
	_rescue = ""
	if once:
		_latched[id] = true
