extends SceneTree

const Palette := preload("res://src/core/palette.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/presentation/flash_guard.gd")
const Projectile := preload("res://src/combat/projectile.gd")
const SiltBoil := preload("res://src/combat/silt_boil.gd")
const ChurnGround := preload("res://src/combat/churn_ground.gd")
const LampSwarm := preload("res://src/combat/lamp_swarm.gd")
const Splitter := preload("res://src/combat/splitter.gd")
const Dispatcher := preload("res://src/combat/dispatcher.gd")
const Rogue := preload("res://src/combat/rogue.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("tom2_enemy_attack_vfx_test")


class FakeTerrain extends RefCounted:
	func height(_x: float, _z: float) -> float:
		return 0.0


class FakeTarget extends Node3D:
	func ball_position() -> Vector3:
		return global_position

	func planar_velocity() -> Vector3:
		return Vector3.ZERO


static func _is_raw_greybox(mesh: Mesh) -> bool:
	return mesh is SphereMesh or mesh is BoxMesh or mesh is CylinderMesh or mesh is CapsuleMesh or mesh is PrismMesh


static func _max_radial(aabb: AABB) -> float:
	var lo := aabb.position
	var hi := aabb.end
	return maxf(maxf(absf(lo.x), absf(hi.x)), maxf(absf(lo.z), absf(hi.z)))


static func _max_extent(aabb: AABB) -> float:
	var lo := aabb.position
	var hi := aabb.end
	return maxf(maxf(absf(lo.x), absf(hi.x)), maxf(maxf(absf(lo.y), absf(hi.y)), maxf(absf(lo.z), absf(hi.z))))


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_planted_greybox_trap()
	_check_projectile()
	_check_silt_boil()
	_check_churn_ground()
	_check_lamp_swarm()
	_check_splitter_pop()
	_check_dispatcher_pod()
	_check_rogue_fallbacks()
	_check_reduced_motion_and_flash_guard()
	MotionPrefs.reduced_motion = false
	FlashGuard.on = false
	Projectile.reset_for_tests()
	quit(_t.verdict())


func _check_planted_greybox_trap() -> void:
	var planted_sphere := SphereMesh.new()
	var planted_box := BoxMesh.new()
	var planted_cyl := CylinderMesh.new()
	var planted_cap := CapsuleMesh.new()
	_t.check("planted greybox trap flags SphereMesh", _is_raw_greybox(planted_sphere))
	_t.check("planted greybox trap flags BoxMesh", _is_raw_greybox(planted_box))
	_t.check("planted greybox trap flags CylinderMesh", _is_raw_greybox(planted_cyl))
	_t.check("planted greybox trap flags CapsuleMesh", _is_raw_greybox(planted_cap))


func _check_projectile() -> void:
	var arena := Node3D.new()
	root.add_child(arena)
	var target := FakeTarget.new()
	arena.add_child(target)
	var terrain := FakeTerrain.new()
	var shot := Projectile.new()
	arena.add_child(shot)
	shot.setup(target, terrain, arena, func() -> bool: return true, Vector3(0.0, 2.0, 0.0), Vector3(12.0, 0.0, 0.0), 1.6)
	var shell := shot.find_child("MortarShell", true, false) as MeshInstance3D
	var trail := shot.find_child("VelocityTrail", true, false) as MeshInstance3D
	_t.check("projectile builds crafted MortarShell ArrayMesh", shell != null and shell.mesh is ArrayMesh and not _is_raw_greybox(shell.mesh))
	_t.check("projectile mortar has body and band surfaces", shell != null and shell.mesh.get_surface_count() == 2)
	_t.check("projectile mortar fits within 0.75 m radius", shell != null and _max_extent(shell.mesh.get_aabb()) <= Projectile.SHELL_RADIUS + 0.01)
	_t.check("projectile builds VelocityTrail ArrayMesh", trail != null and trail.mesh is ArrayMesh and not _is_raw_greybox(trail.mesh))
	var before_band := shell.get_surface_override_material(1) as StandardMaterial3D
	var before_trail := trail.material_override as StandardMaterial3D
	_t.check("hostile mortar band uses HAZARD tint", before_band != null and before_band.albedo_color.is_equal_approx(Palette.HAZARD))
	MotionPrefs.reduced_motion = false
	shot._physics_process(0.1)
	_t.check("mortar shell tumbles in flight when motion is enabled", shell.rotation.length() > 0.01)
	var batted := shot.bat()
	_t.check("projectile bat() returns true", batted)
	var after_body := shell.get_surface_override_material(0) as StandardMaterial3D
	var after_band := shell.get_surface_override_material(1) as StandardMaterial3D
	var after_trail := trail.material_override as StandardMaterial3D
	_t.check("returned mortar transforms to AMBER/SAND palette",
		after_body != null and after_band != null and after_body.albedo_color.is_equal_approx(Palette.AMBER) and after_band.albedo_color.is_equal_approx(Palette.SAND))
	_t.check("returned trail switches away from hostile material", after_trail != null and after_trail != before_trail)
	_t.check("projectile balance constants remain invariant",
		is_equal_approx(Projectile.GRAVITY, 26.0) and is_equal_approx(Projectile.BLAST_RADIUS, 3.6) and is_equal_approx(Projectile.DAMAGE, 12.0) and is_equal_approx(Projectile.RETURN_FLIGHT, 0.9))
	arena.free()


func _check_silt_boil() -> void:
	var outer := SiltBoil._build_outer_mesh()
	var core := SiltBoil._build_core_mesh()
	_t.check("silt boil outer ring is crafted ArrayMesh", outer is ArrayMesh and not _is_raw_greybox(outer))
	_t.check("silt boil core is crafted ArrayMesh", core is ArrayMesh and not _is_raw_greybox(core))
	_t.check("silt boil outer silhouette locked to RADIUS", _max_radial(outer.get_aabb()) <= SiltBoil.RADIUS + 0.05)
	_t.check("silt boil balance constants remain invariant",
		is_equal_approx(SiltBoil.WARN, 1.2) and is_equal_approx(SiltBoil.RADIUS, 4.5) and is_equal_approx(SiltBoil.DAMAGE, 10.0))


func _check_churn_ground() -> void:
	var patch := ChurnGround._build_churn_mesh()
	_t.check("churn ground patch is crafted ArrayMesh", patch is ArrayMesh and not _is_raw_greybox(patch))
	_t.check("churn ground footprint locked to CELL * 0.62", _max_radial(patch.get_aabb()) <= ChurnGround.CELL * 0.62 + 0.05)
	_t.check("churn ground balance constants remain invariant",
		is_equal_approx(ChurnGround.CELL, 3.0) and is_equal_approx(ChurnGround.DRAG, 0.35) and ChurnGround.MAX_LEVEL == 3)


func _check_lamp_swarm() -> void:
	var lamp := LampSwarm._build_lure_lamp_mesh()
	_t.check("lamp swarm lure lantern is crafted 2-surface ArrayMesh", lamp is ArrayMesh and not _is_raw_greybox(lamp) and lamp.get_surface_count() == 2)
	_t.check("lamp swarm lantern fits within LAMP_RADIUS", _max_extent(lamp.get_aabb()) <= LampSwarm.LAMP_RADIUS + 0.02)
	_t.check("lamp swarm balance constants remain invariant",
		is_equal_approx(LampSwarm.HP, 35.0) and LampSwarm.LAMP_COUNT == 3 and is_equal_approx(LampSwarm.BLOOM_RADIUS, 9.0) and is_equal_approx(LampSwarm.BEAM_DAMAGE, 6.0))


func _check_splitter_pop() -> void:
	var pop_mesh := Splitter.Pop._build_pop_mesh()
	_t.check("splitter pop shell is crafted 2-surface ArrayMesh", pop_mesh is ArrayMesh and not _is_raw_greybox(pop_mesh) and pop_mesh.get_surface_count() == 2)
	_t.check("splitter pop shell bounded by BODY_RADIUS * 1.1", _max_radial(pop_mesh.get_aabb()) <= Splitter.BODY_RADIUS * 1.1 + 0.05)
	_t.check("splitter balance constants remain invariant",
		is_equal_approx(Splitter.HP, 140.0) and is_equal_approx(Splitter.POP_DELAY, 0.4) and Splitter.SPLIT_PODS == 3)


func _check_dispatcher_pod() -> void:
	var pod_mesh := Dispatcher._get_pod_mesh()
	_t.check("dispatcher pod mesh is crafted ArrayMesh (no CapsuleMesh)", pod_mesh is ArrayMesh and not _is_raw_greybox(pod_mesh) and pod_mesh.get_surface_count() >= 2)
	var pod := MeshInstance3D.new()
	pod.mesh = pod_mesh
	Dispatcher._apply_flush_pod_materials(pod)
	_t.check("dispatcher flush pod preserves distinct two-surface materials",
		pod.material_override == null and pod.get_surface_override_material(0) != null and pod.get_surface_override_material(1) != null)
	Dispatcher._apply_return_pod_materials(pod)
	var ret_hull := pod.get_surface_override_material(0) as StandardMaterial3D
	var ret_band := pod.get_surface_override_material(1) as StandardMaterial3D
	_t.check("dispatcher returned pod uses AMBER/SAND two-surface materials",
		ret_hull != null and ret_band != null and ret_hull.albedo_color.is_equal_approx(Palette.AMBER) and ret_band.albedo_color.is_equal_approx(Palette.SAND))
	pod.free()
	_t.check("dispatcher balance constants remain invariant",
		is_equal_approx(Dispatcher.HP, 60.0) and is_equal_approx(Dispatcher.POD_RADIUS, 0.55) and is_equal_approx(Dispatcher.FLUSH_DAMAGE, 18.0))


func _check_rogue_fallbacks() -> void:
	var plate := Rogue._box_mesh(Vector3(2.0, 1.0, 0.4))
	var drum := Rogue._cylinder_mesh(0.6, 1.4)
	var core := Rogue._core_mesh(0.9)
	var flyball := Rogue._counterweight_mesh(0.3)
	_t.check("rogue fallback plate is crafted ArrayMesh", plate is ArrayMesh and not _is_raw_greybox(plate))
	_t.check("rogue fallback drum is crafted ArrayMesh", drum is ArrayMesh and not _is_raw_greybox(drum))
	_t.check("rogue fallback core is crafted ArrayMesh bounded by radius",
		core is ArrayMesh and not _is_raw_greybox(core) and _max_extent(core.get_aabb()) <= 0.92)
	_t.check("rogue fallback counterweight is 2-surface ArrayMesh bounded by radius",
		flyball is ArrayMesh and not _is_raw_greybox(flyball) and flyball.get_surface_count() == 2 and _max_extent(flyball.get_aabb()) <= 0.32)


func _check_reduced_motion_and_flash_guard() -> void:
	Projectile.reset_for_tests()
	FlashGuard.on = true
	MotionPrefs.reduced_motion = true
	var arena := Node3D.new()
	root.add_child(arena)
	var target := FakeTarget.new()
	arena.add_child(target)
	var terrain := FakeTerrain.new()
	var shot := Projectile.new()
	arena.add_child(shot)
	shot.setup(target, terrain, arena, func() -> bool: return true, Vector3(0.0, 2.0, 0.0), Vector3(12.0, 0.0, 0.0), 1.6)
	shot._physics_process(0.1)
	var shell := shot.find_child("MortarShell", true, false) as MeshInstance3D
	var band := shell.get_surface_override_material(1) as StandardMaterial3D
	_t.check("reduced_motion holds mortar shell spin at zero", shell.rotation.length() <= 0.0001)
	_t.check("FlashGuard caps mortar band emission spike", band != null and band.emission_energy_multiplier <= 1.05)
	arena.free()
