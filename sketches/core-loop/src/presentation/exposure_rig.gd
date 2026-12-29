extends RefCounted

const WorldGrade := preload("res://src/presentation/world_grade.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const RELAY_NAME := "ExposureComfortRelay"
const BASE_SENSITIVITY := 100.0
const COMFORT_WINDOW_SHARE := 0.25
const COMFORT_SPEED_SHARE := 0.35
const MIN_COMFORT_SPEED := 0.20

static var _bindings: Array[Dictionary] = []
static var _preset := "high"


class ComfortRelay extends Node:
	var on_comfort: Callable

	func _init() -> void:
		add_to_group(MotionPrefs.FOLLOWERS)

	func _enter_tree() -> void:
		if not is_in_group(MotionPrefs.FOLLOWERS):
			add_to_group(MotionPrefs.FOLLOWERS)

	func comfort_changed() -> void:
		if on_comfort.is_valid():
			on_comfort.call()


static func reset_for_tests() -> void:
	_bindings.clear()
	_preset = "high"


static func bind(world_env: WorldEnvironment) -> void:
	if world_env == null or not is_instance_valid(world_env):
		return
	_prune()
	var attrs := _ensure_attributes(world_env)
	_ensure_relay(world_env)
	var binding := _find_by_world_env(world_env)
	if binding.is_empty():
		binding = {
			"world_env": weakref(world_env),
			"profile": WorldGrade.exposure_profile({}),
		}
		_bindings.append(binding)
	if attrs != null:
		_apply_binding(binding)


static func apply_look(world_env_or_env, look: Dictionary) -> void:
	if world_env_or_env == null:
		return
	_prune()
	var profile := WorldGrade.exposure_profile(look)
	if world_env_or_env is WorldEnvironment:
		var we := world_env_or_env as WorldEnvironment
		if not is_instance_valid(we):
			return
		var binding := _find_by_world_env(we)
		if binding.is_empty():
			bind(we)
			binding = _find_by_world_env(we)
		if not binding.is_empty():
			binding["profile"] = profile
			_apply_binding(binding)
		return
	if world_env_or_env is Environment:
		var target_env := world_env_or_env as Environment
		for binding in _bindings:
			var we := binding.world_env.get_ref() as WorldEnvironment
			if we != null and is_instance_valid(we) and we.environment == target_env:
				binding["profile"] = profile
				_apply_binding(binding)


static func sync_preset(preset: String) -> void:
	if not preset.is_empty():
		_preset = preset
	_prune()
	for binding in _bindings:
		_apply_binding(binding)


static func sync_comfort() -> void:
	_prune()
	for binding in _bindings:
		_apply_binding(binding)


static func active_attributes(env: Environment) -> CameraAttributesPractical:
	if env == null:
		return null
	_prune()
	for binding in _bindings:
		var we := binding.world_env.get_ref() as WorldEnvironment
		if we != null and is_instance_valid(we) and we.environment == env:
			return we.camera_attributes as CameraAttributesPractical
	return null


static func _prune() -> void:
	var kept: Array[Dictionary] = []
	for binding in _bindings:
		var we = binding.world_env.get_ref()
		if we != null and is_instance_valid(we):
			kept.append(binding)
	_bindings = kept


static func _find_by_world_env(world_env: WorldEnvironment) -> Dictionary:
	for binding in _bindings:
		if binding.world_env.get_ref() == world_env:
			return binding
	return {}


static func _ensure_attributes(world_env: WorldEnvironment) -> CameraAttributesPractical:
	var attrs := world_env.camera_attributes as CameraAttributesPractical
	if attrs == null:
		attrs = CameraAttributesPractical.new()
		world_env.camera_attributes = attrs
	return attrs


static func _ensure_relay(world_env: WorldEnvironment) -> void:
	var relay := world_env.get_node_or_null(RELAY_NAME) as ComfortRelay
	if relay == null:
		relay = ComfortRelay.new()
		relay.name = RELAY_NAME
		relay.on_comfort = sync_comfort
		world_env.add_child(relay)
	else:
		relay.on_comfort = sync_comfort


static func _apply_binding(binding: Dictionary) -> void:
	var we := binding.world_env.get_ref() as WorldEnvironment
	if we == null or not is_instance_valid(we):
		return
	var attrs := _ensure_attributes(we)
	var profile: Dictionary = binding.get("profile", WorldGrade.DEFAULT_EXPOSURE_PROFILE)
	var scale_val := float(profile.get("auto_exposure_scale", WorldGrade.DEFAULT_EXPOSURE_PROFILE.auto_exposure_scale))
	var min_sens := float(profile.get("auto_exposure_min_sensitivity", WorldGrade.DEFAULT_EXPOSURE_PROFILE.auto_exposure_min_sensitivity))
	var max_sens := float(profile.get("auto_exposure_max_sensitivity", WorldGrade.DEFAULT_EXPOSURE_PROFILE.auto_exposure_max_sensitivity))
	var speed := float(profile.get("auto_exposure_speed", WorldGrade.DEFAULT_EXPOSURE_PROFILE.auto_exposure_speed))
	if FlashGuard.on:
		min_sens = lerpf(BASE_SENSITIVITY, min_sens, COMFORT_WINDOW_SHARE)
		max_sens = lerpf(BASE_SENSITIVITY, max_sens, COMFORT_WINDOW_SHARE)
		speed = maxf(MIN_COMFORT_SPEED, speed * COMFORT_SPEED_SHARE)
	attrs.exposure_multiplier = 1.0
	attrs.exposure_sensitivity = BASE_SENSITIVITY
	attrs.auto_exposure_scale = scale_val
	if min_sens > attrs.auto_exposure_max_sensitivity:
		attrs.auto_exposure_max_sensitivity = max_sens
		attrs.auto_exposure_min_sensitivity = min_sens
	else:
		attrs.auto_exposure_min_sensitivity = min_sens
		attrs.auto_exposure_max_sensitivity = max_sens
	attrs.auto_exposure_speed = speed
	attrs.auto_exposure_enabled = _preset != "low"
