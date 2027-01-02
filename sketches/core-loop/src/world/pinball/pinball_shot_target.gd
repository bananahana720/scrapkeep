class_name PinballShotTarget
extends StaticBody3D

## Shootable Layer-1 bullseye switch drum with colour+shape readiness state.
## Kicks back on hit, leans back during cooldown, and ratchets upright + spins when ready.

const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

var _hinge_pivot: Node3D
var _rotor: Node3D
var _ring_mat: StandardMaterial3D
var _kick_angle := 0.0
var _flash_t := 0.0


func setup_target(radius_m := 1.15, height_m := 2.4, accent := Palette.ARC) -> void:
	collision_layer = 1
	collision_mask = 0

	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = radius_m
	cyl.height = 0.55
	cs.shape = cyl
	cs.position = Vector3(0.0, height_m, 0.0)
	cs.rotation.x = PI * 0.5
	add_child(cs)

	var post_mi := MeshInstance3D.new()
	post_mi.name = "StanchionPost"
	post_mi.mesh = CraftPropMeshes.cached_mesh("pinball_shot_post_%.2f" % height_m, func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, 0.12, 0.0), 0.58, 0.46, 0.24, 10, 0.03)
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, height_m * 0.48, 0.0), 0.22, 0.18, height_m * 0.92, 8, 0.02)
		st.generate_tangents()
		return st.commit())
	post_mi.material_override = CraftPropMeshes.weathered_material(Palette.CHARCOAL, 0.78, 0.35, 0.0, "shot_post")
	add_child(post_mi)

	_hinge_pivot = Node3D.new()
	_hinge_pivot.name = "TargetHinge"
	_hinge_pivot.position = Vector3(0.0, height_m - radius_m * 0.72, 0.0)
	add_child(_hinge_pivot)

	var rim_mi := MeshInstance3D.new()
	rim_mi.name = "BullseyeRim"
	rim_mi.position = Vector3(0.0, radius_m * 0.72, 0.0)
	rim_mi.rotation.x = PI * 0.5
	rim_mi.mesh = CraftPropMeshes.cached_mesh("pinball_shot_rim_%.2f" % radius_m, func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		CraftPropMeshes.bevel_cyl(st, Vector3.ZERO, radius_m, radius_m, 0.28, 16, 0.04)
		CraftPropMeshes.bevel_ring(st, Vector3(0.0, 0.15, 0.0), radius_m * 0.62, radius_m * 0.92, 0.10, 16, 0.02)
		CraftPropMeshes.bevel_ring(st, Vector3(0.0, -0.15, 0.0), radius_m * 0.62, radius_m * 0.92, 0.10, 16, 0.02)
		st.generate_tangents()
		return st.commit())
	rim_mi.material_override = CraftPropMeshes.weathered_material(Palette.LEDGER_CREAM, 0.55, 0.22, 0.0, "shot_rim")
	_hinge_pivot.add_child(rim_mi)

	_rotor = Node3D.new()
	_rotor.name = "BullseyeRotor"
	_rotor.position = Vector3(0.0, radius_m * 0.72, 0.0)
	_hinge_pivot.add_child(_rotor)

	var core_mi := MeshInstance3D.new()
	core_mi.name = "BullseyeCore"
	core_mi.mesh = CraftPropMeshes.cached_mesh("pinball_shot_rotor_%.2f" % radius_m, func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 3:
			var ang := TAU * float(i) / 3.0
			var xf := Transform3D(Basis(Vector3.BACK, ang), Vector3.ZERO)
			CraftPropMeshes.bevel_box(st, Vector3(0.0, radius_m * 0.26, 0.0), Vector3(radius_m * 0.22, radius_m * 0.54, 0.36), 0.02, 0.6, xf)
		st.generate_tangents()
		return st.commit())
	_ring_mat = CraftPropMeshes.weathered_material(accent, 0.38, 0.25, 0.65, "shot_core").duplicate() as StandardMaterial3D
	_ring_mat.emission_enabled = true
	_glow(accent, 0.35, 0.65)
	core_mi.material_override = _ring_mat
	_rotor.add_child(core_mi)


func kick() -> void:
	_kick_angle = deg_to_rad(55.0)
	_flash_t = 0.18


func reset_target() -> void:
	_kick_angle = 0.0
	_flash_t = 0.0
	_hinge_pivot.rotation.x = 0.0


# `readiness` runs from 0, just fired, to 1, ready again.
func step_visual(delta: float, readiness: float) -> void:
	_flash_t = maxf(0.0, _flash_t - delta)
	_kick_angle = move_toward(_kick_angle, lerpf(deg_to_rad(40.0), 0.0, readiness), delta * 4.5)
	_hinge_pivot.rotation.x = -_kick_angle
	if readiness >= 1.0 and not MotionPrefs.reduced_motion:
		_rotor.rotation.z = fposmod(_rotor.rotation.z + 1.4 * delta, TAU)
	if _flash_t > 0.0:
		_glow(Palette.LEDGER_CREAM, 0.80, 2.40)
	elif readiness >= 1.0:
		_glow(Palette.ARC, 0.35, 0.65)
	else:
		_glow(Palette.SLATE, 0.08, 0.18)


func _glow(color: Color, guarded: float, full: float) -> void:
	_ring_mat.emission = color
	var _lit := FlashGuard.set_emission(_ring_mat, guarded, full)
