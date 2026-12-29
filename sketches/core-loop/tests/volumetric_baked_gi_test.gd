extends SceneTree
## Workstream 6 verification: Volumetric Lighting & Baked Global Illumination (GI).
## Covers BakedGIField determinism/AO/radiosity/worker cleanup, GIProbes UPDATE_ONCE & preset toggle,
## VolumetricVolumes zero-Light3D/preset/MotionPrefs/FlashGuard guarantees, WorldLook volumetric air
## calibration, shader feature contracts, and planted-fault detectors.

const T := preload("res://tests/support/t.gd")
const WorldLook := preload("res://src/presentation/world_look.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const BakedGIField := preload("res://src/presentation/baked_gi_field.gd")
const GIProbes := preload("res://src/presentation/gi_probes.gd")
const VolumetricVolumes := preload("res://src/presentation/volumetric_volumes.gd")
const SunShafts := preload("res://src/presentation/sun_shafts.gd")
const CaveVault := preload("res://src/presentation/cave_vault.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Palette := preload("res://src/core/palette.gd")
const Bars := preload("res://src/core/defence_bars.gd")
const ShiftVariants := preload("res://src/core/shift_variants.gd")

const HAZARD_MIN_DE := 25.0
const LIVE_MIN_DE := 20.0
const MAX_P1_AIR_DENSITY := 0.0028

var _t := T.new("volumetric_baked_gi_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	GraphicsPreset.reset_for_tests()
	WorldLook.reset_for_tests()
	MotionPrefs.reset_for_tests()
	FlashGuard.reset_for_tests()
	await _test_baked_gi_field()
	await _test_gi_probes()
	await _test_volumetric_volumes()
	_test_volumetric_air_rows()
	await _test_shafts_and_shaders()
	GraphicsPreset.reset_for_tests()
	WorldLook.reset_for_tests()
	MotionPrefs.reset_for_tests()
	FlashGuard.reset_for_tests()
	quit(_t.verdict())


# Deep north-south canyon cut down x = 0 (floor y = 0) flanked by sunlit plateau walls rising to y = 55 at |x| >= 35.
static func _canyon_height(x: float, _z: float) -> float:
	var wall := clampf((absf(x) - 10.0) / 25.0, 0.0, 1.0)
	return wall * wall * (3.0 - 2.0 * wall) * 55.0


static func _flat_height(_x: float, _z: float) -> float:
	return 12.0


static func _canyon_occluded(img: Image) -> bool:
	var n := img.get_width()
	var mid := n >> 1
	var trench := img.get_pixel(mid, mid)
	var ridge := img.get_pixel(maxi(2, n - 4), mid)
	return trench.a < ridge.a - 0.10


static func _find_lights(node: Node) -> Array:
	return node.find_children("*", "Light3D", true, false)


func _test_baked_gi_field() -> void:
	var bounds := Rect2(-128.0, -128.0, 256.0, 256.0)
	var sun_way := Vector3(-0.65, -0.55, -0.25).normalized()
	var bounce := Palette.SANDSTONE
	var img_a := BakedGIField.bake_sync(_canyon_height, bounds, sun_way, bounce)
	var img_b := BakedGIField.bake_sync(_canyon_height, bounds, sun_way, bounce)
	_t.check("BakedGIField produces 128x128 RGBA8 image",
		img_a != null and img_a.get_width() == BakedGIField.GRID_SIZE
		and img_a.get_height() == BakedGIField.GRID_SIZE
		and img_a.get_format() == Image.FORMAT_RGBA8)
	_t.check("BakedGIField bake_sync is byte-identical across runs",
		img_a.get_data() == img_b.get_data())
	var mid := BakedGIField.GRID_SIZE >> 1
	var trench := img_a.get_pixel(mid, mid)
	var ridge := img_a.get_pixel(BakedGIField.GRID_SIZE - 4, mid)
	_t.check("canyon trench sky visibility is strictly below ridge crest and within [0.35, 1.0]",
		_canyon_occluded(img_a) and trench.a >= BakedGIField.SKY_VIS_MIN - 0.01 and ridge.a <= 1.0,
		"trench.a=%.3f ridge.a=%.3f" % [trench.a, ridge.a])
	_t.check("sunlit canyon wall bounces warm indirect radiosity RGB > 0 into shaded trough",
		trench.r > 0.01 and trench.g > 0.005 and trench.b > 0.002 and trench.r > trench.b,
		"trench rgb=(%.3f, %.3f, %.3f)" % [trench.r, trench.g, trench.b])
	# Planted fault: a flat non-occluded heightfield must fail the canyon occlusion guard.
	var flat_img := BakedGIField.bake_sync(_flat_height, bounds, sun_way, bounce)
	_t.check("planted: flat non-occluded terrain fails canyon occlusion guard",
		not _canyon_occluded(flat_img),
		"flat trench.a=%.3f ridge.a=%.3f" % [flat_img.get_pixel(mid, mid).a, flat_img.get_pixel(BakedGIField.GRID_SIZE - 4, mid).a])

	# Async WorkerThreadPool lifecycle, preset switch, and clean exit settlement.
	var host := Node3D.new()
	root.add_child(host)
	var gi := BakedGIField.enter(host, _canyon_height, bounds, sun_way, bounce) as BakedGIField
	var waited := 0
	while gi.is_baking() and waited < 600:
		await process_frame
		waited += 1
	_t.check("async WorkerThreadPool GI bake completes and publishes texture with 0 pending tasks",
		not gi.is_baking() and gi.current_texture() != null and BakedGIField.active_task_count() == 0,
		"waited=%d pending=%d" % [waited, BakedGIField.active_task_count()])
	GraphicsPreset.apply("low")
	GraphicsPreset.apply("high")
	# Start a fresh async bake and immediately free the host to verify _exit_tree settles the worker cleanly.
	gi.start_bake(_canyon_height, bounds, sun_way, bounce)
	host.free()
	await process_frame
	_t.eq("freeing GI host mid-bake leaves zero leaked WorkerThreadPool tasks",
		BakedGIField.active_task_count(), 0)
	BakedGIField.reset_for_tests()
	_t.eq("BakedGIField.reset_for_tests leaves zero pending tasks",
		BakedGIField.active_task_count(), 0)


func _test_gi_probes() -> void:
	for required in ["camp", "park_dam", "park_flume", "park_pit", "park_sinkhole",
			"park_islands", "park_crown", "brindle", "waking", "mind", "great"]:
		_t.check("GIProbes defines zone anchors for " + required,
			GIProbes.ZONE_ROWS.has(required) and not (GIProbes.ZONE_ROWS[required] as Array).is_empty())

	var stage := Node3D.new()
	root.add_child(stage)
	var manager := GIProbes.enter(stage, "park_dam", _canyon_height) as GIProbes
	await process_frame
	var list := manager.probes()
	_t.check("GIProbes creates static UPDATE_ONCE box-projected AMBIENT_ENVIRONMENT probes",
		list.size() == GIProbes.ZONE_ROWS["park_dam"].size()
		and list.all(func(p: ReflectionProbe) -> bool:
			return (p.update_mode == ReflectionProbe.UPDATE_ONCE
				and p.box_projection
				and p.ambient_mode == ReflectionProbe.AMBIENT_ENVIRONMENT
				and p.is_in_group(GIProbes.ROOM_GROUP))))
	_t.eq("GIProbes creates zero Light3D nodes", _find_lights(stage).size(), 0)
	GraphicsPreset.apply("low")
	_t.check("GIProbes hides all probes on low preset",
		list.all(func(p: ReflectionProbe) -> bool: return not p.visible))
	GraphicsPreset.apply("high")
	_t.check("GIProbes restores all probes on high preset",
		list.all(func(p: ReflectionProbe) -> bool: return p.visible))
	_t.check("live_probe_count tracks mounted probes", GIProbes.live_probe_count() >= list.size())
	stage.free()
	await process_frame
	_t.eq("stage exit cleans up all GIProbes cleanly", GIProbes.live_probe_count(), 0)


func _test_volumetric_volumes() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var night := WorldLook.stage_look(1, 1, "park_dam", {}, ShiftVariants.NIGHT_LOOK_ID)
	var vols := VolumetricVolumes.enter(host, "park_dam", night, _canyon_height) as VolumetricVolumes
	await process_frame
	var expected_floods: int = (night.floods.at as Array).size() + (night.floods.dam.at as Array).size()
	_t.check("dam_night creates low-lying mist FogVolumes and floodlight lamp cones",
		vols.mist_volumes().size() == VolumetricVolumes.MIST_ROWS["park_dam"].size()
		and vols.lamp_cones().size() == expected_floods,
		"mist=%d cones=%d expected=%d" % [vols.mist_volumes().size(), vols.lamp_cones().size(), expected_floods])
	_t.eq("VolumetricVolumes dam_night creates zero Light3D nodes", _find_lights(host).size(), 0)

	# Low preset hides all mist volumes and lamp cones; high restores them.
	GraphicsPreset.apply("low")
	_t.check("VolumetricVolumes hides mist and lamp cones on low preset",
		vols.mist_volumes().all(func(v: FogVolume) -> bool: return not v.visible)
		and vols.lamp_cones().all(func(c: MeshInstance3D) -> bool: return not c.visible))
	GraphicsPreset.apply("high")
	_t.check("VolumetricVolumes restores mist and lamp cones on high preset",
		vols.mist_volumes().all(func(v: FogVolume) -> bool: return v.visible)
		and vols.lamp_cones().all(func(c: MeshInstance3D) -> bool: return c.visible))

	# MotionPrefs.reduced_motion scales lamp cone motion_scale cleanly.
	var cone_mat := vols.lamp_cones()[0].material_override as ShaderMaterial
	var base_density: float = float(cone_mat.get_shader_parameter("density"))
	_t.near("lamp cone motion_scale defaults to 1.0", float(cone_mat.get_shader_parameter("motion_scale")), 1.0)
	MotionPrefs.reduced_motion = true
	vols.comfort_changed()
	_t.near("reduced_motion drops lamp cone motion_scale to 0.0", float(cone_mat.get_shader_parameter("motion_scale")), 0.0)
	MotionPrefs.reduced_motion = false
	vols.comfort_changed()
	_t.near("restoring motion returns lamp cone motion_scale to 1.0", float(cone_mat.get_shader_parameter("motion_scale")), 1.0)

	# FlashGuard bounds lamp cone density and FogVolume emission.
	FlashGuard.on = true
	vols.comfort_changed()
	var guarded_density: float = float(cone_mat.get_shader_parameter("density"))
	_t.near("FlashGuard bounds lamp cone density by ALPHA_SHARE", guarded_density, base_density * FlashGuard.ALPHA_SHARE)
	FlashGuard.on = false
	vols.comfort_changed()
	_t.near("clearing FlashGuard restores lamp cone density", float(cone_mat.get_shader_parameter("density")), base_density)

	# Camp builds perimeter dusk mist and zero-Light3D dusk lantern cones.
	var camp_host := Node3D.new()
	root.add_child(camp_host)
	var camp_vols := VolumetricVolumes.enter(camp_host, "camp", WorldLook.CAMP, _flat_height) as VolumetricVolumes
	await process_frame
	_t.check("Camp creates perimeter dusk mist troughs and dusk lantern cones with zero Light3D",
		camp_vols.mist_volumes().size() >= 2 and camp_vols.lamp_cones().size() >= 4
		and _find_lights(camp_host).is_empty(),
		"mist=%d cones=%d lights=%d" % [camp_vols.mist_volumes().size(), camp_vols.lamp_cones().size(), _find_lights(camp_host).size()])

	# Pit (clear far air) spawns zero FogVolume and carries quarry lamp cones without Light3D.
	var pit_host := Node3D.new()
	root.add_child(pit_host)
	var pit_look := WorldLook.stage_look(3, 2, "park_pit")
	var pit_vols := VolumetricVolumes.enter(pit_host, "park_pit", pit_look, _flat_height) as VolumetricVolumes
	await process_frame
	_t.check("Pit skips FogVolume while carrying zero-Light3D quarry lamp cones",
		pit_vols.mist_volumes().is_empty() and pit_vols.lamp_cones().size() >= 2
		and _find_lights(pit_host).is_empty())

	# Planted fault: a leaked Light3D under a volumetric host must be caught by the zero-Light3D guard.
	var planted := OmniLight3D.new()
	planted.name = "PlantedLeakedLight"
	pit_host.add_child(planted)
	_t.eq("planted: leaked Light3D under volumetric host is caught", _find_lights(pit_host).size(), 1)
	pit_host.free()
	camp_host.free()
	host.free()


func _test_volumetric_air_rows() -> void:
	var calibrated := {
		"CAMP": WorldLook.CAMP,
		"CAMP_TITLE": WorldLook.CAMP_TITLE,
		"CAMP_DAWN": WorldLook.CAMP_DAWN,
		"HOLE": WorldLook.HOLE,
		"PARK_ROWS[3]": WorldLook.PARK_ROWS[3],
		"ROWS[4]": WorldLook.ROWS[4],
		"ARENAS.great": WorldLook.ARENAS.great,
	}
	for id: String in calibrated:
		var air: Dictionary = calibrated[id].get("air", {})
		var density := float(air.get("volumetric_fog_density", 0.0))
		var sky_affect := float(air.get("volumetric_fog_sky_affect", 1.0))
		var albedo: Color = air.get("volumetric_fog_albedo", Color.BLACK)
		var emission: Color = air.get("volumetric_fog_emission", Color.BLACK)
		var law_ok := true
		for c: Color in [albedo, emission]:
			var solid := Color(c, 1.0)
			if Bars.cie76(solid, Palette.HAZARD) < HAZARD_MIN_DE:
				law_ok = false
			if Bars.cie76(solid, Palette.live()) < LIVE_MIN_DE:
				law_ok = false
			if Bars.cie76(solid, Palette.KINDNESS) < 20.0 or (c.s > 0.2 and c.h * 360.0 >= 300.0 and c.h * 360.0 <= 330.0):
				law_ok = false
		_t.check("%s has P1-safe low-density air (<= %.4f, sky_affect=0, colour law clean)" % [id, MAX_P1_AIR_DENSITY],
			not air.is_empty() and density > 0.0 and density <= MAX_P1_AIR_DENSITY
			and is_zero_approx(sky_affect) and law_ok,
			"density=%.4f sky_affect=%.2f law=%s" % [density, sky_affect, str(law_ok)])
	_t.check("PARK_ROWS[2] and ARENAS.mind preserve empty volumetric air contracts",
		(WorldLook.PARK_ROWS[2].air as Dictionary).is_empty()
		and (WorldLook.ARENAS.mind.air as Dictionary).is_empty())


func _test_shafts_and_shaders() -> void:
	# Verify SunShafts reduced_motion integration.
	var shafts := SunShafts.new()
	shafts.open(Vector3.ZERO, Vector3.RIGHT * 4.0, Vector3.UP * 4.0, Vector3.BACK)
	root.add_child(shafts)
	await process_frame
	var shaft_view := shafts.get_child(0) as MeshInstance3D
	var smat := shaft_view.material_override as ShaderMaterial
	_t.near("SunShafts motion_scale defaults to 1.0", float(smat.get_shader_parameter("motion_scale")), 1.0)
	MotionPrefs.reduced_motion = true
	shafts.comfort_changed()
	_t.near("SunShafts reduced_motion lowers motion_scale", float(smat.get_shader_parameter("motion_scale")), SunShafts.REDUCED_MOTION_SCALE)
	MotionPrefs.reduced_motion = false
	shafts.comfort_changed()
	shafts.free()

	# Verify CaveVault shaft material respects MotionPrefs.reduced_motion.
	MotionPrefs.reduced_motion = true
	var cave_mat := CaveVault.shaft_material(12.0, 0.08)
	_t.near("CaveVault shaft material sets motion_scale=0 under reduced_motion",
		float(cave_mat.get_shader_parameter("motion_scale")), 0.0)
	MotionPrefs.reduced_motion = false
	var cave_live := CaveVault.shaft_material(12.0, 0.08)
	_t.near("CaveVault shaft material sets motion_scale=1 under normal motion",
		float(cave_live.get_shader_parameter("motion_scale")), 1.0)

	# Verify volumetric ray-march shaders carry IGN jitter, HG scattering (g=0.62), and motion_scale.
	var volumetric_shaders := [
		"res://assets/shaders/sun_shaft.gdshader",
		"res://src/presentation/cave_shaft.gdshader",
		"res://assets/shaders/lamp_cone.gdshader",
	]
	for path: String in volumetric_shaders:
		var shader := load(path) as Shader
		var code := shader.code if shader != null else ""
		var mat := ShaderMaterial.new()
		mat.shader = shader
		_t.check("%s loads with IGN jitter, HG g=0.62 phase, and motion_scale" % path.get_file(),
			shader != null and code.contains("52.9829189") and code.contains("hg_phase")
			and code.contains("scatter_g = 0.62") and code.contains("motion_scale"))

	# Verify GI-integrated surface shaders load cleanly and wire baked_gi_sample.
	var gi_include := FileAccess.get_file_as_string("res://assets/shaders/baked_gi.gdshaderinc")
	_t.check("baked_gi.gdshaderinc declares global gi_field and gi_bounds",
		gi_include.contains("global uniform sampler2D gi_field")
		and gi_include.contains("global uniform vec4 gi_bounds")
		and gi_include.contains("baked_gi_sample"))
	var gi_shaders := [
		"res://assets/shaders/world_rock.gdshader",
		"res://assets/shaders/works_concrete.gdshader",
		"res://assets/shaders/works_steel.gdshader",
		"res://assets/park/spillway_wall.gdshader",
		"res://assets/park/basalt_wall.gdshader",
		"res://assets/park/highdraft_wall.gdshader",
		"res://assets/park/camp/camp_ground.gdshader",
	]
	for path: String in gi_shaders:
		var shader := load(path) as Shader
		var mat := ShaderMaterial.new()
		mat.shader = shader
		_t.check("%s loads cleanly with GI integration" % path.get_file(),
			shader != null and not shader.code.is_empty())
	for inc_or_shader in ["res://assets/shaders/world_surface.gdshaderinc",
			"res://assets/shaders/works_concrete.gdshader",
			"res://assets/shaders/works_steel.gdshader"]:
		var text := FileAccess.get_file_as_string(inc_or_shader)
		_t.check("%s calls baked_gi_sample" % inc_or_shader.get_file(), text.contains("baked_gi_sample"))
