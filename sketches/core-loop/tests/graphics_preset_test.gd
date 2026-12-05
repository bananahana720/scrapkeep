extends SceneTree
const Preset := preload("res://src/presentation/graphics_preset.gd")
const WorldLook := preload("res://src/presentation/world_look.gd")
const T := preload("res://tests/support/t.gd")
var _t := T.new("graphics_preset_test")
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
	_t.check("low disables screen effects", Preset.apply("low") and not env.ssao_enabled and not env.glow_enabled)
	_t.check("low shadow and scenery distances share preset", sun.directional_shadow_max_distance == 95.0 and mesh.visibility_range_end == 520.0)
	_t.check("low retains 1080p with 2x MSAA", root.msaa_3d == Viewport.MSAA_2X)
	_t.check("high restores effects", Preset.apply("high") and env.ssao_enabled and env.glow_enabled)
	_t.check("high restores distances", mesh.visibility_range_end == 780.0 and sun.directional_shadow_max_distance == 180.0)
	_t.check("high takes the target SSAO tuning", is_equal_approx(env.ssao_radius, 0.55) and is_equal_approx(env.ssao_intensity, 1.25))
	_t.check("high reads the Spillway look row", sun.light_color == WorldLook.ROWS[1].sun_color and is_equal_approx(env.ambient_light_energy, WorldLook.ROWS[1].energy))
	for key in ["ambient", "sun", "fog", "sun_rotation", "fill"]:
		_t.check("presets hold no look number " + key, not Preset.PRESETS.high.has(key) and not Preset.PRESETS.low.has(key))
	_t.check("unknown preset preserves current configuration", not Preset.apply("unknown") and Preset.current == "high")
	var fading := MeshInstance3D.new()
	root.add_child(fading)
	fading.visibility_range_end = 40.0
	fading.visibility_range_end_margin = 4.0
	fading.set_meta("recipe_fade", true)
	Preset.register_scenery(fading)
	_t.check("a recipe fade view keeps its range through register_scenery", fading.visibility_range_end == 40.0 and fading.visibility_range_end_margin == 4.0)
	_t.check("a recipe fade view keeps its range through a preset change, a plain view takes the preset", Preset.apply("low") and fading.visibility_range_end == 40.0 and mesh.visibility_range_end == 520.0)
	Preset.apply("high")
	fading.free()
	mesh.free()
	sun.free()
	_t.check("switch after scene disposal drops dead bindings", Preset.apply("low"))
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
	_t.check("target removes global veil and unqualified GI", Preset.apply("target") and not env.sdfgi_enabled and not env.ssil_enabled and not env.volumetric_fog_enabled)
	_t.check("target restores high shadow filtering", sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS and is_equal_approx(sun.light_angular_distance, 0.0))
	_t.check("target pins the play-shadow sun elevation and direction", WorldLook.ROWS[1].sun_rotation == Vector3(-36, -55, 0) and sun.rotation_degrees.is_equal_approx(Vector3(-36, -55, 0)))
	_t.check("target pins proven shadow reach, bias and split", sun.directional_shadow_max_distance == 180.0 and is_equal_approx(sun.shadow_normal_bias, 0.65) and is_equal_approx(sun.directional_shadow_split_1, 0.18))
	_t.check("target has high fog without the middle-distance veil", is_equal_approx(env.fog_density, 0.0006) and env.fog_aerial_perspective == 0.0 and not env.volumetric_fog_enabled)
	_t.check("target pins high contrast, exposure and colour", is_equal_approx(env.tonemap_exposure, 1.1) and env.tonemap_agx_contrast == 1.25 and is_equal_approx(env.adjustment_saturation, 1.2) and sun.light_color == Color("ffd49a"))
	_t.check("target keeps high geometry reach and MSAA", root.msaa_3d == Viewport.MSAA_4X and mesh.visibility_range_end == 780.0)
	for key in spec.environment:
		var actual = env.get(key)
		var expected = spec.environment[key]
		_t.check("target Environment." + key, is_equal_approx(actual, expected) if expected is float else actual == expected)
	for key in spec.sun_properties:
		var actual = sun.get(key)
		var expected = spec.sun_properties[key]
		_t.check("target sun." + key, is_equal_approx(actual, expected) if expected is float else actual == expected)
	_t.check("target retains authored sky material", env.sky.sky_material == sky_material)
	for key in spec.sky_properties:
		_t.check("target Sky." + key, env.sky.get(key) == spec.sky_properties[key])
	for key in ["sdfgi", "ssil", "volumetric_fog"]:
		var modified: Dictionary = spec.duplicate(true)
		modified[key] = not spec[key]
		var world := {"environment": env, "sun": weakref(sun), "viewport": weakref(root)}
		Preset._apply_target(world, modified, env, sun)
		_t.check("target independently switches " + key, env.sdfgi_enabled == modified.sdfgi and env.ssil_enabled == modified.ssil and env.volumetric_fog_enabled == modified.volumetric_fog)
		Preset._restore_target(world)
	_t.check("target reapplication preserves its effects", Preset.apply("target") and not env.sdfgi_enabled)
	_t.check("leaving target disables its effects", Preset.apply("high") and not env.sdfgi_enabled and not env.ssil_enabled and not env.volumetric_fog_enabled)
	_t.check("leaving target restores established shadows", is_equal_approx(sun.light_angular_distance, 0.0) and sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS)
	var defaults := Environment.new()
	_t.check("leaving target restores properties high never touched", env.volumetric_fog_density == defaults.volumetric_fog_density and env.ssil_radius == defaults.ssil_radius)
	_t.check("target to low restores low effects and MSAA", Preset.apply("target") and Preset.apply("low") and not env.sdfgi_enabled and root.msaa_3d == Viewport.MSAA_2X)
	mesh.free()
	sun.free()
