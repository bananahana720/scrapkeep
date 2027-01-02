extends Node3D

# A side of the Lamp Warden's cage that a blow has torn off. It flies on ahead of the ball, into the picture, goes end over
# end once and sticks in the floor of the bowl, where it stays for the rest of the fight. Only drawn: nothing touches it.

const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

# It falls this fast, so a short flight is a flat one: a fast lens passes over it.
const FALLS := 49.0
# How deep its foot sticks, and how far it leans on the way it came.
const DEEP_M := 1.3
const LEANS_DEG := 32.0
# Hot where it was torn, and soon cold iron again.
const HOLDS_S := 0.05
const COOLS_S := 0.7
const GLOWS := 0.35
# Stuck, it still swings for a moment.
const SWINGS_S := 0.8
const SWING_DEG := 9.0
const SWINGS_HZ := 4.5

var _iron: StandardMaterial3D
var _cold := Color.BLACK
var _hot := Color.WHITE
var _age := 0.0
var _flies_s := 1.0
var _say: Callable
var _from := Transform3D.IDENTITY
var _to := Transform3D.IDENTITY
var _over := Vector3.RIGHT


# `mesh` stands on its foot and is `tall` metres high. `iron` is its own: it glows alone. `say` takes whether it sticks yet, and where.
func build(mesh: Mesh, tall: float, iron: StandardMaterial3D, hot: Color, say: Callable) -> void:
	_say = say
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = iron
	view.position = Vector3.DOWN * tall * 0.5
	add_child(view)
	_iron = iron
	_cold = iron.albedo_color
	_hot = hot


# From the place of its middle to the floor at `floor_at`, in so many seconds.
func fly(from: Transform3D, floor_at: Vector3, tall: float, seconds: float) -> void:
	_from = from.orthonormalized()
	_flies_s = seconds
	_over = Vector3.UP.cross(floor_at - from.origin).normalized()
	var up := Vector3.UP.rotated(_over, deg_to_rad(LEANS_DEG))
	_to = Transform3D(Basis(_over, up, _over.cross(up)), floor_at + up * (tall * 0.5 - DEEP_M))
	_age = 0.0
	_pose()
	reset_physics_interpolation()
	_tell(false)
	set_physics_process(true)


func flying() -> bool:
	return is_physics_processing() and _age < _flies_s


func _physics_process(delta: float) -> void:
	var flew := _age < _flies_s
	_age += delta
	_pose()
	if flew and _age >= _flies_s:
		_tell(true)
	if _age >= _flies_s + SWINGS_S:
		set_physics_process(false)


func _pose() -> void:
	var share := clampf(_age / _flies_s, 0.0, 1.0)
	var spin := 0.0 if MotionPrefs.reduced_motion else TAU * share
	var held := Basis(_from.basis.get_rotation_quaternion().slerp(_to.basis.get_rotation_quaternion(), share))
	var stuck := _age - _flies_s
	if stuck > 0.0 and not MotionPrefs.reduced_motion:
		var fades := maxf(0.0, 1.0 - stuck / SWINGS_S)
		spin = deg_to_rad(SWING_DEG) * fades * fades * sin(stuck * TAU * SWINGS_HZ)
	var at := _from.origin.lerp(_to.origin, share) + Vector3.UP * FALLS * 0.5 * _flies_s * _flies_s * share * (1.0 - share)
	global_transform = Transform3D(Basis(_over, spin) * held, at)
	var heat := 1.0 - smoothstep(HOLDS_S, COOLS_S, _age)
	_iron.albedo_color = _cold.lerp(_hot, FlashGuard.whiten(heat))
	_iron.emission_energy_multiplier = FlashGuard.info(heat * GLOWS)


func _tell(sticks: bool) -> void:
	if _say.is_valid():
		_say.call(sticks, global_position)
