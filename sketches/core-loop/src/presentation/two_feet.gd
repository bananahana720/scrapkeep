extends RefCounted
# Two feet under somebody who is moved by something else. A foot that is down stays on its spot until it is lifted, and it is
# set down where the body will be over it half a step later. So nothing slides, however fast they are taken along. All in the
# metres of the node they walk under. A foot's place is the ball of the foot: the heel lifts while the toe still stands.

# Slower than this somebody stands, and only steps to stand well.
const STANDS := 0.45
const SHUFFLE_S := 0.17
const SHUFFLE_M := 0.13
const SHUFFLE_RAD := 0.45
# A foot that is left behind by more than this over its reach is lifted early.
const LEFT_BEHIND_M := 0.12
const LAND_S := 0.07
const STOPS_S := 0.12
# So far along its way a foot may be set down.
const LANDED := 0.93
const TIPS_RATE := 22.0

# Step length at a stand and more of it for each metre a second, how far a foot on the ground lets the body travel, and how high
# it swings.
var step_m := 0.55
var step_per_mps := 0.12
var reach_m := 0.64
var high_m := 0.10
# Most steps a second.
var most_steps := 6.4

# 0 left, 1 right.
var spot: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var yaw: Array[float] = [0.0, 0.0]
# Heel up, radians. Below 0 the toe is up.
var heel: Array[float] = [0.0, 0.0]
var down: Array[bool] = [true, true]
# 0 to 1 through a stride. The left foot lands at 0, the right one at 0.5.
var phase := 0.0
# The share of a stride a foot is on the ground.
var planted := 1.0
var walking := false
# Held under the body since fly(), until land().
var flying := false
var _from: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _air: Array[float] = [0.0, 0.0]
var _left: Array[float] = [0.0, 0.0]
# How high it is over the way it takes.
var _up: Array[float] = [0.0, 0.0]


func place(at: Vector3, face: float, rests: Array[Vector3], ground: Callable) -> void:
	for i in 2:
		spot[i] = _grounded(at + rests[i].rotated(Vector3.UP, face), ground)
		yaw[i] = face
		heel[i] = 0.0
		down[i] = true
	walking = false
	flying = false


static func _grounded(p: Vector3, ground: Callable) -> Vector3:
	var high: float = ground.call(p.x, p.z)
	return Vector3(p.x, high, p.z)


# `at` is the ground under the body, `rests` where the feet stand beside it when it stands, turned with it by `face`.
func step(delta: float, at: Vector3, face: float, velocity: Vector3, rests: Array[Vector3], ground: Callable) -> void:
	var speed := Vector2(velocity.x, velocity.z).length()
	if speed < STANDS:
		if walking:
			# A foot in the air comes down from where it is.
			for i in 2:
				_left[i] = STOPS_S
		walking = false
		planted = 1.0
		_stand(delta, at, face, rests, ground)
		return
	var way := Vector3(velocity.x, 0.0, velocity.z) / speed
	var long := maxf(step_m + step_per_mps * speed, speed / most_steps)
	var strides := speed / (2.0 * long)
	planted = minf(0.62, reach_m / (2.0 * long))
	if not walking:
		walking = true
		phase = planted * 0.8
	phase = fposmod(phase + strides * delta, 1.0)
	var reach := planted * 2.0 * long
	for i in 2:
		var p := fposmod(phase + 0.5 * i, 1.0)
		var under := at + rests[i].rotated(Vector3.UP, face)
		if p < planted:
			var through := p / planted
			if not down[i] and _air[i] < LANDED:
				# It was on its way somewhere else when they set off.
				_swing(delta, i, LAND_S, _grounded(under + way * reach * (0.5 - through), ground), face, high_m * 0.5)
				_tip(i, 0.0, delta)
				continue
			if not down[i]:
				spot[i] = _grounded(under + way * reach * (0.5 - through), ground)
				_set_down(i, face)
			_tip(i, 0.60 * smoothstep(0.5, 1.0, through), delta)
			var off := spot[i] - under
			off.y = 0.0
			if off.length() <= reach * 0.5 + LEFT_BEHIND_M + speed * delta:
				continue
		var left := maxf((1.0 - p) / strides, 0.0) if p >= planted else LAND_S
		_swing(delta, i, left, _grounded(under + velocity * left + way * reach * 0.5, ground), face, high_m * minf(1.0, 0.4 + speed * 0.1))
		_tip(i, lerpf(0.40 * minf(1.0, speed / 5.0) + 0.2, -0.22, smoothstep(0.1, 0.8, _air[i])), delta)


func _stand(delta: float, at: Vector3, face: float, rests: Array[Vector3], ground: Callable) -> void:
	var worst := -1
	var most := 1.0
	for i in 2:
		if not down[i]:
			var left := maxf(_left[i] - delta, 0.0)
			_left[i] = left
			heel[i] = lerpf(heel[i], 0.0, minf(1.0, delta * 20.0))
			if left > 0.0:
				_swing(delta, i, left, _grounded(at + rests[i].rotated(Vector3.UP, face), ground), face, high_m * 0.6)
			else:
				# Down where it has come to. If that is not well, it steps again.
				spot[i] = _grounded(_from[i], ground)
				_set_down(i, yaw[i])
			worst = 2
			continue
		heel[i] = lerpf(heel[i], 0.0, minf(1.0, delta * 14.0))
		var off := spot[i] - (at + rests[i].rotated(Vector3.UP, face))
		var bad := maxf(Vector2(off.x, off.z).length() / SHUFFLE_M, absf(angle_difference(yaw[i], face)) / SHUFFLE_RAD)
		if bad > most and worst != 2:
			most = bad
			worst = i
	if worst == 0 or worst == 1:
		_lift(worst)
		_left[worst] = SHUFFLE_S


# How far a foot is on its way through the air, 0 to 1.
func air(i: int) -> float:
	return 1.0 if down[i] else _air[i]


# Off the ground with the body, as they are held under it: `held` from the ground under the body.
func fly(delta: float, at: Vector3, face: float, held: Array[Vector3]) -> void:
	walking = false
	var leaves := not flying
	flying = true
	for i in 2:
		if leaves:
			_lift(i)
			_from[i] = spot[i] - at
		_air[i] = minf(1.0, _air[i] + delta / 0.12)
		_left[i] = LAND_S
		spot[i] = at + _from[i].lerp(held[i].rotated(Vector3.UP, face), smoothstep(0.0, 1.0, _air[i]))
		yaw[i] = lerp_angle(yaw[i], face, minf(1.0, delta * 12.0))
		heel[i] = lerpf(heel[i], 0.5, minf(1.0, delta * 12.0))


# After flying: from where the foot is now to the ground.
func land() -> void:
	flying = false
	for i in 2:
		if not down[i]:
			_from[i] = spot[i]
			_up[i] = 0.0
			_air[i] = 0.0


# An ankle turns no faster than this.
func _tip(i: int, to: float, delta: float) -> void:
	heel[i] = move_toward(heel[i], to, TIPS_RATE * delta)


func _lift(i: int) -> void:
	down[i] = false
	_from[i] = spot[i]
	_up[i] = 0.0
	_air[i] = 0.0


func _set_down(i: int, face: float) -> void:
	down[i] = true
	yaw[i] = face


# On its way from where it is now to `to`, there in `left` seconds. It never starts from where it was lifted, so that it goes on
# without a jump when `to` changes under way.
func _swing(delta: float, i: int, left: float, to: Vector3, face: float, high: float) -> void:
	if down[i]:
		_lift(i)
	var was := smoothstep(0.0, 1.0, _air[i])
	_air[i] = 1.0 - (1.0 - _air[i]) * left / (left + delta)
	var part := clampf((smoothstep(0.0, 1.0, _air[i]) - was) / maxf(1.0 - was, 0.0001), 0.0, 1.0)
	_from[i] = _from[i].lerp(to, part)
	_up[i] = lerpf(_up[i], high * sin(PI * _air[i]), 0.5) if left > 0.0 else 0.0
	spot[i] = _from[i] + Vector3.UP * _up[i]
	yaw[i] = lerp_angle(yaw[i], face, part)
