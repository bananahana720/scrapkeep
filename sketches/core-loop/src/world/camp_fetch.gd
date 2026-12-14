extends RefCounted

const Play := preload("res://src/world/camp_play_meshes.gd")
const NOTICE := 19.0
const RETURN := 23.0
const RUN_TIME := 0.84
const CATCH_TIME := 0.76
const ROUND_TRIP := 1.72
const LEAP := 1.04
const SIZE := 1.32
const REST_YAW := -0.94

var _pen: Transform3D
var _dog: Node3D
var _toy: Node3D
var _home: Vector3
var _jaw: Vector3
var _parked: Vector3
var _flank: Vector3
var _near := false
var _side := -1.0
var _run := 0.0
var _offered := false
var _elapsed := ROUND_TRIP
var _launch: Vector3
var _goal: Vector3
var _release: Vector3
var _intercept: Vector3
var _heading: float
var _trail: MultiMesh


func _init(pen: Transform3D, dog: Node3D, toy: Node3D) -> void:
	_pen = pen
	_dog = dog
	_toy = toy
	_home = _pen.affine_inverse() * dog.position
	_jaw = (_dog.get_node("Sockets/mouth") as Node3D).position + Vector3(0, -0.1, 0.19)
	_parked = toy.position
	_trail = Play.new().sparks(toy.get_parent(), "FetchTrail", 10, Play.SKY)
	reset()


func reset() -> void:
	_near = false
	_run = 0.0
	_offered = false
	_elapsed = ROUND_TRIP
	_trail.visible_instance_count = 0
	_dog.transform = _pen * Transform3D(Basis(Vector3.UP, REST_YAW).scaled(Vector3.ONE * SIZE), _home)
	_toy.position = _parked


func offer() -> void:
	if _elapsed >= ROUND_TRIP:
		_offered = true


func step(delta: float, clock: float, visitor: Vector3, motion: bool) -> void:
	if not motion:
		reset()
		return
	var local := _pen.affine_inverse() * visitor
	var distance := Vector2(local.x, local.z).length()
	if not _near and distance <= NOTICE:
		_near = true
		if _run == 0.0:
			_side = 1.0 if local.x < -5.5 else -1.0
			_flank = _beside(local)
	elif distance > RETURN:
		_near = false
		_offered = false
	if _near:
		_flank = _flank.move_toward(_beside(local), 6.5 * delta)
	_run = move_toward(_run, 1.0 if _near else 0.0, delta / RUN_TIME)
	_elapsed = minf(ROUND_TRIP, _elapsed + delta)
	if _offered and _run >= 1.0 and distance <= 8.6:
		_throw()
	var stride := smoothstep(0.16, 1.0, _run)
	var outside := Vector3(3.0 * _side, _home.y, -0.55)
	var feet := _home.bezier_interpolate(outside, outside.lerp(_flank, 0.23), _flank, stride)
	var toward := local - feet
	var facing := lerp_angle(REST_YAW, atan2(toward.x, toward.z), smoothstep(0.1, 0.91, _run))
	var scoop := smoothstep(0.0, 0.13, _run) * (1.0 - smoothstep(0.16, 0.29, _run))
	var bow := smoothstep(0.8, 1.0, _run) * (0.48 + 0.41 * sin(clock * 6.4))
	bow = maxf(scoop, bow)
	var bounce := absf(sin(stride * TAU)) * 0.58
	if _elapsed < ROUND_TRIP:
		var out := smoothstep(0.12, CATCH_TIME, _elapsed)
		var back := smoothstep(0.91, ROUND_TRIP, _elapsed)
		var chase := smoothstep(0.0, 0.26, _elapsed) * (1.0 - smoothstep(CATCH_TIME, 1.1, _elapsed))
		feet = _launch.lerp(_goal, out).lerp(feet, back)
		facing = lerp_angle(facing, _heading, chase)
		var jump := clampf((_elapsed - CATCH_TIME) / 0.34, -1.0, 1.0)
		bounce = LEAP * (1.0 - jump * jump) + 0.38 * absf(sin(back * TAU))
		bow = lerpf(0.0, bow, back)
	feet.y += bounce + 0.155 * bow
	var stretch := 1.0 - 0.28 * bow + 0.19 * bounce + 0.032 * sin(clock * 3.1)
	var axes := Basis(Vector3.UP, facing) * Basis(Vector3.RIGHT, bow * 0.39) * Basis.from_scale(Vector3(1, stretch, 1) * SIZE)
	_dog.transform = _pen * Transform3D(axes, feet)
	_carry_toy()


func _carry_toy() -> void:
	_toy.position = _parked.lerp(_dog.transform * _jaw, smoothstep(0.07, 0.17, _run))
	if _elapsed < CATCH_TIME:
		var progress := _elapsed / CATCH_TIME
		_toy.position = _arc(progress).lerp(_toy.position, smoothstep(0.9, 1.0, progress))
	if _elapsed < CATCH_TIME + 0.26:
		for index in _trail.instance_count:
			var progress := clampf((_elapsed - (index + 1) * 0.026) / CATCH_TIME, 0.0, 1.0)
			var size := maxf(0.001, (0.245 - 0.019 * index) * sin(progress * PI))
			_trail.set_instance_transform(index, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * size), _arc(progress)))
	elif _trail.visible_instance_count != 0:
		_trail.visible_instance_count = 0


func _throw() -> void:
	_offered = false
	_elapsed = 0.0
	_release = _toy.position
	_launch = _flank
	_goal = Vector3(5.3 * _side, _home.y, 5.4)
	_heading = atan2(_goal.x - _launch.x, _goal.z - _launch.z)
	_intercept = _pen * (_goal + Vector3.UP * LEAP + Basis(Vector3.UP, _heading) * (_jaw * Vector3(1, 1.19, 1) * SIZE))
	_trail.visible_instance_count = _trail.instance_count


func _arc(progress: float) -> Vector3:
	var bend := _pen.basis * Vector3(0.24 * _side, 1.74, 0.6)
	return _release.lerp(_intercept, progress) + bend * (4.0 * progress * (1.0 - progress))


func _beside(local: Vector3) -> Vector3:
	return Vector3(clampf(local.x + _side * 3.7, -3.25, 3.35), _home.y, clampf(local.z - 1.25, -1.5, 4.3))
