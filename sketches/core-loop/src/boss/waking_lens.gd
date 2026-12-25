extends RefCounted

# Keeps the lens inside the bowl of the hall while the ball rides its bank. Behind a ball on the bank the
# lens would hang outside of the wall, under the rail, over nothing. It is drawn in along its line to the
# ball and lifted until it looks in over the lip. It never turns the view, and it never jumps: from one place
# to the next it slides.

# So high over the bank or the lip.
const OVER := 1.0
# The most it is lifted for each metre it stands from the ball, so the ball stays in the picture.
const LIFT := 0.5
const NEAREST := 3.5
const STEPS := 14
# How fast it goes back out, per second.
const BACK := 3.0
# The fastest it slides, in metres a second beside the ball.
const PACE := 20.0
# A ball that is farther on than this in one picture was put there, and the lens is put there with it.
const CUT := 4.0
# Closer to the middle than this the deck is level and the camera's own rules are enough.
const FROM := 28.0
# It climbs before the bank does: so many metres for each metre to the lip.
const STEEP := 1.2

# (point) -> height of deck and bank below it, the lip's height beyond the lip.
var ground := Callable()
var middle := Vector3.ZERO
var rim := 36.0
var _camera
var _outer := Callable()
var _share := 1.0
var _off := Vector3.INF  # From the ball, as the lens looks: a turn of the view does not change it.
var _ball := Vector3.INF


func hold(camera, centre: Vector3, ground_at: Callable, lip_r := 36.0) -> void:
	middle = centre
	rim = lip_r
	ground = ground_at
	if camera == null or not "channel" in camera:
		return
	_camera = camera
	_outer = camera.channel
	camera.channel = keep_in


func let_go() -> void:
	if is_instance_valid(_camera) and _camera.channel == keep_in:
		_camera.channel = _outer
	_camera = null
	_outer = Callable()
	_ball = Vector3.INF


func keep_in(eye: Vector3, ball: Vector3, looks: Vector3) -> Vector3:
	if _outer.is_valid():
		eye = _outer.call(eye, ball, looks)
	return slide(eye, ball, looks, _camera.get_process_delta_time() if is_instance_valid(_camera) else INF)


# The lens for this picture, `delta` seconds after the last one.
func slide(eye: Vector3, ball: Vector3, looks: Vector3, delta: float) -> Vector3:
	var cut := not _ball.is_finite() or _ball.distance_to(ball) > CUT
	_ball = ball
	var want := settle(eye, ball)
	_share = want.x if cut or want.x < _share else lerpf(_share, want.x, 1.0 - exp(-BACK * delta))
	var facing := Basis.looking_at(looks, Vector3.UP if absf(looks.normalized().y) < 0.99 else Vector3.RIGHT)
	var held := ball.y < _floor(middle) - 0.5
	var goal := (_clear(ball.lerp(eye, _share), held) - ball) * facing
	if cut:
		_off = goal
		return ball + facing * goal
	# Where the bank lifts it as well, it goes a shorter way along, and climbs first.
	var most := PACE * delta
	var way := (goal - _off).limit_length(most)
	var next := _off
	for k in 4:
		next = (_clear(ball + facing * (_off + way), held) - ball) * facing
		if next.distance_to(_off) <= most * 1.2:
			break
		way *= 0.5
	_off = next
	return ball + facing * next


# Lifted clear of the bank below it. A ball under the deck is not one the lens can be kept in the bowl for.
func _clear(at: Vector3, under: bool) -> Vector3:
	return at if under else at + Vector3.UP * _needs(at)


# How far out along its line the lens may stand, 0..1, and how much it is lifted there.
func settle(eye: Vector3, ball: Vector3) -> Vector2:
	if ball.y < _floor(middle) - 0.5:
		return Vector2(1.0, 0.0)
	var far := ball.distance_to(eye)
	var nearest := minf(1.0, NEAREST / maxf(far, 0.01))
	for k in STEPS + 1:
		var share := lerpf(1.0, nearest, float(k) / STEPS)
		var lift := _needs(ball.lerp(eye, share))
		if lift <= LIFT * share * far or k == STEPS:
			return Vector2(share, lift)
	return Vector2(1.0, 0.0)


func _needs(at: Vector3) -> float:
	var out := Vector3(at.x - middle.x, 0.0, at.z - middle.z)
	var far := out.length()
	if far <= FROM:
		return 0.0
	var top := _floor(at) + OVER * smoothstep(FROM, FROM + 2.0, far)
	if far < rim:
		top = maxf(top, _floor(at + out * ((rim + 0.01) / far - 1.0)) + OVER - (rim - far) * STEEP)
	return maxf(0.0, top - at.y)


func _floor(at: Vector3) -> float:
	return float(ground.call(at))
