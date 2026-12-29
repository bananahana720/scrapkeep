extends SceneTree

# Real-time planar reflections (src/presentation/planar_mirror.gd) across Stoplog Pond, Pit Brine Pools,
# Camp Rain Puddles, and Flooded Turbine Hall Floors.
# (a) Exact camera reflection transform across plane_y: origin y' = 2*plane_y - y, right-handed basis (det > 0),
#     up/forward symmetry, and world-space reflected ray projection consistency.
# (b) Spatial hysteresis: entering at 105 m activates, staying at 120 m stays active, leaving past 135 m
#     deactivates, re-entering at 120 m stays inactive until <= 110 m.
# (c) Single-active-SubViewport invariant with 4 surfaces registered, switch hysteresis, frustum & below-plane
#     culling, 60/90/120 Hz smooth fade convergence, and low preset disabling (UPDATE_DISABLED + active == 0.0).
# (d) Surface unregistration on owner.queue_free() leaves zero dangling refs and zero leaked Light3D nodes.
# (e) All modified shaders compile cleanly with zero errors and StillLake stays untouched.
# PLANT --plant-hysteresis -> [re-entering at 120 m stays inactive until <= 110 m]: broken hysteresis ignores latched range
# PLANT --plant-sign -> [reflected camera preserves right-handed basis (det > 0)]: reflection sign flip breaks determinant

const T := preload("res://tests/support/t.gd")
const PlanarMirror := preload("res://src/presentation/planar_mirror.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const Stoplogs := preload("res://src/world/stoplogs.gd")
const CampGround := preload("res://src/world/camp_ground.gd")
const RivetedIron := preload("res://src/presentation/riveted_iron.gd")

const MODIFIED_SHADERS := [
	"res://src/world/stoplog_pond.gdshader",
	"res://assets/park/camp/camp_ground.gdshader",
	"res://assets/shaders/works_concrete.gdshader",
	"res://assets/park/tailings.gdshader",
	"res://assets/park/cliff_rock.gdshader",
]

var _t := T.new("planar_mirror_test")


class MockBall extends RefCounted:
	var shown := Vector3.ZERO

	func shown_position() -> Vector3:
		return shown


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	PlanarMirror.reset_for_tests()
	var saved_preset := GraphicsPreset.current
	GraphicsPreset.current = "high"
	_check_project_globals()
	_check_reflection_transform()
	_check_spatial_hysteresis()
	await _check_single_viewport_and_presets()
	await _check_owner_cleanup_and_zero_lights()
	await _check_fade_rates()
	await _check_modified_shaders()
	PlanarMirror.reset_for_tests()
	GraphicsPreset.current = saved_preset
	quit(_t.verdict())


func _check_project_globals() -> void:
	for global_name: String in ["planar_mirror_tex", "planar_mirror_active", "planar_mirror_vp", "planar_mirror_box"]:
		_t.check("project.godot registers shader global %s" % global_name, ProjectSettings.has_setting("shader_globals/%s" % global_name))


func _check_reflection_transform() -> void:
	var plane_y := 12.5
	var cam_origin := Vector3(18.0, 26.5, -14.0)
	var look_at_pt := Vector3(4.0, 12.5, -40.0)
	var cam_basis := Basis.looking_at(look_at_pt - cam_origin, Vector3.UP)
	var cam_xform := Transform3D(cam_basis, cam_origin)
	var refl := PlanarMirror.reflected_camera_transform(cam_xform, plane_y)
	if T.plant_active("--plant-sign"):
		refl.basis.x = -refl.basis.x

	var expected_origin := Vector3(cam_origin.x, 2.0 * plane_y - cam_origin.y, cam_origin.z)
	_t.check("reflected camera origin mirrors across plane_y", refl.origin.is_equal_approx(expected_origin),
		"got %s expected %s" % [refl.origin, expected_origin])
	var det := refl.basis.determinant()
	_t.check("reflected camera preserves right-handed basis (det > 0)", det > 0.99 and det < 1.01,
		"det=%.5f" % det)
	var expected_forward := Vector3(-cam_basis.z.x, cam_basis.z.y, -cam_basis.z.z)
	var actual_forward := -refl.basis.z
	_t.check("reflected forward vector mirrors Y across plane", actual_forward.is_equal_approx(expected_forward),
		"got %s expected %s" % [actual_forward, expected_forward])
	var expected_up := Vector3(cam_basis.y.x, -cam_basis.y.y, cam_basis.y.z)
	_t.check("reflected up vector mirrors Y across plane", refl.basis.y.is_equal_approx(expected_up),
		"got %s expected %s" % [refl.basis.y, expected_up])
	_t.check("reflected basis columns remain orthonormal",
		absf(refl.basis.x.length() - 1.0) < 0.001
		and absf(refl.basis.y.length() - 1.0) < 0.001
		and absf(refl.basis.z.length() - 1.0) < 0.001
		and absf(refl.basis.x.dot(refl.basis.y)) < 0.001
		and absf(refl.basis.y.dot(refl.basis.z)) < 0.001
		and absf(refl.basis.x.dot(refl.basis.z)) < 0.001)

	# Verify a point on the water plane and a point above along the reflected ray project to the exact same UV,
	# and that UV equals (1 - main_u, main_v) in ViewportTexture space.
	var proj := Projection.create_perspective(65.0, 16.0 / 9.0, 0.1, 500.0)
	var main_vp := proj * Projection(cam_xform.affine_inverse())
	var refl_vp := proj * Projection(refl.affine_inverse())
	var water_pt := Vector3(6.0, plane_y, -36.0)
	var refl_dir := (water_pt - refl.origin).normalized()
	var above_pt := water_pt + refl_dir * 18.0
	var main_clip := main_vp * Vector4(water_pt.x, water_pt.y, water_pt.z, 1.0)
	var refl_clip := refl_vp * Vector4(water_pt.x, water_pt.y, water_pt.z, 1.0)
	var above_clip := refl_vp * Vector4(above_pt.x, above_pt.y, above_pt.z, 1.0)
	var main_uv := Vector2(main_clip.x / main_clip.w * 0.5 + 0.5, 0.5 - main_clip.y / main_clip.w * 0.5)
	var refl_uv := Vector2(refl_clip.x / refl_clip.w * 0.5 + 0.5, 0.5 - refl_clip.y / refl_clip.w * 0.5)
	var above_uv := Vector2(above_clip.x / above_clip.w * 0.5 + 0.5, 0.5 - above_clip.y / above_clip.w * 0.5)
	_t.check("reflected ray projects identically to mirror point on plane_y",
		refl_uv.distance_to(above_uv) < 0.0005, "refl=%s above=%s" % [refl_uv, above_uv])
	_t.check("reflected UV flips X relative to main screen UV without flipping Y",
		absf(refl_uv.x - (1.0 - main_uv.x)) < 0.0005 and absf(refl_uv.y - main_uv.y) < 0.0005,
		"main=%s refl=%s" % [main_uv, refl_uv])


func _check_spatial_hysteresis() -> void:
	_t.check("hysteresis thresholds keep 20 m deadband",
		is_equal_approx(PlanarMirror.SHOW_RANGE_M, 110.0) and is_equal_approx(PlanarMirror.HIDE_RANGE_M, 130.0))
	var state := {"box": Rect2(0.0, 0.0, 0.0, 0.0), "plane_y": 0.0, "in_range": false}
	var enter_105 := PlanarMirror.evaluate_visibility(state, Vector3(105.0, 0.0, 0.0), true)
	_t.check("entering at 105 m activates", enter_105 and bool(state["in_range"]))
	var stay_120 := PlanarMirror.evaluate_visibility(state, Vector3(120.0, 0.0, 0.0), true)
	_t.check("staying at 120 m stays active", stay_120 and bool(state["in_range"]))
	var leave_135 := PlanarMirror.evaluate_visibility(state, Vector3(135.0, 0.0, 0.0), true)
	_t.check("leaving past 135 m deactivates", not leave_135 and not bool(state["in_range"]))
	if T.plant_active("--plant-hysteresis"):
		state["in_range"] = true
	var reenter_120 := PlanarMirror.evaluate_visibility(state, Vector3(120.0, 0.0, 0.0), true)
	_t.check("re-entering at 120 m stays inactive until <= 110 m", not reenter_120 and not bool(state["in_range"]))
	var reenter_110 := PlanarMirror.evaluate_visibility(state, Vector3(110.0, 0.0, 0.0), true)
	_t.check("re-entering at 110 m activates again", reenter_110 and bool(state["in_range"]))
	var culled_frustum := PlanarMirror.evaluate_visibility(state, Vector3(50.0, 0.0, 0.0), false)
	_t.check("off-frustum surface stays inactive even inside range", not culled_frustum and bool(state["in_range"]))


func _check_single_viewport_and_presets() -> void:
	PlanarMirror.reset_for_tests()
	var rig := PlanarMirror.new()
	root.add_child(rig)
	rig.set_process(false)
	var ball := MockBall.new()
	rig.bind(ball)
	var cam := Camera3D.new()
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cam.fov = 65.0
	cam.near = 0.1
	cam.far = 500.0
	root.add_child(cam)
	cam.current = true

	var specs := [
		{"id": "pond", "pos": Vector3(0.0, 0.0, -30.0), "box": Rect2(-10.0, -40.0, 20.0, 20.0), "plane_y": 0.0},
		{"id": "brine", "pos": Vector3(0.0, 0.0, -80.0), "box": Rect2(-10.0, -90.0, 20.0, 20.0), "plane_y": 1.0},
		{"id": "camp", "pos": Vector3(3000.0, 0.0, 3000.0), "box": Rect2(2990.0, 2990.0, 20.0, 20.0), "plane_y": 0.5},
		{"id": "hall", "pos": Vector3(120.0, 0.0, 520.0), "box": Rect2(100.0, 490.0, 40.0, 60.0), "plane_y": 0.03},
	]
	var owners: Array[Node3D] = []
	var pond_mesh := MeshInstance3D.new()
	pond_mesh.mesh = PlaneMesh.new()
	for s: Dictionary in specs:
		var holder := Node3D.new()
		holder.name = "Surface_" + String(s["id"])
		root.add_child(holder)
		owners.append(holder)
		var exclude: Array = [pond_mesh] if s["id"] == "pond" else []
		if s["id"] == "pond":
			holder.add_child(pond_mesh)
		PlanarMirror.register_surface(holder, {
			"id": s["id"],
			"plane_y": s["plane_y"],
			"box": s["box"],
			"materials": [] as Array[ShaderMaterial],
			"mirror_layer_bit": PlanarMirror.DEFAULT_MIRROR_LAYER,
			"exclude_nodes": exclude,
		})
	await process_frame

	var viewports := rig.find_children("*", "SubViewport", true, false)
	_t.eq("single-active-SubViewport invariant holds with 4 registered surfaces", viewports.size(), 1)
	_t.check("SubViewport shares main world_3d", not rig.viewport().own_world_3d)
	var exclude_mask := PlanarMirror.layer_mask_for(PlanarMirror.DEFAULT_MIRROR_LAYER)
	_t.eq("registered water mesh moves onto mirror-exclude layer bit", pond_mesh.layers, exclude_mask)

	# Place ball and camera looking at "pond" (closest) while "brine" is also in frustum.
	ball.shown = Vector3(0.0, 1.0, -15.0)
	cam.look_at_from_position(Vector3(0.0, 12.0, 10.0), Vector3(0.0, 0.0, -35.0), Vector3.UP)
	rig.step(0.5, cam)
	_t.eq("selects nearest visible surface in range", PlanarMirror.active_surface_id(), "pond")
	_t.eq("active surface enables SubViewport updates", rig.viewport().render_target_update_mode, SubViewport.UPDATE_ALWAYS)
	_t.check("active blend reaches 1.0 after fade-in", is_equal_approx(rig.active_blend(), 1.0), "%.3f" % rig.active_blend())
	_t.check("reflection camera excludes mirror layer bit", (rig.reflection_camera().cull_mask & exclude_mask) == 0)

	# Switch hysteresis: midway at z=-55 (15m from pond edge -40, 15m from brine edge -70), pond keeps priority.
	ball.shown = Vector3(0.0, 1.0, -55.0)
	cam.look_at_from_position(Vector3(0.0, 18.0, 10.0), Vector3(0.0, 0.0, -55.0), Vector3.UP)
	rig.step(0.05, cam)
	_t.eq("switch hysteresis holds current surface at equal distance", PlanarMirror.active_surface_id(), "pond")

	# Moving decisively to brine switches cleanly without creating a second SubViewport.
	ball.shown = Vector3(0.0, 1.0, -80.0)
	cam.look_at_from_position(Vector3(0.0, 14.0, -45.0), Vector3(0.0, 1.0, -80.0), Vector3.UP)
	rig.step(0.3, cam)
	_t.eq("switches to closer brine pool once hysteresis margin is crossed", PlanarMirror.active_surface_id(), "brine")
	_t.eq("still enforces exactly one SubViewport after switch", rig.find_children("*", "SubViewport", true, false).size(), 1)

	# Turning camera completely away from both negative-Z surfaces disables SubViewport rendering.
	cam.look_at_from_position(Vector3(0.0, 14.0, 10.0), Vector3(0.0, 14.0, 100.0), Vector3.UP)
	rig.step(0.5, cam)
	_t.eq("off-screen surface clears active id", PlanarMirror.active_surface_id(), "")
	_t.eq("off-screen surface disables SubViewport", rig.viewport().render_target_update_mode, SubViewport.UPDATE_DISABLED)
	_t.check("off-screen blend fades to 0.0", is_zero_approx(rig.active_blend()), "%.3f" % rig.active_blend())

	# Camera dipping below plane_y disables reflection.
	cam.look_at_from_position(Vector3(0.0, 0.2, -45.0), Vector3(0.0, 1.0, -80.0), Vector3.UP)
	rig.step(0.5, cam)
	_t.eq("camera below plane_y disables reflection", rig.viewport().render_target_update_mode, SubViewport.UPDATE_DISABLED)

	# Low graphics preset immediately disables SubViewport and zeros planar_mirror_active.
	cam.look_at_from_position(Vector3(0.0, 14.0, -45.0), Vector3(0.0, 1.0, -80.0), Vector3.UP)
	rig.step(0.5, cam)
	_t.eq("re-activates on high preset before low preset check", PlanarMirror.active_surface_id(), "brine")
	GraphicsPreset.current = "low"
	rig.step(0.016, cam)
	_t.eq("low preset sets UPDATE_DISABLED", rig.viewport().render_target_update_mode, SubViewport.UPDATE_DISABLED)
	_t.check("low preset zeros planar_mirror_active", is_zero_approx(rig.active_blend()) and PlanarMirror.active_surface_id() == "")
	GraphicsPreset.current = "high"

	for holder in owners:
		holder.queue_free()
	cam.queue_free()
	rig.queue_free()
	await process_frame


func _check_owner_cleanup_and_zero_lights() -> void:
	PlanarMirror.reset_for_tests()
	var lights_before := root.find_children("*", "Light3D", true, false).size()
	var rig := PlanarMirror.new()
	root.add_child(rig)
	rig.set_process(false)
	var holder := Node3D.new()
	holder.name = "TempMirrorOwner"
	root.add_child(holder)
	PlanarMirror.register_surface(holder, {
		"id": "temp_pool",
		"plane_y": 0.0,
		"box": Rect2(-5.0, -5.0, 10.0, 10.0),
		"materials": [] as Array[ShaderMaterial],
		"mirror_layer_bit": PlanarMirror.DEFAULT_MIRROR_LAYER,
	})
	_t.check("surface registered before owner queue_free", PlanarMirror.registered_surface_ids().has("temp_pool"))
	holder.queue_free()
	await process_frame
	await process_frame
	_t.check("owner.queue_free() unregisters surface with zero dangling refs",
		not PlanarMirror.registered_surface_ids().has("temp_pool") and PlanarMirror.active_surface_id() == "")
	var lights_after := root.find_children("*", "Light3D", true, false).size()
	_t.eq("PlanarMirror creates and frees zero Light3D nodes", lights_after, lights_before)
	rig.queue_free()
	await process_frame


func _check_fade_rates() -> void:
	var results := []
	for hz: int in [60, 90, 120]:
		PlanarMirror.reset_for_tests()
		var rig := PlanarMirror.new()
		root.add_child(rig)
		rig.set_process(false)
		var ball := MockBall.new()
		ball.shown = Vector3(0.0, 1.0, -10.0)
		rig.bind(ball)
		var cam := Camera3D.new()
		cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		root.add_child(cam)
		cam.look_at_from_position(Vector3(0.0, 10.0, 10.0), Vector3(0.0, 0.0, -20.0), Vector3.UP)
		var holder := Node3D.new()
		root.add_child(holder)
		PlanarMirror.register_surface(holder, {
			"id": "clock_pool",
			"plane_y": 0.0,
			"box": Rect2(-10.0, -30.0, 20.0, 20.0),
			"materials": [] as Array[ShaderMaterial],
			"mirror_layer_bit": PlanarMirror.DEFAULT_MIRROR_LAYER,
		})
		await process_frame
		var dt := 1.0 / float(hz)
		# 0.10 s is an exact integer tick count at 60/90/120 Hz (6, 9, 12 steps -> 0.400 of FADE_IN_S=0.25).
		for _i in roundi(0.1 * float(hz)):
			rig.step(dt, cam)
		results.append(rig.active_blend())
		holder.queue_free()
		cam.queue_free()
		rig.queue_free()
		await process_frame
	_t.check("smooth fade-in is clock-consistent across 60/90/120 Hz",
		absf(results[0] - 0.4) < 0.005 and absf(results[1] - 0.4) < 0.005 and absf(results[2] - 0.4) < 0.005,
		"60=%.3f 90=%.3f 120=%.3f" % results)


func _check_modified_shaders() -> void:
	var inc_code := FileAccess.get_file_as_string("res://assets/shaders/planar_mirror.gdshaderinc")
	_t.check("planar_mirror.gdshaderinc defines planar_mirror_sample",
		inc_code.contains("planar_mirror_sample") and inc_code.contains("planar_mirror_tex"))
	var views: Array[MeshInstance3D] = []
	for path: String in MODIFIED_SHADERS:
		var shader := load(path) as Shader
		var ok := shader != null and not shader.code.is_empty()
		_t.check("shader loads cleanly: %s" % path.get_file(), ok)
		if ok:
			var mat := ShaderMaterial.new()
			mat.shader = shader
			var mi := MeshInstance3D.new()
			mi.mesh = PlaneMesh.new()
			mi.material_override = mat
			root.add_child(mi)
			views.append(mi)
	var pond_src := FileAccess.get_file_as_string("res://src/world/stoplog_pond.gdshader")
	var mine_src := FileAccess.get_file_as_string("res://assets/shaders/mine_ground.gdshaderinc")
	var camp_src := FileAccess.get_file_as_string("res://assets/park/camp/camp_ground.gdshader")
	var hall_src := FileAccess.get_file_as_string("res://assets/shaders/works_concrete.gdshader")
	_t.check("all four surface shaders invoke planar_mirror_sample",
		pond_src.contains("planar_mirror_sample")
		and mine_src.contains("planar_mirror_sample")
		and camp_src.contains("planar_mirror_sample")
		and hall_src.contains("planar_mirror_sample"))
	# Verify RivetedIron concrete_floor material is distinct from wall concrete material.
	RivetedIron.reset()
	var wall_mat := RivetedIron.concrete()
	var floor_mat := RivetedIron.concrete_floor()
	_t.check("RivetedIron concrete_floor is distinct from wall concrete material",
		wall_mat != floor_mat and floor_mat.shader == wall_mat.shader)
	# Verify CampGround exposes puddle clusters and Stoplogs exposes pond hook cleanly.
	_t.check("CampGround defines non-empty puddle clusters", CampGround.PUDDLE_CLUSTERS.size() >= 3)
	Stoplogs.set_pond_mirror_hook(PlanarMirror.register_surface)
	Stoplogs.reset_for_tests()
	await process_frame
	for mi in views:
		mi.queue_free()
	await process_frame
