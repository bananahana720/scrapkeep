extends Node3D

# A stop sign: eight sides and a bar across, read by its shape before its colour. At rest it is dull iron with a rim and
# a bar of cold steel. The rim carries the eight corners where the plate is as dark as what stands behind it. Red would say "this hurts you now" and cream "yours to use", and it means neither: this way is shut.
# When it refuses a blow it flashes white and is dull again at once.

const Palette := preload("res://src/core/palette.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")

const R := 1.3
const THICK := 0.12
const RIM := 0.13
# Bluer than iron is: the low sun over this floor turns a plain dark grey brown.
const IRON := Color("0d1b26")
const BAR := Palette.SLATE_INK
const WHITE := Color("eef4f8")
const FLASH_SECONDS := 0.28
const FLASH := 2.2
# The bar and the rim carry a little light of their own, so the sign reads on the shaded side of the machine.
const BAR_LIT := 0.5
# Nearer to the camera than the ball it thins out over this many metres, so it never hides the ball.
const THINS := 1.5

var _plate := _look(IRON)
var _bar := _look(BAR)
var _flash := 0.0


func _init() -> void:
	name = "StopSign"
	_part("Plate", "mind_stop_plate", _stop_plate, _plate)
	_part("Bar", "mind_stop_bar", _stop_bar, _bar)
	_part("Rim", "mind_stop_rim", _stop_rim, _bar)
	_show()


func _process(delta: float) -> void:
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta)
		_show()


# It turns a blow away.
func refuse() -> void:
	_flash = FLASH_SECONDS
	_show()


# 1 the moment it refuses, 0 at rest.
func flashing() -> float:
	return _flash / FLASH_SECONDS


# `out` is how far the ball is from the camera.
func clear_sight(out: float) -> void:
	for look in [_plate, _bar]:
		Palette.fade_scenery(look)
		look.distance_fade_max_distance = maxf(look.distance_fade_max_distance, out)
		look.distance_fade_min_distance = maxf(look.distance_fade_min_distance, out - THINS)


func _show() -> void:
	var share := flashing()
	_plate.albedo_color = IRON.lerp(WHITE, share)
	_plate.emission_energy_multiplier = FlashGuard.emit(FLASH * share, 0.0)
	_bar.albedo_color = BAR.lerp(WHITE, share)
	_bar.emission = _bar.albedo_color
	_bar.emission_energy_multiplier = FlashGuard.emit(BAR_LIT + FLASH * share, BAR_LIT)


static func _look(color: Color) -> StandardMaterial3D:
	var look := Palette.solid(color, 0.0, false)
	look.cull_mode = BaseMaterial3D.CULL_DISABLED
	look.emission_enabled = true
	look.emission = WHITE
	Palette.fade_scenery(look)
	return look


func _part(label: String, key: String, build: Callable, look: Material) -> void:
	var view := MeshInstance3D.new()
	view.name = label
	view.mesh = PropMeshes.cached_mesh(key, build)
	view.material_override = look
	add_child(view)


static func _stop_plate() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for k in 8:
		var a := Vector3.UP.rotated(Vector3.BACK, TAU * (k + 0.5) / 8.0) * R
		var b := Vector3.UP.rotated(Vector3.BACK, TAU * (k + 1.5) / 8.0) * R
		var front := Vector3.FORWARD * THICK
		for p in [front, a + front, b + front, -front, b - front, a - front, a + front, a - front, b - front, a + front, b - front, b + front]:
			st.add_vertex(p)
	st.generate_normals()
	return st.commit()


static func _stop_rim() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var front := Vector3.FORWARD * (THICK + 0.02)
	for k in 8:
		var a := Vector3.UP.rotated(Vector3.BACK, TAU * (k + 0.5) / 8.0)
		var b := Vector3.UP.rotated(Vector3.BACK, TAU * (k + 1.5) / 8.0)
		for p in [a * (R - RIM), a * R, b * R, a * (R - RIM), b * R, b * (R - RIM)]:
			st.add_vertex(p + front)
	st.generate_normals()
	return st.commit()


static func _stop_bar() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	PropMeshes.bevel_box(st, Vector3.FORWARD * THICK, Vector3(R * 1.6, R * 0.58, 0.12), 0.03)
	st.generate_normals()
	return st.commit()
