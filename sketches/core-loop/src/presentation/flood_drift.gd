extends MultiMeshInstance3D

# The boards and poles that drift in the head of the ride's flood. They surface at its crest, lie along the current,
# roll and dip in it and are left behind, and new ones come up. All of them are there from the start, so nothing is built in play.

const Trough := preload("res://src/world/trough.gd")
const TroughRide := preload("res://src/world/trough_ride.gd")
const SHADER := preload("res://src/world/trough_drift.gdshader")

const COUNT := 14
# From this far ahead of the front to this far behind it, in metres.
const AHEAD_M := 3.0
const BEHIND_M := 30.0
# The water runs under them this much slower than its front, metres a second.
const LEFT_BEHIND_MPS := Vector2(3.0, 7.0)
const CLEAR_OF_BALL_M := 3.5
const CLEAR_OF_EYE_M := 8.0
# trough_water.gdshader keeps the water this shallow between these distances from a ball.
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


func setup(of: Trough, boards: TextureLayered) -> void:
	name = "Drift"
	_trough = of
	var luck := RandomNumberGenerator.new()
	luck.seed = 4871
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("boards_ah", boards)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = BoxMesh.new()
	multimesh.instance_count = COUNT
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3.ONE * -4000.0, Vector3.ONE * 8000.0)
	_buffer.resize(COUNT * FLOATS)
	_ways.resize(COUNT)
	_placed.resize(COUNT)
	_ran.resize(COUNT)
	for i in COUNT:
		_seeds.append(Vector4(luck.randf(), luck.randf_range(-1.0, 1.0), luck.randf(), luck.randf()))
		var pole := i % 3 == 2
		var size := Vector3(0.14, 0.14, luck.randf_range(1.6, 3.4)) if pole else Vector3(0.24, 0.06, luck.randf_range(1.2, 3.2))
		for k in 3:
			_buffer[i * FLOATS + 12 + k] = size[k]
		_buffer[i * FLOATS + 15] = luck.randf()
	still()


func still() -> void:
	_was_front = INF
	for i in COUNT:
		_write(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	multimesh.buffer = _buffer


# ball_m: how far along the ride's line the ball is.
func show_ride(ride: TroughRide, ball: Vector3, ball_m: float, delta: float) -> void:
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
	var sight := (eye.global_position - ball).normalized() if eye != null else Vector3.ZERO
	for i in COUNT:
		var luck := _seeds[i]
		var left := lerpf(LEFT_BEHIND_MPS.x, LEFT_BEHIND_MPS.y, luck.z)
		var runs := moved - left * delta
		_ran[i] = _ran[i] + runs if not all else 0.0
		if not all and i % TURNS != _turn:
			var by := _ways[i] * runs
			var from := i * FLOATS
			_buffer[from + 3] += by.x
			_buffer[from + 7] += by.y
			_buffer[from + 11] += by.z
			continue
		var back := fposmod(luck.x * (AHEAD_M + BEHIND_M) + _clock * left, AHEAD_M + BEHIND_M) - AHEAD_M
		var d := ride.front - back
		if d < 1.0 or d > over.total - 1.0 or not on_ground and _trough.break_span >= 0 and ride.fallen[_trough.break_span] == 1 and d > _trough.spans[_trough.break_span].x:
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
		var near := 1.0 - smoothstep(NEAR_M.x, NEAR_M.y, at.distance_to(ball))
		near *= maxf(reached, smoothstep(-5.0, -1.0, (at - ball).dot(sight)))
		if near > 0.0:
			var bowl := 0.0 if on_ground else _trough.radius - sqrt(maxf(_trough.radius * _trough.radius - across * across, 0.0))
			up = lerpf(up, minf(up, bowl + NEAR_DEEP_M), near)
		# In the broken water of the crest they swing and roll more.
		var wild := 1.0 - smoothstep(4.0, 20.0, back)
		var off := Vector2(across, up - _trough.radius).rotated(lean)
		at += side * off.x + Vector3.UP * (off.y + _trough.radius)
		# In a bend and on the slope of the water it does not go straight along the trough. A new one has no way of its own yet.
		var went := at - _placed[i]
		_ways[i] = went / _ran[i] if _ran[i] > 0.1 and went.length() < _ran[i] * 2.0 else along
		_placed[i] = at
		_ran[i] = 0.0
		var size := smoothstep(CLEAR_OF_BALL_M, CLEAR_OF_BALL_M + 1.5, at.distance_to(ball)) * smoothstep(-AHEAD_M, 0.0, back) \
			* (1.0 - smoothstep(BEHIND_M - 4.0, BEHIND_M, back))
		if eye != null:
			size *= smoothstep(CLEAR_OF_EYE_M, CLEAR_OF_EYE_M + 2.0, at.distance_to(eye.global_position))
		var swings := atan2(along.x, along.z) + SWINGS * (0.4 + wild) * sin(_clock * 0.9 + luck.w * TAU)
		# Its ends follow the slope of the water, and dip.
		var slope := atan(TroughRide.depth_behind(back + 1.0) * 0.5 - TroughRide.depth_behind(maxf(back - 1.0, 0.4)) * 0.5) * (1.0 - near)
		var dips := clampf(slope, -0.3, 0.3) + DIPS * (0.4 + wild) * sin(_clock * 2.3 + luck.x * 30.0)
		var rolls := (0.5 + 1.3 * wild) * sin(_clock * 1.3 + luck.y * 9.0)
		var turn := Basis(along, lean) * Basis(Vector3.UP, swings) * Basis(Vector3.RIGHT, dips) * Basis(Vector3.BACK, rolls)
		_write(i, Transform3D(turn.scaled_local(Vector3.ONE * size), at))
	multimesh.buffer = _buffer


# Where the boards lie that are to be seen now. A board's z runs along its length.
func boards() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for i in COUNT:
		var from := i * FLOATS
		var to := Transform3D()
		for row in 3:
			to.basis.x[row] = _buffer[from + row * 4]
			to.basis.y[row] = _buffer[from + row * 4 + 1]
			to.basis.z[row] = _buffer[from + row * 4 + 2]
			to.origin[row] = _buffer[from + row * 4 + 3]
		if to.basis.z.length() > 0.5:
			out.append(to)
	return out


func _write(i: int, to: Transform3D) -> void:
	var from := i * FLOATS
	for row in 3:
		_buffer[from + row * 4] = to.basis.x[row]
		_buffer[from + row * 4 + 1] = to.basis.y[row]
		_buffer[from + row * 4 + 2] = to.basis.z[row]
		_buffer[from + row * 4 + 3] = to.origin[row]
