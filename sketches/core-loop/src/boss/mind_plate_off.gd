extends Node3D

# A plate that a broken piece of the Mind loses: it leaves the machine where the player looks, crosses the picture away
# from the ball, lands, and is gone a moment later. Nothing can bump into it.

const LoosePaint := preload("res://src/core/loose_paint.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const UP := 9.5
const PULL := 24.0
const SPIN := 5.0
const SIZE := 0.8
const LIES := 0.45
const HOP := 0.3
const STAYS := 0.5
const SINKS := 0.4

signal landed(at)

var ground := func(_x: float, _z: float) -> float: return 0.0

var _speed := Vector3.ZERO
var _axis := Vector3.RIGHT
var _down := -1.0
var _hopped := false


func _init() -> void:
	name = "MindPlateOff"


# `plate` is one of the machine's own, `way` how it leaves, in metres a second along the floor.
func throw(plate: MeshInstance3D, from: Vector3, way: Vector3) -> void:
	var copy := MeshInstance3D.new()
	copy.mesh = plate.mesh
	copy.material_override = plate.material_override
	for k in plate.get_surface_override_material_count():
		copy.set_surface_override_material(k, plate.get_surface_override_material(k))
	add_child(copy)
	copy.position = -plate.mesh.get_aabb().get_center()
	scale = Vector3.ONE * SIZE
	LoosePaint.wear(self)
	global_position = from
	_speed = way + Vector3.UP * UP
	_axis = Vector3.UP.cross(way).normalized()


func _physics_process(delta: float) -> void:
	# The room can go while the plate is still in the air, and its floor goes with it.
	if not ground.is_valid():
		queue_free()
		return
	if _down >= 0.0:
		_down += delta
	if _down > STAYS:
		scale = Vector3.ONE * SIZE * maxf(0.01, 1.0 - (_down - STAYS) / SINKS)
		if _down > STAYS + SINKS:
			queue_free()
		return
	var at := global_position + _speed * delta
	_speed += Vector3.DOWN * PULL * delta
	var floor_y: float = ground.call(at.x, at.z) + LIES
	if at.y <= floor_y and _speed.y < 0.0:
		at.y = floor_y
		if _down < 0.0:
			_down = 0.0
			landed.emit(at)
		_speed = Vector3(_speed.x * HOP, 0.0 if _hopped else -_speed.y * HOP, _speed.z * HOP)
		_hopped = true
	global_position = at
	if _down < 0.0 and not MotionPrefs.reduced_motion:
		rotate(_axis, SPIN * delta)
	elif _down >= 0.0:
		var flat := Basis.looking_at(Vector3.UP, _axis).get_rotation_quaternion()
		global_basis = Basis(global_basis.get_rotation_quaternion().slerp(flat, 1.0 - exp(-9.0 * delta))).scaled(Vector3.ONE * SIZE)
