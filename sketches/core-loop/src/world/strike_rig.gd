extends Node3D

const AppShell := preload("res://src/core/app_shell.gd")
const ClearViewProps := preload("res://src/world/clear_view_props.gd")
const Palette := preload("res://src/core/palette.gd")
const EnemyCampBodies := preload("res://src/world/enemy_camp_bodies.gd")
const CRADLE := preload("res://assets/models/world_three/hd_cradle.glb")
const NEEDLE := preload("res://assets/models/world_three/hd_needle.glb")
const FALL_S := 0.55
const REST_S := 0.82
# So long a ball's weight takes to press a fallen needle into the ground.
const PRESS_S := 0.13

var _cold := Palette.solid(Color("172133"), 0, false)
var _hot := Palette.unshaded(Color("8afaff"))
var _lamp: MeshInstance3D
var _pivot: MeshInstance3D
var _basket: Array[BaseMaterial3D] = []
var _lit := false
var _time := REST_S
var _axis := Vector3.ZERO
var _angle := 0.0
var _pressed := 0.0


func setup(piece: PackedScene, at: Vector3) -> void:
	position = at
	var model := piece.instantiate() as Node3D
	add_child(model)
	EnemyCampBodies.apply_surfaces(model, 3, piece == CRADLE)
	model.tree_exiting.connect(_retire.bind(model), CONNECT_ONE_SHOT)
	if piece == NEEDLE and not AppShell.headless():
		ClearViewProps.mark(model)
	_lamp = model.find_child("Lamp", true, false)
	_pivot = model.find_child("Arm" if piece == CRADLE else "Bend", true, false)
	if piece == CRADLE:
		for mat: BaseMaterial3D in [_cold, _hot]:
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_HASH
			_basket.append(mat)
		for part: MeshInstance3D in [_pivot, model.find_child("Base", true, false)]:
			for surface in part.mesh.get_surface_count():
				var mat := part.get_active_material(surface).duplicate() as BaseMaterial3D
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_HASH
				part.set_surface_override_material(surface, mat)
				_basket.append(mat)
	reset()


func reset() -> void:
	_time = REST_S
	_pivot.basis = Basis.IDENTITY
	for mat in _basket:
		mat.albedo_color.a = 1.0
	_lit = true
	light(false)


func light(on: bool) -> void:
	if _lit == on:
		return
	_lit = on
	_lamp.material_override = _hot if on else _cold
	# The needle lamp shares the foot pivot. Scale only the cradle lens.
	if _lamp.get_parent() != _pivot:
		_lamp.scale = Vector3.ONE * (1.35 if on else 1.0)


func throw_ball() -> void:
	_time = 0.0


func swing(delta: float, ball: Vector3) -> void:
	# Fade the back of the basket when the ball rolls through it.
	var local := to_local(ball)
	var fade := (1.0 - smoothstep(1.5, 6.5, local.z)) * (1.0 - smoothstep(10.0, 17.0, local.length()))
	var alpha := 1.0 - 0.85 * fade
	for mat in _basket:
		if not is_equal_approx(mat.albedo_color.a, alpha):
			mat.albedo_color.a = alpha
	if _time >= REST_S:
		return
	_time = minf(REST_S, _time + delta)
	var up := 1.0 - pow(1.0 - minf(1.0, _time / 0.17), 3.0)
	_pivot.rotation.x = -1.64 * up * (1.0 - smoothstep(0.26, REST_S, _time))


func tip(direction: Vector3) -> void:
	light(false)
	_axis = Vector3.UP.cross(direction).normalized()
	_angle = Vector3.UP.angle_to(direction)
	_time = 0.0


func fall(delta: float) -> bool:
	_time = minf(FALL_S, _time + delta)
	_pivot.basis = Basis(_axis, _angle * pow(_time / FALL_S, 2.0))
	return _time >= FALL_S


# Goes `drop` metres down at its foot while it turns into `direction`. True once it lies there.
func press(delta: float, drop: float, direction: Vector3) -> bool:
	var left := 1.0 - _pressed
	_pressed = minf(1.0, _pressed + delta / PRESS_S)
	var share := (left - (1.0 - _pressed)) / left if left > 0.0 else 1.0
	position.y -= drop * (left - (1.0 - _pressed))
	_pivot.basis = Basis(Quaternion(_pivot.basis.y.normalized(), _pivot.basis.y.normalized().slerp(direction, share))) * _pivot.basis
	return _pressed >= 1.0


func _retire(model: Node3D) -> void:
	# Release per-surface paints while their mesh is still live.
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in part.get_surface_override_material_count():
			part.set_surface_override_material(i, null)
