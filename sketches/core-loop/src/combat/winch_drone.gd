extends "res://src/combat/cable_crew.gd"

# A hovering winch. A rolling ball takes it along like a kite, a standing one is thrown to its pack.

const HOVER := 5.5
const CLIMB := 4.0
const LANE_LENGTH := 20.0
const LANE_WIDTH := 2.2
const PACK_REACH := 30.0
const KITE_UP := 3.6
const KITE_SIDE := 2.6
const KITE_HZ := 0.5
const HP := 30.0

var _rotor: MeshInstance3D
var _drum: MeshInstance3D
var _aim: Node3D
var _rotor_rest := Transform3D.IDENTITY
var _drum_rest := Transform3D.IDENTITY
var _pose_phase := Phase.ROAM
var _spin := Vector2.ZERO
var _coast_from := Vector2.ZERO
var _aim_angle := 0.0
var _level_from := 0.0
var windup_pose_enabled := true
const IDLE_SPIN := 4.0
var _idle_from := 0
var _spin_base := 0.0
var _recovering := false
var _brace_from := 0.0


func _configure(threat: float) -> void:
	_set_health(HP * threat)
	scrap_value = 4
	weight = 0.8
	walk_speed = 5.0
	keep_near = 8.0
	keep_far = 22.0
	attack_range = 18.0
	warn_seconds = 1.0
	live_seconds = BITE_S
	rest_seconds = 3.5
	lane_length = LANE_LENGTH
	lane_width = LANE_WIDTH
	anchor_at = Vector3.ZERO


func _reset_tool_for_pool() -> void:
	_pose_phase = Phase.ROAM
	_spin = Vector2.ZERO
	_coast_from = Vector2.ZERO
	_aim_angle = 0.0
	_level_from = 0.0
	_idle_from = 0
	_spin_base = 0.0
	_recovering = false
	_brace_from = 0.0
	if _aim != null and is_instance_valid(_aim):
		_aim.transform = Transform3D.IDENTITY
	if _rotor != null and is_instance_valid(_rotor):
		_rotor.transform = _rotor_rest
	if _drum != null and is_instance_valid(_drum):
		_drum.transform = _drum_rest


func reset_for_pool() -> void:
	_reset_tool_for_pool()
	super.reset_for_pool()


func _build_tool() -> void:
	_crew.free()
	_crew = null
	var dressing := Node3D.new()
	dressing.name = "WinchBody"
	_aim = dressing
	_visual_parent().add_child(dressing)
	for part in _parts():
		var mi := MeshInstance3D.new()
		mi.mesh = part.mesh
		mi.transform = part.xform
		if String(part.name).begins_with("WinchRotor"):
			mi.name = "WinchRotor"
			_rotor = mi
			_rotor_rest = mi.transform
			dressing.add_child(mi)
		elif String(part.name).begins_with("WinchDrum"):
			mi.name = "WinchDrum"
			_drum = mi
			_drum_rest = mi.transform
			dressing.add_child(mi)
			_fit_flanges()
		else:
			mi.name = "Body"
			mi.set_surface_override_material(part.flash, _material)
			dressing.add_child(mi)


func _fit_flanges() -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = preload("res://src/core/craft_prop_meshes.gd").bevel_prop_box(Vector3.ONE)
	batch.instance_count = 17
	var rims := Forge.Assembly.new(batch)
	rims.name = "ReelRims"
	rims.material_override = Palette.solid(Palette.BRASS, 0.0, false)
	rims.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_drum.add_child(rims)
	for tooth in 8:
		var turn := Basis(Vector3.RIGHT, TAU * tooth / 8.0)
		var edge := turn * Basis.from_scale(Vector3(0.13, 0.16, 0.41))
		for end in 2:
			var at := turn * Vector3(0.43 * (end * 2 - 1), 0.47, 0.0)
			rims.place(tooth * 2 + end, Transform3D(edge, at))
	rims.place(16, Transform3D(Basis.from_scale(Vector3(0.87, 0.11, 0.16)), Vector3.UP * 0.43))


static func _parts() -> Array:
	return EnemyModelKit.parts("res://assets/models/world_one/enemy_winch_drone.glb", "winch_drone", {
		"default_flash": 0,
	})


func _jerk(player) -> void:
	super(player)
	_cable_sparks(_real_ball())


func _jerk_to() -> Vector3:
	return pack_centre()


func _on_torn_off() -> void:
	_cable_sparks(_real_ball())
	fleet.discover("cable_snap", _real_ball())


func _cable_sparks(at: Vector3) -> void:
	if fleet != null and fleet.combat != null and _creature_motion() > 0.0 and not FlashGuard.on and drawn_near():
		fleet.combat.effects.spark(at, Palette.SODIUM)


# How hard the line pulls on it, from slack to top speed.
func strain() -> float:
	var player = _player()
	return clampf(_tow_v.length() / (player.tuning.tier_cruise() * 1.5), 0.0, 1.0) if towing() and player != null else 0.0


func pack_centre() -> Vector3:
	var sum := Vector3.ZERO
	var count := 0
	var candidates: Array = fleet.combat.spatial_hash.query_radius(global_position, PACK_REACH, 0.0, self) \
		if (fleet != null and fleet.get("combat") != null and fleet.combat.get("spatial_hash") != null and fleet.combat.spatial_hash.size() > 0) \
		else get_tree().get_nodes_in_group("enemy")
	for enemy in candidates:
		if enemy == self or not is_instance_valid(enemy) or enemy.is_dead():
			continue
		if enemy.global_position.distance_to(global_position) <= PACK_REACH:
			sum += enemy.global_position
			count += 1
	return sum / count if count > 0 else global_position


func _needs_airborne_wake() -> bool:
	return false


func needs_whole_step() -> bool:
	return super() or _over_deck(global_position) > -INF


func _move_body(delta: float, desired: Vector3) -> void:
	if torn_off():
		super(delta, desired)
		return
	var horizontal := Vector3(_knock.x, 0.0, _knock.z)
	if horizontal.length() < 1.0:
		horizontal = desired
	var ground: float = terrain.height(global_position.x, global_position.z) if terrain != null else 0.0
	if lod_tier == LodTier.NEAR and global_position.y - ground > HOVER + BUILT_M:
		ground = maxf(ground, _over_deck(global_position))
	velocity = Vector3(horizontal.x, (ground + HOVER - global_position.y) * CLIMB, horizontal.z)
	_move_hover(delta, CLIMB)


# The rotor keeps it up behind the ball, weaving from side to side.
func _fall(delta: float) -> void:
	var ball := _real_ball()
	if towing():
		var side := _flat_way(_player().state.velocity).normalized().cross(Vector3.UP)
		var swing := TAU * KITE_HZ
		_tow_v += side * cos(_tow_clock * swing) * KITE_SIDE * swing * swing * delta
		_tow_v.y = lerpf(_tow_v.y, (ball.y + KITE_UP - global_position.y) * CLIMB, minf(1.0, 8.0 * delta))
	else:
		_tow_v = _tow_v.move_toward(Vector3.ZERO, SCRAPE * delta)
	velocity = _tow_v
	move_and_slide()
	_tow_v = velocity


# It hovers, always.
func _moves_own_way() -> bool:
	return true


func _pose_torn_off() -> void:
	var to_ball := _flat_way(_real_ball() - global_position)
	if towing() and to_ball.length() > 0.5:
		rotation.y = _facing_yaw(to_ball)
	var side := _tow_v.dot(global_basis.x.normalized())
	var ease := clampf(_down_left / GET_UP_S, 0.0, 1.0)
	rotation.x = 0.35 * ease
	rotation.z = clampf(-side * 0.08, -0.8, 0.8) * ease


func _pose() -> void:
	if _aim == null:
		return
	if not windup_pose_enabled:
		_aim.transform = Transform3D.IDENTITY
		_rotor.transform = _rotor_rest
		_drum.transform = _drum_rest
		return
	var brace := 0.0
	if phase == Phase.WARN:
		if _pose_phase == Phase.ROAM:
			_spin_base = _spin.y if _recovering else _idle_angle()
		var progress := clampf(_warn_progress(), 0.0, 1.0)
		_aim_angle = deg_to_rad(32.0) * smoothstep(0.0, 1.0, progress)
		_spin = Vector2(2.25 * TAU * progress * progress, _spin_base + 3.25 * TAU * progress * progress)
	elif phase == Phase.LIVE or towing():
		if towing():
			brace = smoothstep(0.0, 0.1, _tow_clock) * (0.26 + 0.16 * strain()) * _creature_motion()
		_aim_angle = deg_to_rad(32.0)
		_spin = Vector2(2.25 * TAU * (1.0 + 2.0 * _t / warn_seconds), _spin_base + 3.25 * TAU * (1.0 + 2.0 * _t / warn_seconds))
		_recovering = true
	else:
		if _pose_phase != Phase.ROAM:
			_brace_from = _aim.rotation.z
			_coast_from = _spin
			_level_from = _aim_angle
			_recovering = true
		if _recovering:
			var recovery := clampf(_t / 0.20, 0.0, 1.0)
			brace = _brace_from * (1.0 - smoothstep(0.0, 1.0, recovery))
			_aim_angle = _level_from * (1.0 - smoothstep(0.0, 1.0, recovery))
			var stops := Vector2(ceilf(_coast_from.x / TAU), ceilf(_coast_from.y / TAU)) * TAU
			_spin = _coast_from.lerp(stops, 1.0 - pow(1.0 - recovery, 3.0))
			if recovery >= 1.0:
				_recovering = false
				_idle_from = Engine.get_physics_frames()
				_spin = Vector2.ZERO
		else:
			_aim_angle = 0.0
			_spin = Vector2(0.0, _idle_angle())
	_pose_phase = Phase.LIVE if towing() else phase
	_aim.rotation = Vector3(_aim_angle, 0.0, brace)
	_drum.transform = _drum_rest * Transform3D(Basis(Vector3.RIGHT, _spin.x), Vector3.ZERO)
	_rotor.transform = _rotor_rest * Transform3D(Basis(Vector3.UP, _spin.y), Vector3.ZERO)


func _idle_angle() -> float:
	return fposmod(IDLE_SPIN * float(Engine.get_physics_frames() - _idle_from) * get_physics_process_delta_time(), TAU)
