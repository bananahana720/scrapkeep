extends "res://src/world/device.gd"

const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")

var banked := 0.0
var on_fire := Callable()
var ready_check := Callable()
var destination := "the shelf"
var _lane: Node3D
var _chevron_mats: Array[StandardMaterial3D] = []
var _beacon_mat: StandardMaterial3D
var _rotor: Node3D
var _clock := 0.0


func _init() -> void:
	family = "travel"


func setup_travel(ctx_ref, system_ref, device_id: String, roll_ref, fire_callable: Callable) -> void:
	roll = roll_ref
	on_fire = fire_callable
	setup(ctx_ref, system_ref, {"id": device_id})


func build() -> void:
	_lane = Node3D.new()
	_lane.name = "TravelGuideway"
	add_child(_lane)
	_chevron_mats.clear()
	var accent: Color = Interactables.color(family)
	var steel_mat := PropMeshes.weathered_material(Palette.CHARCOAL.lightened(0.1), 0.62, 0.45, 0.0, "travel_frame")
	var copper_mat := PropMeshes.weathered_material(Palette.COPPER, 0.58, 0.48, 0.0, "travel_collar")
	var heading: Vector3 = roll.heading
	var yaw := atan2(heading.x, heading.z)
	var side := Vector3(-heading.z, 0.0, heading.x)
	for k in 6:
		var back: float = -roll.length + 1.0 + k * 2.0
		var pad_mat := Palette.solid(accent, 1.2)
		_chevron_mats.append(pad_mat)
		for s in [-1.0, 1.0]:
			var at: Vector3 = heading * back + side * s * roll.half_width
			var gy := ground_y(at)
			var dash := box(Vector3(0.36, 0.12, 1.25), at + Vector3.UP * (gy + 0.06), pad_mat, false, _lane)
			dash.rotation.y = yaw
			if k % 2 == 0:
				var stanchion := box(Vector3(0.24, 0.95, 0.24), at + side * (s * 0.42) + Vector3.UP * (gy + 0.48), steel_mat, false, _lane)
				stanchion.rotation.y = yaw
				var cap := box(Vector3(0.32, 0.14, 0.32), at + side * (s * 0.42) + Vector3.UP * (gy + 0.98), copper_mat, false, _lane)
				cap.rotation.y = yaw
	var bar_mat := Palette.solid(accent, 1.4)
	_beacon_mat = bar_mat
	var bar := box(Vector3(roll.mouth_radius * 2.0, 0.16, 0.5), Vector3.UP * 0.08, bar_mat, false, _lane)
	bar.rotation.y = yaw
	for s in [-1.0, 1.0]:
		var post_at: Vector3 = side * (s * (float(roll.mouth_radius) + 0.35))
		var post := box(Vector3(0.35, 2.2, 0.35), post_at + Vector3.UP * 1.1, steel_mat, false, _lane)
		post.rotation.y = yaw
		var collar := box(Vector3(0.46, 0.26, 0.46), post_at + Vector3.UP * 1.95, copper_mat, false, _lane)
		collar.rotation.y = yaw
	_rotor = Node3D.new()
	_rotor.name = "LaunchVane"
	_rotor.position = side * (float(roll.mouth_radius) + 0.35) + Vector3.UP * 2.35
	_lane.add_child(_rotor)
	box(Vector3(0.65, 0.12, 0.16), Vector3.ZERO, copper_mat, false, _rotor)
	box(Vector3(0.16, 0.12, 0.65), Vector3.ZERO, bar_mat, false, _rotor)
	_sync_state_visuals()


func reach_point() -> Vector3:
	return roll.mouth + Vector3.UP


func ready_now() -> bool:
	return not spent and (not ready_check.is_valid() or ready_check.call())


func visual_state() -> String:
	if spent:
		return "spent"
	return "armed" if ready_now() else "cooling"


func terms() -> String:
	return "to " + destination


func fire() -> bool:
	var v: Vector3 = ctx.player.state.velocity
	banked = Vector2(v.x, v.z).length()
	if on_fire.is_valid():
		on_fire.call(ctx.player.ball_position(), v)
	return true


func tick(delta: float) -> void:
	_clock += delta
	_sync_state_visuals()


func _sync_state_visuals() -> void:
	var st := visual_state()
	var calm := MotionPrefs.reduced_motion
	var accent: Color = Interactables.color(family)
	if _rotor != null and is_instance_valid(_rotor) and not calm:
		var rate := 2.6 if st == "armed" else (0.5 if st == "cooling" else 0.0)
		_rotor.rotation.y = wrapf(_clock * rate, 0.0, TAU)
	if _beacon_mat != null:
		if st == "spent":
			_beacon_mat.albedo_color = Palette.CHARCOAL
			_beacon_mat.emission_enabled = false
		elif st == "cooling":
			_beacon_mat.albedo_color = Palette.AMBER.darkened(0.25)
			_beacon_mat.emission_enabled = true
			_beacon_mat.emission = Palette.AMBER
			_beacon_mat.emission_energy_multiplier = 0.45
		else:
			var wave := 1.0 if calm else 0.5 + 0.5 * sin(_clock * TAU * 0.65)
			_beacon_mat.albedo_color = accent
			_beacon_mat.emission_enabled = true
			_beacon_mat.emission = accent
			_beacon_mat.emission_energy_multiplier = FlashGuard.spike(1.1, 1.4 if calm else 1.1 + 0.4 * wave)
	var n := _chevron_mats.size()
	for i in n:
		var mat := _chevron_mats[i]
		if st == "spent":
			mat.albedo_color = Palette.CHARCOAL
			mat.emission_enabled = false
		elif st == "cooling":
			mat.albedo_color = Palette.AMBER.darkened(0.35)
			mat.emission_enabled = true
			mat.emission = Palette.AMBER
			mat.emission_energy_multiplier = 0.35
		else:
			var wave := 1.0 if calm else 0.5 + 0.5 * sin(_clock * TAU * 0.8 - float(i) * 0.9)
			mat.albedo_color = accent
			mat.emission_enabled = true
			mat.emission = accent
			mat.emission_energy_multiplier = FlashGuard.spike(0.75, 0.75 + 0.95 * wave)
