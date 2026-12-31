extends MultiMeshInstance3D

# The boards and poles that drift in the head of the ride's flood. They surface at its crest, lie along the current,
# roll and dip in it and are left behind, and new ones come up. All of them are there from the start, so nothing is built in play.

const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Trough := preload("res://src/world/trough.gd")
const TroughRide := preload("res://src/world/trough_ride.gd")
const SHADER := preload("res://src/world/trough_drift.gdshader")

const COUNT := 14
# From this far ahead of the front to this far behind it, in metres.
const AHEAD_M := 3.0
const BEHIND_M := 30.0
# The water runs under them this much slower than its front, metres a second.
const LEFT_BEHIND_MPS := Vector2(3.0, 7.0)
# One that the ball or the eye has hidden does not come up again this far behind the front: it would be gone at once.
const LATE_M := 24.0
const CLEAR_OF_BALL_M := 3.5
const CLEAR_OF_EYE_M := 8.0
# trough_water.gdshader keeps the water this shallow between these distances from a ball.
const CLEAR_SQ := (CLEAR_OF_BALL_M + 1.5) * (CLEAR_OF_BALL_M + 1.5)
const EYE_SQ := (CLEAR_OF_EYE_M + 2.0) * (CLEAR_OF_EYE_M + 2.0)
const NEAR_DEEP_M := 0.9
const NEAR_M := Vector2(9.0, 24.0)
# How deep a board lies in the water, how far it swings off the current, and how far its ends dip.
const SUNK_M := 0.04
const SWINGS := 0.3
const DIPS := 0.16
const FLOATS := 16
# Each frame places one board in this many anew and carries the rest along. After a leap of the front this long all are placed.
const TURNS := 5
const LEAPS_M := 2.5

var _trough: Trough
var _seeds: Array[Vector4] = []
var _buffer := PackedFloat32Array()
var _clock := 0.0
var _turn := 0
var _was_front := INF
var _was_over: Trough.Line
# How each board goes on for a metre the water runs, where it was placed last, and how far the water has run since.
var _ways := PackedVector3Array()
var _placed := PackedVector3Array()
var _ran := PackedFloat32Array()
# Where each board lies in water of its full depth and from there to the middle of the trough, where it lies in the shallow water
# round the ball and how that goes on. How much of it the ball and the eye leave to be seen.
var _lies := PackedVector3Array()
var _rises := PackedVector3Array()
var _lows := PackedVector3Array()
var _low_ways := PackedVector3Array()
var _low_placed := PackedVector3Array()
var _clear := PackedFloat32Array()
var _still := false


func setup(of: Trough, planks: TextureLayered) -> void:
	name = "Drift"
	_trough = of
	var luck := RandomNumberGenerator.new()
	luck.seed = 4871
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("boards_ah", planks)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = BoxMesh.new()
	multimesh.instance_count = COUNT
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3.ONE * -4000.0, Vector3.ONE * 8000.0)
	var _sized := [_buffer.resize(COUNT * FLOATS), _ways.resize(COUNT), _placed.resize(COUNT), _ran.resize(COUNT), _lies.resize(COUNT), _rises.resize(COUNT),
		_lows.resize(COUNT), _low_ways.resize(COUNT), _low_placed.resize(COUNT), _clear.resize(COUNT)]
	for i in COUNT:
		_seeds.append(Vector4(luck.randf(), luck.randf_range(-1.0, 1.0), luck.randf(), luck.randf()))
		var pole := i % 3 == 2
		var size := Vector3(0.14, 0.14, luck.randf_range(1.6, 3.4)) if pole else Vector3(0.24, 0.06, luck.randf_range(1.2, 3.2))
		for k in 3:
			_buffer[i * FLOATS + 12 + k] = size[k]
		_buffer[i * FLOATS + 15] = luck.randf()
	still()


func is_still() -> bool:
	return _still


func still() -> void:
	if _still:
		return
	_was_front = INF
	_clear.fill(0.0)
	for i in COUNT:
		_write(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	multimesh.buffer = _buffer
	_still = true


# ball_m: how far along the ride's line the ball is.
func show_ride(ride: TroughRide, ball: Vector3, ball_m: float, delta: float) -> void:
	if MotionPrefs.reduced_motion:
		still()
		return
	_still = false
	_clock += delta
	var over := ride.line()
	var on_ground := ride.on_ground_line
	var moved := ride.front - _was_front
	var all := absf(moved) > LEAPS_M or over != _was_over
	_was_front = ride.front
	_was_over = over
	_turn = (_turn + 1) % TURNS
	var reached := smoothstep(-2.0, 2.0, ride.front - ball_m)
	var eye: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	var from_eye := eye.global_position if eye != null else Vector3.INF
	var sight := (from_eye - ball).normalized() if eye != null else Vector3.ZERO
	for i in COUNT:
		var luck := _seeds[i]
		var left := lerpf(LEFT_BEHIND_MPS.x, LEFT_BEHIND_MPS.y, luck.z)
		var runs := moved - left * delta
		_ran[i] = _ran[i] + runs if not all else 0.0
		if not all:
			_lies[i] += _ways[i] * runs
			_lows[i] += _low_ways[i] * runs
		if not all and i % TURNS != _turn:
			# The water sinks round the ball, and the board vanishes before the eye, within a few frames: both in step.
			var lies := _lies[i]
			if _lows[i] != lies:
				lies = lies.lerp(_lows[i], _sinks(lies + _rises[i], ball, sight, reached))
			var shows := 1.0
			if lies.distance_squared_to(ball) < CLEAR_SQ or lies.distance_squared_to(from_eye) < EYE_SQ:
				shows = _clears(lies, ball, from_eye)
			# One that fades only changes its size. One that is hidden is placed anew once it may show again.
			if _clear[i] > 0.0 or shows < 0.1 or _behind(luck.x, left) >= LATE_M:
				var from := i * FLOATS
				if absf(shows - _clear[i]) >= 0.1 and _clear[i] > 0.0:
					var by := shows / _clear[i]
					_clear[i] = shows
					for row in range(from, from + 12, 4):
						_buffer[row] *= by
						_buffer[row + 1] *= by
						_buffer[row + 2] *= by
				_buffer[from + 3] = lies.x
				_buffer[from + 7] = lies.y
				_buffer[from + 11] = lies.z
				continue
		var back := _behind(luck.x, left)
		var d := ride.front - back
		if d < 1.0 or d > over.total - 1.0 or not on_ground and _trough.break_span >= 0 and ride.fallen[_trough.break_span] == 1 and d > _trough.spans[_trough.break_span].x:
			_clear[i] = 0.0
			_write(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
			continue
		var along := over.tangent(d)
		var side := Vector3(-along.z, 0.0, along.x).normalized()
		var half := TroughRide.GROUND_HALF_M if on_ground else _trough.radius * 0.72
		var across := (luck.y + 0.12 * sin(_clock * 1.7 + luck.w * 20.0)) * half * 0.8
		var deep := TroughRide.depth_behind(maxf(back, 0.4))
		var up := deep * (1.0 - 0.35 * across * across / (half * half)) - SUNK_M + 0.12 * sin(_clock * 3.1 + luck.w * 40.0)
		var lean := 0.0 if on_ground else _trough.lean(d) * lerpf(1.0, 0.2, smoothstep(8.0, 40.0, back))
		var at := over.at(d)
		var bowl := 0.0 if on_ground else _trough.radius - sqrt(maxf(_trough.radius * _trough.radius - across * across, 0.0))
		var near := _sinks(at, ball, sight, reached)
		# In the broken water of the crest they swing and roll more.
		var wild := 1.0 - smoothstep(4.0, 20.0, back)
		var off := Vector2(across, up - _trough.radius).rotated(lean)
		var middle := at
		at += side * off.x + Vector3.UP * (off.y + _trough.radius)
		var low := at
		var sunk := Vector2(0.0, minf(bowl + NEAR_DEEP_M - up, 0.0)).rotated(lean)
		low += side * sunk.x + Vector3.UP * sunk.y
		_rises[i] = middle - at
		# In a bend and on the slope of the water it does not go straight along the trough, and what it is off its place it makes
		# up until its next turn. A new one has no way of its own yet.
		var a_turn := runs * TURNS
		if not all and _ran[i] > 0.05 and a_turn > 0.05 and at.distance_to(_placed[i]) < _ran[i] * 2.0 + 0.5:
			_ways[i] = (at - _placed[i]) / _ran[i] + (at - _lies[i]) / a_turn
			_low_ways[i] = (low - _low_placed[i]) / _ran[i] + (low - _lows[i]) / a_turn
		else:
			_ways[i] = along
			_low_ways[i] = along
			_lies[i] = at
			_lows[i] = low
		_placed[i] = at
		_low_placed[i] = low
		_ran[i] = 0.0
		at = _lies[i].lerp(_lows[i], near)
		_clear[i] = _clears(at, ball, from_eye) if _clear[i] > 0.0 or back < LATE_M else 0.0
		var size := _clear[i] * smoothstep(-AHEAD_M, 0.0, back) * (1.0 - smoothstep(BEHIND_M - 4.0, BEHIND_M, back))
		if size == 0.0:
			_write(i, Transform3D(Basis.from_scale(Vector3.ZERO), at))
			continue
		var swings := atan2(along.x, along.z) + SWINGS * (0.4 + wild) * sin(_clock * 0.9 + luck.w * TAU)
		# Its ends follow the slope of the water, and dip.
		var slope := atan(TroughRide.depth_behind(back + 1.0) * 0.5 - TroughRide.depth_behind(maxf(back - 1.0, 0.4)) * 0.5) * (1.0 - near)
		var dips := clampf(slope, -0.3, 0.3) + DIPS * (0.4 + wild) * sin(_clock * 2.3 + luck.x * 30.0)
		var rolls := (0.5 + 1.3 * wild) * sin(_clock * 1.3 + luck.y * 9.0)
		var turn := Basis(along, lean) * Basis.from_euler(Vector3(dips, swings, rolls))
		_write(i, Transform3D(turn.scaled_local(Vector3.ONE * size), at))
	multimesh.buffer = _buffer


# How far behind the front a board lies now.
func _behind(luck: float, left: float) -> float:
	return fposmod(luck * (AHEAD_M + BEHIND_M) + _clock * left, AHEAD_M + BEHIND_M) - AHEAD_M


# 1 where the water runs shallow round the ball and before the eye, as trough_water.gdshader has it.
static func _sinks(at: Vector3, ball: Vector3, sight: Vector3, reached: float) -> float:
	var off := at - ball
	return (1.0 - smoothstep(NEAR_M.x, NEAR_M.y, off.length())) * maxf(reached, smoothstep(-5.0, -1.0, off.dot(sight)))


# 0 where a board would lie in the ball or before the eye.
static func _clears(at: Vector3, ball: Vector3, eye: Vector3) -> float:
	var open := smoothstep(CLEAR_OF_BALL_M, CLEAR_OF_BALL_M + 1.5, at.distance_to(ball))
	return open * smoothstep(CLEAR_OF_EYE_M, CLEAR_OF_EYE_M + 2.0, at.distance_to(eye)) if eye.is_finite() else open


# Where the boards lie that are to be seen now. A board's z runs along its length.
func boards() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for i in COUNT:
		var to := place(i)
		if to.basis.z.length() > 0.5:
			out.append(to)
	return out


# Where this board lies, to be seen or not.
func place(i: int) -> Transform3D:
	var from := i * FLOATS
	var to := Transform3D()
	for row in 3:
		to.basis.x[row] = _buffer[from + row * 4]
		to.basis.y[row] = _buffer[from + row * 4 + 1]
		to.basis.z[row] = _buffer[from + row * 4 + 2]
		to.origin[row] = _buffer[from + row * 4 + 3]
	return to


func _write(i: int, to: Transform3D) -> void:
	var from := i * FLOATS
	var x := to.basis.x
	var y := to.basis.y
	var z := to.basis.z
	_buffer[from] = x.x
	_buffer[from + 1] = y.x
	_buffer[from + 2] = z.x
	_buffer[from + 3] = to.origin.x
	_buffer[from + 4] = x.y
	_buffer[from + 5] = y.y
	_buffer[from + 6] = z.y
	_buffer[from + 7] = to.origin.y
	_buffer[from + 8] = x.z
	_buffer[from + 9] = y.z
	_buffer[from + 10] = z.z
	_buffer[from + 11] = to.origin.z
