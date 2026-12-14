extends RefCounted

const NOTICE := 19.0
const RETURN := 23.0
const RUN_TIME := 0.84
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
var _play := 0.0


func _init(pen: Transform3D, dog: Node3D, toy: Node3D) -> void:
	_pen = pen
	_dog = dog
	_toy = toy
	_home = _pen.affine_inverse() * dog.position
	_jaw = (_dog.get_node("Sockets/mouth") as Node3D).position + Vector3(0, -0.1, 0.19)
	_parked = toy.position
	reset()


func reset() -> void:
	_near = false
	_run = 0.0
	_play = 0.0
	_dog.transform = _pen * Transform3D(Basis(Vector3.UP, REST_YAW).scaled(Vector3.ONE * SIZE), _home)
	_toy.position = _parked


func offer() -> void:
	_play = 1.0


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
	if _near:
		_flank = _flank.move_toward(_beside(local), 6.5 * delta)
	_run = move_toward(_run, 1.0 if _near else 0.0, delta / RUN_TIME)
	_play = maxf(0.0, _play - delta)
	var stride := smoothstep(0.16, 1.0, _run)
	var outside := Vector3(3.0 * _side, _home.y, -0.55)
	var feet := _home.bezier_interpolate(outside, outside.lerp(_flank, 0.23), _flank, stride)
	var toward := local - feet
	var facing := lerp_angle(REST_YAW, atan2(toward.x, toward.z), smoothstep(0.1, 0.91, _run))
	var scoop := smoothstep(0.0, 0.13, _run) * (1.0 - smoothstep(0.16, 0.29, _run))
	var bow := smoothstep(0.8, 1.0, _run) * (0.48 + 0.41 * sin(clock * 6.4))
	bow = maxf(scoop, maxf(bow, smoothstep(0.24, 0.55, _play) * (1.0 - smoothstep(0.64, 0.9, _play))))
	var bounce := absf(sin(stride * TAU)) * 0.58
	feet.y += bounce + 0.155 * bow
	var stretch := 1.0 - 0.28 * bow + 0.25 * bounce + 0.032 * sin(clock * 3.1)
	var axes := Basis(Vector3.UP, facing) * Basis(Vector3.RIGHT, bow * 0.39) * Basis.from_scale(Vector3(1, stretch, 1) * SIZE)
	_dog.transform = _pen * Transform3D(axes, feet)
	_toy.position = _parked.lerp(_dog.transform * _jaw, smoothstep(0.07, 0.17, _run))


func _beside(local: Vector3) -> Vector3:
	return Vector3(clampf(local.x + _side * 3.7, -3.25, 3.35), _home.y, clampf(local.z - 1.25, -1.5, 4.3))
