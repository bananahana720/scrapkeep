extends SceneTree

# HDR, physical exposure adaptation, and multi-octave selective bloom contract:
#   - WorldGrade.BASE sculpts multi-octave HDR-only bloom (glow_bloom == 0.0, glow_hdr_threshold > 1.0)
#     and applies identically to run and menu environments (WG-3, WG-5, WG-6).
#   - ExposureRig attaches CameraAttributesPractical to bound WorldEnvironment nodes, applies
#     data-driven per-world profiles, disables cleanly on low, and restores on high/target.
#   - Toggling FlashGuard.on (reduce_flashes) calms CameraAttributesPractical via MotionPrefs.FOLLOWERS
#     without mutating any Environment grade field (WG-4).
#   - reset_for_tests() and test_batch_driver._reset() clear static state cleanly for --shuffle runs.
#   - Planted-fault checks prove WG-3 bloom leaks and WG-4 Environment mutations are caught.

const Game := preload("res://src/game.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const WorldGrade := preload("res://src/presentation/world_grade.gd")
const WorldLook := preload("res://src/presentation/world_look.gd")
const ExposureRig := preload("res://src/presentation/exposure_rig.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const T := preload("res://tests/support/t.gd")

const GRADE_KEYS := ["tonemap_mode", "tonemap_exposure", "tonemap_white", "tonemap_agx_white", "tonemap_agx_contrast",
	"adjustment_enabled", "adjustment_brightness", "adjustment_contrast", "adjustment_saturation",
	"adjustment_color_correction", "glow_enabled", "glow_intensity", "glow_strength", "glow_bloom",
	"glow_hdr_threshold", "glow_hdr_scale", "glow_hdr_luminance_cap", "glow_blend_mode", "glow_mix", "glow_normalized",
	"glow_map", "glow_map_strength", "glow_levels/1", "glow_levels/2", "glow_levels/3", "glow_levels/4", "glow_levels/5",
	"glow_levels/6", "glow_levels/7"]

const EXPECTED_BLOOM := {
	"tonemap_mode": Environment.TONE_MAPPER_AGX,
	"tonemap_agx_white": 16.29,
	"tonemap_agx_contrast": 1.25,
	"glow_normalized": true,
	"glow_intensity": 0.24,
	"glow_strength": 0.92,
	"glow_bloom": 0.0,
	"glow_hdr_threshold": 1.5,
	"glow_hdr_scale": 2.0,
	"glow_hdr_luminance_cap": 8.0,
	"glow_blend_mode": Environment.GLOW_BLEND_MODE_SCREEN,
	"glow_levels/1": 0.0,
	"glow_levels/2": 0.45,
	"glow_levels/3": 1.0,
	"glow_levels/4": 0.72,
	"glow_levels/5": 0.38,
	"glow_levels/6": 0.14,
	"glow_levels/7": 0.0,
}

const EXPECTED_LOOK_NAMES := ["spillway", "dig", "highdraft", "kilns", "camp", "waking", "mind", "brindle", "great", "hole"]

var _t := T.new("hdr_exposure_bloom_test")
var _game
var _step := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_reset_state()
	_multi_octave_bloom_contract()
	_exposure_profiles_and_rig()
	_comfort_and_wg4_invariance()
	_reset_and_leak_safety()
	_planted_fault_proofs()
	_reset_state()
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)


func _reset_state() -> void:
	FlashGuard.reset_for_tests()
	MotionPrefs.reset_for_tests()
	GraphicsPreset.reset_for_tests()
	ExposureRig.reset_for_tests()


func _value_matches(actual, expected) -> bool:
	if expected is float:
		return absf(float(actual) - float(expected)) < 0.0001
	return actual == expected


func _grade_snapshot(env: Environment) -> Dictionary:
	var values := {}
	for key in GRADE_KEYS:
		values[key] = env.get(key)
	return values


func _ldr_bloom_faults(env: Environment) -> Array[String]:
	var faults: Array[String] = []
	if env.glow_enabled:
		if not is_zero_approx(env.glow_bloom):
			faults.append("glow_bloom=%.3f" % env.glow_bloom)
		if env.glow_hdr_threshold <= 1.0:
			faults.append("glow_hdr_threshold=%.3f" % env.glow_hdr_threshold)
	return faults


func _grade_drift(before: Dictionary, during: Dictionary, after: Dictionary) -> Array[String]:
	var drifted: Array[String] = []
	for key in GRADE_KEYS:
		if before[key] != during[key] or during[key] != after[key]:
			drifted.append("%s (%s/%s/%s)" % [key, before[key], during[key], after[key]])
	return drifted


func _multi_octave_bloom_contract() -> void:
	for key in EXPECTED_BLOOM:
		_t.check("WorldGrade.BASE carries %s" % key,
			WorldGrade.BASE.has(key) and _value_matches(WorldGrade.BASE[key], EXPECTED_BLOOM[key]),
			"%s vs %s" % [WorldGrade.BASE.get(key), EXPECTED_BLOOM[key]])

	var host := Node3D.new()
	root.add_child(host)
	var run_env := Environment.new()
	var world_env := WorldEnvironment.new()
	world_env.environment = run_env
	host.add_child(world_env)
	var sun := DirectionalLight3D.new()
	host.add_child(sun)
	GraphicsPreset.bind(run_env, sun, root)
	GraphicsPreset.apply("high")

	var menu_env := Environment.new()
	WorldGrade.menu(menu_env, WorldLook.ROWS[1].exposure)

	for key in WorldGrade.BASE:
		var want = WorldGrade.BASE[key]
		_t.check("WG-5/WG-6 %s matches on run and menu environments" % key,
			_value_matches(run_env.get(key), want) and _value_matches(menu_env.get(key), want),
			"run=%s menu=%s want=%s" % [run_env.get(key), menu_env.get(key), want])

	_t.eq("WG-3 high run environment has zero LDR bloom faults", _ldr_bloom_faults(run_env), [])
	_t.check("WG-3 menu environment keeps glow_bloom == 0.0 and glow_hdr_threshold > 1.0",
		is_zero_approx(menu_env.glow_bloom) and menu_env.glow_hdr_threshold > 1.0,
		"bloom=%.2f thresh=%.2f" % [menu_env.glow_bloom, menu_env.glow_hdr_threshold])

	for preset in GraphicsPreset.PRESETS:
		GraphicsPreset.apply(preset)
		_t.eq("WG-3 preset %s has zero LDR bloom faults" % preset, _ldr_bloom_faults(run_env), [])
	GraphicsPreset.apply("high")
	host.free()


func _exposure_profiles_and_rig() -> void:
	for look_name in EXPECTED_LOOK_NAMES:
		_t.check("WorldGrade.EXPOSURE_PROFILES defines %s" % look_name, WorldGrade.EXPOSURE_PROFILES.has(look_name))
		var prof := WorldGrade.exposure_profile({"name": look_name})
		var scale_val := float(prof.get("auto_exposure_scale", 0.0))
		var min_s := float(prof.get("auto_exposure_min_sensitivity", 0.0))
		var max_s := float(prof.get("auto_exposure_max_sensitivity", 0.0))
		var speed := float(prof.get("auto_exposure_speed", 0.0))
		_t.check("exposure profile %s stays within bounded physical ranges" % look_name,
			scale_val >= 0.40 and scale_val <= 0.44
			and speed >= 0.65 and speed <= 1.15
			and min_s > 0.0 and min_s < max_s and max_s <= 200.0,
			"scale=%.2f min=%.1f max=%.1f speed=%.2f" % [scale_val, min_s, max_s, speed])

	var fallback := WorldGrade.exposure_profile({})
	_t.eq("empty look resolves to DEFAULT_EXPOSURE_PROFILE", fallback, WorldGrade.DEFAULT_EXPOSURE_PROFILE)
	fallback["auto_exposure_scale"] = 9.99
	_t.near("exposure_profile returns a defensive copy",
		float(WorldGrade.exposure_profile({}).auto_exposure_scale),
		float(WorldGrade.DEFAULT_EXPOSURE_PROFILE.auto_exposure_scale))

	_t.check("dark caves/halls open up more than sunlit canyons",
		float(WorldGrade.EXPOSURE_PROFILES.dig.auto_exposure_max_sensitivity) > float(WorldGrade.EXPOSURE_PROFILES.spillway.auto_exposure_max_sensitivity)
		and float(WorldGrade.EXPOSURE_PROFILES.waking.auto_exposure_max_sensitivity) > float(WorldGrade.EXPOSURE_PROFILES.highdraft.auto_exposure_max_sensitivity))

	var host := Node3D.new()
	root.add_child(host)
	var env := Environment.new()
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	host.add_child(world_env)
	var sun := DirectionalLight3D.new()
	host.add_child(sun)
	GraphicsPreset.bind(env, sun, root)

	var attrs := ExposureRig.active_attributes(env)
	_t.check("GraphicsPreset.bind attaches CameraAttributesPractical via ExposureRig",
		attrs != null and world_env.camera_attributes == attrs and attrs.auto_exposure_enabled)

	var owner_node := Node3D.new()
	host.add_child(owner_node)
	var look_cases := {
		"spillway": WorldLook.ROWS[1],
		"dig": WorldLook.ROWS[2],
		"highdraft": WorldLook.ROWS[3],
		"camp": WorldLook.CAMP,
		"waking": WorldLook.ARENAS.waking,
		"mind": WorldLook.ARENAS.mind,
	}
	for id in look_cases:
		var look: Dictionary = look_cases[id]
		GraphicsPreset.enter_world(owner_node, env, look, "world")
		var want := WorldGrade.exposure_profile(look)
		_t.check("enter_world applies %s exposure profile" % id,
			attrs.auto_exposure_enabled
			and is_equal_approx(attrs.auto_exposure_scale, float(want.auto_exposure_scale))
			and is_equal_approx(attrs.auto_exposure_min_sensitivity, float(want.auto_exposure_min_sensitivity))
			and is_equal_approx(attrs.auto_exposure_max_sensitivity, float(want.auto_exposure_max_sensitivity))
			and is_equal_approx(attrs.auto_exposure_speed, float(want.auto_exposure_speed)),
			"got scale=%.2f [%.1f..%.1f] spd=%.2f" % [attrs.auto_exposure_scale, attrs.auto_exposure_min_sensitivity, attrs.auto_exposure_max_sensitivity, attrs.auto_exposure_speed])

	# Arena overlay over stage restores stage profile when cleared.
	GraphicsPreset.enter_world(owner_node, env, WorldLook.ROWS[2], "world")
	var arena_node := Node3D.new()
	host.add_child(arena_node)
	GraphicsPreset.enter_world(arena_node, env, WorldLook.ARENAS.waking, "arena")
	_t.near("arena overlay switches exposure to waking", attrs.auto_exposure_max_sensitivity, float(WorldGrade.EXPOSURE_PROFILES.waking.auto_exposure_max_sensitivity))
	GraphicsPreset.clear_lighting(env, "arena")
	_t.near("clearing arena overlay restores dig exposure", attrs.auto_exposure_max_sensitivity, float(WorldGrade.EXPOSURE_PROFILES.dig.auto_exposure_max_sensitivity))

	# Preset toggling: low disables auto-exposure, high/target restore it.
	GraphicsPreset.apply("low")
	_t.check("low preset disables auto_exposure_enabled cleanly", not attrs.auto_exposure_enabled)
	GraphicsPreset.apply("high")
	_t.check("high preset restores auto_exposure_enabled", attrs.auto_exposure_enabled)
	GraphicsPreset.apply("target")
	_t.check("target preset keeps auto_exposure_enabled active", attrs.auto_exposure_enabled)
	GraphicsPreset.apply("high")

	host.free()


func _comfort_and_wg4_invariance() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var env := Environment.new()
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	host.add_child(world_env)
	var sun := DirectionalLight3D.new()
	host.add_child(sun)
	GraphicsPreset.bind(env, sun, root)
	ExposureRig.apply_look(world_env, WorldLook.ROWS[2])

	var attrs := ExposureRig.active_attributes(env)
	var relay := world_env.get_node_or_null(ExposureRig.RELAY_NAME)
	_t.check("ExposureRig comfort relay joins MotionPrefs.FOLLOWERS",
		relay != null and relay.is_in_group(MotionPrefs.FOLLOWERS))

	FlashGuard.on = false
	call_group(MotionPrefs.FOLLOWERS, "comfort_changed")
	var before_grade := _grade_snapshot(env)
	var normal_min := attrs.auto_exposure_min_sensitivity
	var normal_max := attrs.auto_exposure_max_sensitivity
	var normal_speed := attrs.auto_exposure_speed
	var normal_span := normal_max - normal_min

	FlashGuard.on = true
	call_group(MotionPrefs.FOLLOWERS, "comfort_changed")
	var on_grade := _grade_snapshot(env)
	var calm_min := attrs.auto_exposure_min_sensitivity
	var calm_max := attrs.auto_exposure_max_sensitivity
	var calm_speed := attrs.auto_exposure_speed
	var calm_span := calm_max - calm_min

	_t.check("FlashGuard.on tightens CameraAttributesPractical sensitivity window and slows speed",
		calm_span > 0.0 and calm_span < normal_span
		and calm_min > normal_min and calm_max < normal_max
		and calm_speed < normal_speed,
		"span %.1f->%.1f speed %.2f->%.2f" % [normal_span, calm_span, normal_speed, calm_speed])

	FlashGuard.on = false
	call_group(MotionPrefs.FOLLOWERS, "comfort_changed")
	var after_grade := _grade_snapshot(env)

	_t.check("disabling FlashGuard restores CameraAttributesPractical adaptation bounds",
		is_equal_approx(attrs.auto_exposure_min_sensitivity, normal_min)
		and is_equal_approx(attrs.auto_exposure_max_sensitivity, normal_max)
		and is_equal_approx(attrs.auto_exposure_speed, normal_speed))
	_t.eq("WG-4 comfort toggle leaves every Environment grade field untouched",
		_grade_drift(before_grade, on_grade, after_grade), [])

	host.free()


func _reset_and_leak_safety() -> void:
	var env := Environment.new()
	var we := WorldEnvironment.new()
	we.environment = env
	ExposureRig.bind(we)
	ExposureRig.sync_preset("low")
	_t.check("ExposureRig tracks bound WorldEnvironment before reset", ExposureRig.active_attributes(env) != null and not ExposureRig.active_attributes(env).auto_exposure_enabled)

	ExposureRig.reset_for_tests()
	_t.eq("ExposureRig.reset_for_tests clears tracked bindings", ExposureRig.active_attributes(env), null)

	var fresh_env := Environment.new()
	var fresh_we := WorldEnvironment.new()
	fresh_we.environment = fresh_env
	ExposureRig.bind(fresh_we)
	_t.check("ExposureRig.reset_for_tests restores default high preset for --shuffle",
		ExposureRig.active_attributes(fresh_env) != null and ExposureRig.active_attributes(fresh_env).auto_exposure_enabled)

	# Freeing a bound WorldEnvironment drops weakref cleanly without crashing sync calls.
	fresh_we.free()
	ExposureRig.sync_preset("high")
	ExposureRig.sync_comfort()
	_t.eq("freed WorldEnvironment drops cleanly from ExposureRig", ExposureRig.active_attributes(fresh_env), null)

	# GraphicsPreset.reset_for_tests() also clears ExposureRig cleanly for --shuffle runs.
	ExposureRig.bind(we)
	ExposureRig.sync_preset("low")
	GraphicsPreset.reset_for_tests()
	_t.eq("GraphicsPreset.reset_for_tests clears ExposureRig bindings", ExposureRig.active_attributes(env), null)
	we.free()


func _planted_fault_proofs() -> void:
	var bloom_fault_env := Environment.new()
	for key in WorldGrade.BASE:
		bloom_fault_env.set(key, WorldGrade.BASE[key])
	bloom_fault_env.glow_enabled = true
	bloom_fault_env.glow_bloom = 0.08
	_t.check("planted fault: glow_bloom > 0.0 is caught by WG-3 guard",
		not _ldr_bloom_faults(bloom_fault_env).is_empty(), str(_ldr_bloom_faults(bloom_fault_env)))

	var thresh_fault_env := Environment.new()
	for key in WorldGrade.BASE:
		thresh_fault_env.set(key, WorldGrade.BASE[key])
	thresh_fault_env.glow_enabled = true
	thresh_fault_env.glow_hdr_threshold = 0.85
	_t.check("planted fault: glow_hdr_threshold <= 1.0 is caught by WG-3 guard",
		not _ldr_bloom_faults(thresh_fault_env).is_empty(), str(_ldr_bloom_faults(thresh_fault_env)))

	var env := Environment.new()
	for key in WorldGrade.BASE:
		env.set(key, WorldGrade.BASE[key])
	var before := _grade_snapshot(env)
	var mutated := before.duplicate()
	mutated["glow_intensity"] = float(before["glow_intensity"]) + 0.10
	var drift := _grade_drift(before, mutated, before)
	_t.check("planted fault: Environment mutation during reduce_flashes is caught by WG-4 guard",
		drift.size() == 1 and drift[0].begins_with("glow_intensity"), str(drift))


func _process(_delta: float) -> bool:
	if _game == null or _game.flow == null:
		return false
	_step += 1
	if _step == 1:
		_game.ctx.calm = true
		_game.flow.press_start()
		_game.flow.choose_class(0)
	elif _step == 6:
		var env: Environment = _game.ctx.terrain.environment
		var attrs := ExposureRig.active_attributes(env)
		_t.check("live game binds ExposureRig CameraAttributesPractical onto Terrain WorldEnvironment",
			attrs != null and attrs.auto_exposure_enabled)
		if attrs != null:
			_game.set_reduce_flashes(false)
			var before := _grade_snapshot(env)
			var normal_span := attrs.auto_exposure_max_sensitivity - attrs.auto_exposure_min_sensitivity
			var normal_speed := attrs.auto_exposure_speed
			_game.set_reduce_flashes(true)
			var on := _grade_snapshot(env)
			var calm_span := attrs.auto_exposure_max_sensitivity - attrs.auto_exposure_min_sensitivity
			var calm_speed := attrs.auto_exposure_speed
			_game.set_reduce_flashes(false)
			var after := _grade_snapshot(env)
			_t.check("live game set_reduce_flashes calms CameraAttributesPractical",
				calm_span < normal_span and calm_speed < normal_speed,
				"span %.1f->%.1f speed %.2f->%.2f" % [normal_span, calm_span, normal_speed, calm_speed])
			_t.eq("live game set_reduce_flashes leaves every Environment grade field untouched",
				_grade_drift(before, on, after), [])
		_game.set_reduce_flashes(false)
		_game.free()
		_game = null
		_reset_state()
		quit(_t.verdict())
	return false
