extends Node3D

const Palette := preload("res://src/core/palette.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const BallRules := preload("res://src/movement/ball_rules.gd")
const BallState := preload("res://src/movement/ball_state.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const GuideMarks := preload("res://src/world/guide_marks.gd")


const LIFT := 24.0
const FLOOR_RAMP := 0.5
const RINGS := 7
const RING_RADIUS := 3.2
const RING_FIRST := 0.08
const RING_STEP := 0.075
const LANDING_RINGS := 0
const PAD_RADIUS := 7.0
const LANDING_CLEARANCE := Tuning.RADIUS + Tuning.SKIN
const LANDING_LIMIT := 4.0
const THREADED := 0.05
const TURN_TIME := 0.45

var gravity := 26.0
var landing_point := Vector3.INF

var _origin := Vector3.ZERO
var _velocity := Vector3.ZERO
var _from := Vector3.ZERO
var _flying := false
var _time := 0.0
var _rings: Array[MeshInstance3D] = []
var _landing: Array[MeshInstance3D] = []
var _pad: MeshInstance3D
var _paint: ShaderMaterial
var _pad_time := 0.0
var _turn_to := Vector3.ZERO
var _camera = null
var _turn := 0.0
var _view_turn := 0.0
var _view_given := 0.0


static func launch_velocity(current: Vector3, floor_speed: float, fallback_heading: Vector3) -> Vector3:
	var flat := Vector3(current.x, 0.0, current.z)
	if flat.length() < floor_speed:
		var heading := flat.normalized() if flat.length() > 0.5 else Vector3(fallback_heading.x, 0.0, fallback_heading.z).normalized()
		flat = heading * floor_speed
	return flat + Vector3.UP * LIFT


static func arc_point(origin: Vector3, velocity: Vector3, g: float, t: float) -> Vector3:
	return origin + velocity * t + Vector3.DOWN * 0.5 * g * t * t


func setup() -> void:
	# Show the upcoming path. The curved launch can point back through
	# the camera, so soften the hoops before the lens reaches them.
	var mat := Palette.unshaded(Color(EventKinds.color("launched"), 0.55))
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mat.distance_fade_min_distance = 5.5
	mat.distance_fade_max_distance = 10.0
	for i in RINGS:
		_rings.append(_ring(mat, RING_RADIUS))
	_pad = MeshInstance3D.new()
	_pad.mesh = PropMeshes.launch_landing_pad(PAD_RADIUS)
	_pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var paint := ShaderMaterial.new()
	paint.shader = Shader.new()
	paint.shader.code = """
shader_type spatial;
render_mode unshaded, shadows_disabled;
uniform vec3 tint : source_color;
uniform vec3 rim_tint : source_color;
uniform float radius;
varying vec2 plate;
void vertex() {
	plate = VERTEX.xz / radius;
	VERTEX.y *= 0.05;
}
void fragment() {
	vec2 p = plate;
	float v = p.y - 0.55 * abs(p.x);
	float chevron = max(abs(p.x) - 0.65, min(abs(v + 0.45), abs(v + 0.12)) - 0.09);
	float rail = max(abs(abs(p.x) - 0.84) - 0.045, abs(p.y) - 0.65);
	float mark = min(rail, chevron);
	if (mark > 0.045) { discard; }
	ALBEDO = mix(tint, rim_tint, smoothstep(0.0, 0.02, mark));
}
"""
	paint.set_shader_parameter("tint", Palette.AMBER)
	paint.set_shader_parameter("rim_tint", Color(0.035, 0.035, 0.035))
	paint.set_shader_parameter("radius", PAD_RADIUS)
	_paint = paint
	_pad.material_override = paint
	_pad.visible = false
	add_child(_pad)


func set_world(world_id: int) -> void:
	if _paint == null:
		return
	var look: Dictionary = GuideMarks.WORLD_LOOKS.get(world_id, {})
	if look.has("launch_paint"):
		_paint.set_shader_parameter("tint", look["launch_paint"])
		_paint.set_shader_parameter("rim_tint", look.get("launch_rim", Color(0.035, 0.035, 0.035)))
	else:
		_paint.set_shader_parameter("tint", Palette.AMBER)
		_paint.set_shader_parameter("rim_tint", Color(0.035, 0.035, 0.035))


func _ring(mat: Material, radius: float) -> MeshInstance3D:
	var ring := MeshInstance3D.new()
	ring.mesh = PropMeshes.launch_flight_ring(radius)
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.visible = false
	add_child(ring)
	return ring


static func rail_start(current: Vector3) -> Vector3:
	return Vector3(current.x, 0.0, current.z) + Vector3.UP * LIFT


func aim(heading: Vector3, camera = null) -> void:
	var flat := Vector3(heading.x, 0.0, heading.z)
	_turn_to = flat.normalized() if flat.length() > 0.01 else Vector3.ZERO
	_camera = camera


func fire(origin: Vector3, velocity: Vector3, from := Vector3.INF) -> void:
	_origin = origin
	_velocity = velocity
	_from = velocity if from == Vector3.INF else from
	_flying = true
	_time = 0.0
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	_turn = flat.signed_angle_to(_turn_to, Vector3.UP) if _turn_to != Vector3.ZERO and flat.length() > 0.5 else 0.0
	_view_turn = 0.0
	_view_given = 0.0
	if _turn_to != Vector3.ZERO and is_instance_valid(_camera):
		_view_turn = angle_difference(float(_camera.yaw), atan2(-_turn_to.x, -_turn_to.z))
	for i in RINGS:
		var t := RING_FIRST + i * RING_STEP
		_place_ring(_rings[i], path_point(origin, _from, velocity, gravity, _turn, t), rail_velocity(_from, velocity, gravity, _turn, t))


static func turned_share(t: float) -> float:
	return smoothstep(0.0, TURN_TIME, t)


static func turned_flat(flat: Vector3, turn: float, t: float) -> Vector3:
	return flat.rotated(Vector3.UP, turn * turned_share(t)) if turn != 0.0 else flat


static func rail_velocity(from: Vector3, velocity: Vector3, g: float, turn: float, t: float) -> Vector3:
	var flat := Vector3(from.x, 0.0, from.z).lerp(Vector3(velocity.x, 0.0, velocity.z), smoothstep(0.0, FLOOR_RAMP, t))
	return turned_flat(flat, turn, t) + Vector3.UP * (velocity.y - g * t)


static func path_point(origin: Vector3, from: Vector3, velocity: Vector3, g: float, turn: float, t: float) -> Vector3:
	var tick := 1.0 / Engine.physics_ticks_per_second
	var at := origin
	var done := 0.0
	while done < t - 0.000001:
		var slice := minf(tick, t - done)
		var v := rail_velocity(from, velocity, g, turn, done)
		if done == 0.0:
			v.y = 0.0
		v.y -= g * tick
		at += v * slice
		done += slice
	return at


func rail(delta: float):
	if not _flying:
		return null
	_time += delta
	for i in RINGS:
		if _rings[i].visible and RING_FIRST + i * RING_STEP < _time - THREADED:
			_rings[i].visible = false
	var share := turned_share(_time)
	if _view_turn != 0.0 and is_instance_valid(_camera):
		_camera.yaw += _view_turn * (share - _view_given)
	_view_given = share
	return rail_velocity(_from, _velocity, gravity, _turn, _time)


func stop() -> void:
	_flying = false
	for ring in _rings:
		ring.visible = false


func flying() -> bool:
	return _flying


func mark_landing(entry: Vector3, velocity: Vector3, height: Callable, tuning = null) -> Vector3:
	# Forecast the unsteered rigid ball, applying its drag and gravity before each move.
	var tick := 1.0 / Engine.physics_ticks_per_second
	var ball := BallState.new()
	ball.velocity = velocity
	var at := entry
	var gap := at.y - float(height.call(at.x, at.z)) - LANDING_CLEARANCE
	var flight := 0.0
	while flight < LANDING_LIMIT:
		if tuning != null:
			ball.velocity += BallRules.over_speed_drag(ball, tuning, tick)
		ball.velocity.y -= gravity * tick
		var previous := at
		at += ball.velocity * tick
		var next_gap := at.y - float(height.call(at.x, at.z)) - LANDING_CLEARANCE
		if next_gap <= 0.0:
			var share := gap / (gap - next_gap) if gap > 0.0 else 0.0
			at = previous.lerp(at, share)
			flight += tick * share
			break
		gap = next_gap
		flight += tick
	_place_pad(at, height, velocity)
	_pad.visible = true
	_pad_time = flight + 1.5
	landing_point = at
	return at


func _place_pad(at: Vector3, height: Callable, velocity: Vector3) -> void:
	var dx := float(height.call(at.x + PAD_RADIUS, at.z)) - float(height.call(at.x - PAD_RADIUS, at.z))
	var dz := float(height.call(at.x, at.z + PAD_RADIUS)) - float(height.call(at.x, at.z - PAD_RADIUS))
	_pad.basis = Basis(Quaternion(Vector3.UP, Vector3(-dx, 2.0 * PAD_RADIUS, -dz).normalized()))
	var flat := Vector3(velocity.x, 0, velocity.z)
	if flat.length_squared() > 0.001:
		_pad.basis *= Basis.looking_at(flat)
	# Where the grade changes, let the highest edge support the plate.
	var support := float(height.call(at.x, at.z))
	for i in 24:
		var rim := _pad.basis * Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 24.0) * PAD_RADIUS
		support = maxf(support, float(height.call(at.x + rim.x, at.z + rim.z)) - rim.y)
	_pad.position = Vector3(at.x, support + 0.135, at.z)


func clear_landing() -> void:
	_pad.visible = false


func _process(delta: float) -> void:
	if _pad.visible:
		_pad_time -= delta
		if _pad_time <= 0.0:
			clear_landing()


func ring_nodes() -> Array[MeshInstance3D]:
	return _rings.duplicate()


func landing_rings() -> int:
	return _landing.size()


static func _place_ring(ring: MeshInstance3D, at: Vector3, along: Vector3) -> void:
	ring.visible = true
	ring.position = at
	var dir := along.normalized() if along.length() > 0.1 else Vector3.FORWARD
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	ring.basis = Basis.looking_at(dir, up) * Basis(Vector3.RIGHT, PI * 0.5)
