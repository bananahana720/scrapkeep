extends MultiMeshInstance3D

const BallState := preload("res://src/movement/ball_state.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const TRACK := preload("res://assets/shaders/roll_track.gdshader")
const STEP := 0.46
const SLOTS := 48
const LIFE := 0.72
const CIRCUMFERENCE := TAU * Tuning.RADIUS

var _terrain
var _anchor := Vector3.INF
var _normal := Vector3.UP
var _soft := false
var _run := 0.0
var _next := 0
var _time := 0.0
var _last := 0.0


func _init(terrain) -> void:
	name = "RollTrack"
	top_level = true
	_terrain = terrain
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var box := BoxMesh.new()
	box.size = Vector3(1.36, 0.48, 1.0)
	var stamp := ShaderMaterial.new()
	stamp.shader = TRACK
	stamp.render_priority = -9
	# Four bites per turn keep the pattern moving forwards even in a 30 fps replay.
	stamp.set_shader_parameter("pitch", CIRCUMFERENCE / 4.0)
	box.material = stamp
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = box
	multimesh.instance_count = SLOTS
	clear()


func clear() -> void:
	visible = false
	multimesh.visible_instance_count = 0
	_next = 0
	_time = 0.0
	_last = 0.0
	_run = 0.0
	_soft = false
	_anchor = Vector3.INF


func step(delta: float, at: Vector3, state: BallState) -> void:
	if delta <= 0.0:
		return
	_time += delta
	if visible and _time - _last >= LIFE:
		clear()
	if state.on_floor() and state.contact_normal.y >= 0.65:
		_press(at - state.contact_normal * Tuning.RADIUS, state.contact_normal)
	else:
		_anchor = Vector3.INF
	if visible:
		set_instance_shader_parameter("clock", _time / LIFE)


func _press(point: Vector3, normal: Vector3) -> void:
	var distance := point.distance_to(_anchor)
	if distance < STEP:
		return
	var ground: Dictionary = _terrain.material_at(point)
	var soft: bool = ground.get("material") == "sand" and absf(point.y - float(ground.surface_y)) <= 0.32
	if soft and _soft and distance <= 2.0 and absf(normal.dot(point - _anchor)) < distance * 0.80:
		# Extrude just this piece of the curve. Even on a bank, the tread's pitch
		# comes from the shell's path length, independent of the render clock.
		var path := (point - _anchor) / distance
		var side := (_normal + normal).cross(path).normalized()
		var frame := Basis(side, path.cross(side), path * distance)
		var stamp := Transform3D(frame, point.lerp(_anchor, 0.5))
		multimesh.set_instance_transform(_next, stamp)
		multimesh.set_instance_custom_data(_next, Color(_run, _time / LIFE, 0.0, 1.0))
		multimesh.visible_instance_count = mini(SLOTS, multimesh.visible_instance_count + 1)
		_next = (_next + 1) % SLOTS
		_run = fmod(_run + distance, CIRCUMFERENCE)
		_last = _time
		visible = true
	_anchor = point
	_normal = normal
	_soft = soft
