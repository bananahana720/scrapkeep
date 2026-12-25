extends StaticBody3D

# A clock weight on its chain. A rope can hold it; a ball that hangs on it for a moment brings it down.

const Augments := preload("res://src/movement/augments.gd")
const Palette := preload("res://src/core/palette.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")

const HANG_UP := 5.6
const RADIUS := 2.0
# A hook thrown near it takes it.
const HOOK_R := 3.4
const CHAIN := 26.0
const PULL_SECONDS := 0.45
const SAG := 1.6
const UP_AWAY := 13.0
const FALL := 60.0

signal fell(weight)

var kind := "clock_weight"
var radius := RADIUS
var pull := 0.0

var _hang := Vector3.ZERO
var _drop := 0.0
var _speed := 0.0
var _down := false
var _wound := true
var _lamp: StandardMaterial3D


func _init() -> void:
	name = "ClockWeight"
	add_to_group(Augments.STAKE_GROUP)
	collision_mask = 0
	collision_layer = Augments.STAKE_MASK
	var shape := CollisionShape3D.new()
	var ball := SphereShape3D.new()
	ball.radius = HOOK_R
	shape.shape = ball
	add_child(shape)
	var iron := PropMeshes.weathered_material(Palette.CHARCOAL, 0.6, 0.5).duplicate() as StandardMaterial3D
	var brass := PropMeshes.weathered_material(Palette.BRASS, 0.42, 0.7).duplicate() as StandardMaterial3D
	_lamp = Palette.solid(Palette.ANCIENT, 1.6, false)
	_view(PropMeshes.cached_mesh("mind_weight_body", func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		PropMeshes.bevel_cyl(st, Vector3.ZERO, 1.05, 1.05, 3.0, 16)
		st.generate_normals()
		return st.commit()), brass)
	_view(PropMeshes.cached_mesh("mind_weight_band", func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for y in [-1.15, 1.15]:
			PropMeshes.bevel_cyl(st, Vector3.UP * y, 1.2, 1.2, 0.4, 16)
		st.generate_normals()
		return st.commit()), iron)
	_view(PropMeshes.cached_mesh("mind_weight_ring", func() -> ArrayMesh:
		var ring := TorusMesh.new()
		ring.inner_radius = 1.35
		ring.outer_radius = 1.62
		var out := ArrayMesh.new()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ring.get_mesh_arrays())
		return out), _lamp)
	_view(PropMeshes.cached_mesh("mind_weight_chain", func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in int(CHAIN / 0.9):
			var turn := Transform3D(Basis(Vector3.UP, PI * 0.5 * (i % 2)), Vector3.ZERO)
			PropMeshes.bevel_box(st, Vector3.UP * (1.7 + 0.9 * i), Vector3(0.34, 0.8, 0.12), 0.04, 0.5, turn)
		st.generate_normals()
		return st.commit()), iron)


func _view(mesh: Mesh, material: BaseMaterial3D) -> void:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	Palette.fade_scenery(material)
	view.material_override = material
	add_child(view)


func hang(at: Vector3) -> void:
	_hang = at
	_drop = UP_AWAY
	global_position = at + Vector3.UP * _drop
	collision_layer = 0


# Let the chain out so a rope can reach it.
func come_down() -> void:
	_down = false
	_wound = false
	collision_layer = Augments.STAKE_MASK


func hookable() -> bool:
	return collision_layer != 0


func knock(_direction: Vector3, _force: float) -> void:
	pass


func flash() -> void:
	pass


func down() -> bool:
	return _down


# On the floor it holds no line any more. Held on, the ball would be pulled to and fro through it.
func is_dead() -> bool:
	return _down


# The chain lets go for good.
func let_go() -> void:
	if not _wound:
		_fall()


func _fall() -> void:
	_down = true
	_speed = 0.0
	collision_layer = 0
	pull = 0.0


# Wind it back up out of reach.
func wind_up() -> void:
	_down = false
	_wound = true
	collision_layer = 0


# `held` is true while the ball hangs on it.
func step(delta: float, held: bool, floor_y: float) -> void:
	if _down:
		var bottom := floor_y - _hang.y + 1.5
		if _drop > bottom:
			_speed += FALL * delta
			_drop = maxf(bottom, _drop - _speed * delta)
	else:
		_drop = lerpf(_drop, UP_AWAY if _wound else -SAG * pull / PULL_SECONDS, 1.0 - exp(-3.0 * delta))
		pull = pull + delta if held else maxf(0.0, pull - delta)
		if pull >= PULL_SECONDS:
			_fall()
			fell.emit(self)
	_lamp.emission_energy_multiplier = FlashGuard.emit(1.6 if hookable() else 0.0)
	global_position = _hang + Vector3.UP * _drop
