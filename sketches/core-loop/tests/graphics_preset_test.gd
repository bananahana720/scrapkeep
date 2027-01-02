extends SceneTree
# guards: src/presentation/graphics_preset.gd _apply_world
# guards: src/presentation/world_look.gd lights
# 2026-10-09 re-pin (VX-LIGHT): presets keep only quality knobs; the sun, ambient and fog numbers
# moved to world_look.gd ROWS (the shipped Spillway row is the old high's numbers), and high took
# target's renderer rows (4096 atlas, SSAO radius 0.55), measured by apply("high") below.
const Preset := preload("res://src/presentation/graphics_preset.gd")
const WorldLook := preload("res://src/presentation/world_look.gd")
const T := preload("res://tests/support/t.gd")
var _t := T.new("graphics_preset_test")
func check(ok: bool, what: String) -> void:
	_t.check(what, ok)
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var env := Environment.new()
	var sun := DirectionalLight3D.new()
	root.add_child(sun)
	var mesh := MeshInstance3D.new()
	root.add_child(mesh)
	Preset.bind(env, sun, root)
	Preset.register_scenery(mesh)
	check(Preset.apply("low") and not env.ssao_enabled and not env.glow_enabled, "low disables screen effects")
	check(sun.directional_shadow_max_distance == 95.0 and mesh.visibility_range_end == 520.0, "low shadow and scenery distances share preset")
	check(root.msaa_3d == Viewport.MSAA_2X, "low retains 1080p with 2x MSAA")
	check(Preset.relief_of(root).w == 0.0, "low draws no depth in walls")
	check(Preset.apply("high") and env.ssao_enabled and env.glow_enabled, "high restores effects")
	check(mesh.visibility_range_end == 780.0 and sun.directional_shadow_max_distance == 180.0, "high restores distances")
	check(is_equal_approx(env.ssao_radius, 0.55) and is_equal_approx(env.ssao_intensity, 1.25), "high takes the target SSAO tuning")
	check(sun.light_color == WorldLook.ROWS[1].sun_color and is_equal_approx(env.ambient_light_energy, WorldLook.ROWS[1].energy), "high reads the Spillway look row")
	var relief := Preset.relief_of(root)
	check(relief.w > 0.0 and Vector3(relief.x, relief.y, relief.z).is_equal_approx(sun.global_basis.z), "high draws depth in walls, lit from where the sun stands")
	var screen := SubViewport.new()
	var steps: Array[Vector2] = []
	for drawn: Vector3 in [Vector3(1920, 1080, 1), Vector3(2560, 1440, 1), Vector3(3840, 2160, 1), Vector3(3840, 2160, 0.5)]:
		screen.size = Vector2i(int(drawn.x), int(drawn.y))
		screen.scaling_3d_scale = drawn.z
		steps.append(Preset.relief_steps(screen))
	screen.free()
	check(steps == [Vector2(12, 3), Vector2(12, 3), Vector2(5, 1), Vector2(12, 3)], "fewer steps into a wall only where 2160 lines are drawn: %s" % [steps])
	for key in ["ambient", "sun", "fog", "sun_rotation", "fill"]:
		check(not Preset.PRESETS.high.has(key) and not Preset.PRESETS.low.has(key), "presets hold no look number " + key)
	check(not Preset.apply("unknown") and Preset.current == "high", "unknown preset preserves current configuration")
	var fading := MeshInstance3D.new()
	root.add_child(fading)
	fading.visibility_range_end = 40.0
	fading.visibility_range_end_margin = 4.0
	fading.set_meta("recipe_fade", true)
	Preset.register_scenery(fading)
	check(fading.visibility_range_end == 40.0 and fading.visibility_range_end_margin == 4.0, "a recipe fade view keeps its range through register_scenery")
	check(Preset.apply("low") and fading.visibility_range_end == 40.0 and mesh.visibility_range_end == 520.0, "a recipe fade view keeps its range through a preset change, a plain view takes the preset")
	Preset.apply("high")
	fading.free()
	mesh.free()
	sun.free()
	check(Preset.apply("low"), "switch after scene disposal drops dead bindings")
	_target_checks()
	quit(_t.verdict())


func _target_checks() -> void:
	var env := Environment.new()
	env.sky = Sky.new()
	var sky_material := PanoramaSkyMaterial.new()
	env.sky.sky_material = sky_material
	var sun := DirectionalLight3D.new()
	root.add_child(sun)
	var mesh := MeshInstance3D.new()
	root.add_child(mesh)
	Preset.bind(env, sun, root)
	Preset.register_scenery(mesh)
	var spec: Dictionary = Preset.PRESETS.target
	check(Preset.apply("target") and not env.sdfgi_enabled and not env.ssil_enabled and not env.volumetric_fog_enabled, "target removes global veil and unqualified GI")
	check(sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS and is_equal_approx(sun.light_angular_distance, 0.0), "target restores high shadow filtering")
	check(WorldLook.ROWS[1].sun_rotation == Vector3(-36, -55, 0) and sun.rotation_degrees.is_equal_approx(Vector3(-36, -55, 0)), "target pins the play-shadow sun elevation and direction")
	check(sun.directional_shadow_max_distance == 180.0 and is_equal_approx(sun.shadow_normal_bias, 0.30) and is_equal_approx(sun.directional_shadow_split_1, 0.18), "target pins proven shadow reach, bias and split")
	var spillway: Dictionary = WorldLook.ROWS[1]
	check(is_equal_approx(env.fog_density, spillway.fog.density) and env.fog_aerial_perspective == 0.0 and not env.volumetric_fog_enabled, "target has high fog without the middle-distance veil")
	check(is_equal_approx(env.tonemap_exposure, spillway.exposure) and env.tonemap_agx_contrast == 1.25 and is_equal_approx(env.adjustment_saturation, spillway.saturation) and sun.light_color == spillway.sun_color, "target pins high contrast, exposure and colour")
	check(root.msaa_3d == Viewport.MSAA_4X and mesh.visibility_range_end == 780.0, "target keeps high geometry reach and MSAA")
	for key in spec.environment:
		var actual = env.get(key)
		var expected = spec.environment[key]
		check(is_equal_approx(actual, expected) if expected is float else actual == expected, "target Environment." + key)
	for key in spec.sun_properties:
		var actual = sun.get(key)
		var expected = spec.sun_properties[key]
		check(is_equal_approx(actual, expected) if expected is float else actual == expected, "target sun." + key)
	check(env.sky.sky_material == sky_material, "target retains authored sky material")
	for key in spec.sky_properties:
		check(env.sky.get(key) == spec.sky_properties[key], "target Sky." + key)
	for key in ["sdfgi", "ssil", "volumetric_fog"]:
		var modified: Dictionary = spec.duplicate(true)
		modified[key] = not spec[key]
		var world := {"environment": env, "sun": weakref(sun), "viewport": weakref(root)}
		Preset._apply_target(world, modified, env, sun)
		check(env.sdfgi_enabled == modified.sdfgi and env.ssil_enabled == modified.ssil and env.volumetric_fog_enabled == modified.volumetric_fog, "target independently switches " + key)
		Preset._restore_target(world)
	check(Preset.apply("target") and not env.sdfgi_enabled, "target reapplication preserves its effects")
	check(Preset.apply("high") and not env.sdfgi_enabled and not env.ssil_enabled and not env.volumetric_fog_enabled, "leaving target disables its effects")
	check(is_equal_approx(sun.light_angular_distance, 0.0) and sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, "leaving target restores established shadows")
	var defaults := Environment.new()
	check(env.volumetric_fog_density == defaults.volumetric_fog_density and env.ssil_radius == defaults.ssil_radius, "leaving target restores properties high never touched")
	check(Preset.apply("target") and Preset.apply("low") and not env.sdfgi_enabled and root.msaa_3d == Viewport.MSAA_2X, "target to low restores low effects and MSAA")
	var look := WorldLook.stage_look(1, 1, "park_dam")
	var sun_row: Dictionary = WorldLook.lights(look, sun)[0].values
	check(not sun_row.has("shadow_normal_bias"), "a stage look leaves the sun's shadow bias to the preset")
	var stage := Node3D.new()
	root.add_child(stage)
	Preset.enter_world(stage, env, look)
	check(sun.light_color == look.sun_color and is_equal_approx(sun.shadow_normal_bias, 0.30), "the sun keeps the preset's shadow bias under a stage look")
	Preset.clear_lighting(env, "world")
	stage.free()
	mesh.free()
	sun.free()
