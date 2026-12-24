extends RefCounted

# Keeps the lens inside the bowl of the hall while the ball rides its bank. Behind a ball on the bank the
# lens would hang outside of the wall, under the rail, over nothing. It is drawn in along its line to the
# ball and lifted until it looks in over the lip. It never turns the view.

# So high over the bank or the lip.
const OVER := 1.0
# The most it is lifted for each metre it stands from the ball, so the ball stays in the picture.
const LIFT := 0.4
const NEAREST := 3.5
const STEPS := 14
# How fast it goes back out, per second. In it goes at once.
const BACK := 3.0
# Closer to the middle than this the deck is level and the camera's own rules are enough.
const FROM := 28.0

# (point) -> height of deck and bank below it, the lip's height beyond the lip.
var ground := Callable()
var middle := Vector3.ZERO
var _camera
var _outer := Callable()
var _share := 1.0
var _lift := 0.0


func hold(camera, centre: Vector3, ground_at: Callable) -> void:
	middle = centre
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


func keep_in(eye: Vector3, ball: Vector3, looks: Vector3) -> Vector3:
	if _outer.is_valid():
		eye = _outer.call(eye, ball, looks)
	var want := settle(eye, ball)
	var ease := 1.0 - exp(-BACK * _camera.get_process_delta_time()) if is_instance_valid(_camera) else 1.0
	_share = want.x if want.x < _share else lerpf(_share, want.x, ease)
	var at := ball.lerp(eye, _share)
	# What is needed is taken at once, the rest sinks away.
	_lift = maxf(want.y, lerpf(_lift, want.y, ease))
	_lift = maxf(_lift, _needs(at)) if ball.y > _floor(ball) - 0.5 else _lift
	return at + Vector3.UP * _lift


# How far out along its line the lens may stand, 0..1, and how much it is lifted there.
func settle(eye: Vector3, ball: Vector3) -> Vector2:
	if ball.y < _floor(ball) - 0.5:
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
	return maxf(0.0, _floor(at) + OVER - at.y) if Vector2(at.x - middle.x, at.z - middle.z).length() > FROM else 0.0


func _floor(at: Vector3) -> float:
	return float(ground.call(at))
