extends MultiMeshInstance3D

# The boards and poles that tumble in the head of the ride's flood. They surface at its crest, turn over in the broken
# water and are left behind, and new ones come up. All of them are there from the start, so nothing is built in play.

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
# trough_water.gdshader keeps the water this shallow between these distances from a ball.
const NEAR_DEEP_M := 0.9
const NEAR_M := Vector2(9.0, 24.0)
const FLOATS := 16

var _trough: Trough
var _seeds: Array[Vector4] = []
var _buffer := PackedFloat32Array()
var _clock := 0.0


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
	for i in COUNT:
		_seeds.append(Vector4(luck.randf(), luck.randf_range(-1.0, 1.0), luck.randf(), luck.randf()))
		var pole := i % 3 == 2
		var size := Vector3(0.14, 0.14, luck.randf_range(1.6, 3.4)) if pole else Vector3(0.24, 0.06, luck.randf_range(1.2, 3.2))
		for k in 3:
			_buffer[i * FLOATS + 12 + k] = size[k]
		_buffer[i * FLOATS + 15] = luck.randf()
	still()


func still() -> void:
	for i in COUNT:
		_write(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	multimesh.buffer = _buffer


func show_ride(ride: TroughRide, ball: Vector3, delta: float) -> void:
	_clock += delta
	var over := ride.line()
	var on_ground := ride.on_ground_line
	for i in COUNT:
		var luck := _seeds[i]
		var left := lerpf(LEFT_BEHIND_MPS.x, LEFT_BEHIND_MPS.y, luck.z)
		var back := fposmod(luck.x * (AHEAD_M + BEHIND_M) + _clock * left, AHEAD_M + BEHIND_M) - AHEAD_M
		var d := ride.front - back
		if d < 1.0 or d > over.total - 1.0 or not on_ground and _trough.break_span >= 0 and ride.fallen[_trough.break_span] == 1 and d > _trough.spans[_trough.break_span].x or ride.over_a_hole(d):
			_write(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
			continue
		var side := over.side(d)
		var half := TroughRide.GROUND_HALF_M if on_ground else _trough.radius * 0.72
		var across := (luck.y + 0.12 * sin(_clock * 1.7 + luck.w * 20.0)) * half * 0.8
		var deep := TroughRide.depth_behind(maxf(back, 0.4))
		var up := deep * (1.0 - 0.35 * across * across / (half * half)) + 0.35 * sin(_clock * 3.1 + luck.w * 40.0)
		var lean := 0.0 if on_ground else _trough.lean(d) * lerpf(1.0, 0.2, smoothstep(8.0, 40.0, back))
		var at := over.at(d)
		var near := 1.0 - smoothstep(NEAR_M.x, NEAR_M.y, at.distance_to(ball))
		if near > 0.0:
			var bowl := 0.0 if on_ground else _trough.radius - sqrt(maxf(_trough.radius * _trough.radius - across * across, 0.0))
			up = lerpf(up, minf(up, bowl + NEAR_DEEP_M), near)
		# The crest throws them up and over itself; behind it they settle and float.
		var wild := 1.0 - smoothstep(4.0, 20.0, back)
		up += wild * 0.9 * absf(sin(_clock * 2.3 + luck.x * 30.0))
		var off := Vector2(across, up - _trough.radius).rotated(lean)
		at += side * off.x + Vector3.UP * (off.y + _trough.radius)
		var size := smoothstep(CLEAR_OF_BALL_M, CLEAR_OF_BALL_M + 1.5, at.distance_to(ball)) * smoothstep(-AHEAD_M, 0.0, back) \
			* (1.0 - smoothstep(BEHIND_M - 4.0, BEHIND_M, back))
		var turned := 5.0 * (1.0 - exp(-maxf(back + AHEAD_M, 0.0) / 9.0)) * (3.0 + 4.0 * luck.w)
		var turn := Basis(over.tangent(d), lean) * Basis(Vector3.UP, luck.w * TAU + back * 0.06) * Basis(Vector3.RIGHT, turned) * Basis(Vector3.BACK, turned * 0.4 * luck.y)
		_write(i, Transform3D(turn.scaled_local(Vector3.ONE * size), at))
	multimesh.buffer = _buffer


func _write(i: int, to: Transform3D) -> void:
	var from := i * FLOATS
	for row in 3:
		_buffer[from + row * 4] = to.basis.x[row]
		_buffer[from + row * 4 + 1] = to.basis.y[row]
		_buffer[from + row * 4 + 2] = to.basis.z[row]
		_buffer[from + row * 4 + 3] = to.origin[row]
