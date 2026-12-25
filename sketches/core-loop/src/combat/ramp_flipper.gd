extends "res://src/combat/creature_counter.gd"

# It lays a plate on the floor and snaps it up. A ball that stands on it is hurt and thrown off sideways. For a
# rolling ball it is a ramp, at the snap and for as long as the plate stands: up it goes with all its speed.
# A ball that comes fast gets a steeper plate, and a jump as that one snaps is a launch.

const SpeedTier := preload("res://src/movement/speed_tier.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const LaidPart := preload("res://src/combat/laid_part.gd")
const Footprint := preload("res://src/combat/enemy_footprint.gd")

# The flap's high half, tilted as it is drawn. Its low half is an upright box: the tilted plate in front of a ball is a
# ramp that throws it into the air.
const FLAP_SIZE := Vector3(3.60, 0.34, 1.72)
const FLAP_CENTER := Vector3(0.0, 1.71, -0.65)
const FLAP_PITCH := 0.650
const FLAP_FRONT_SIZE := Vector3(3.50, 0.97, 1.18)
const FLAP_FRONT_CENTER := Vector3(0.0, 0.785, 0.79)
# Shots ask for upright boxes only, so for them the high half is this many steps.
const FLAP_STEPS := 3

const PLATE_RADIUS := 3.6
const LEAD := 0.9
const TILT := 0.35
const FLING_DAMAGE := 8.0
const FLING_UP := 12.0
const FLING_SIDE := 11.0
const RIDE_UP := 9.0
const RIDE_KICK := 4.0
const RIDE_TIER := SpeedTier.CRUISE
# How long the plate still stands there as a ramp when the attack is over.
const STANDS_S := 1.2
# A ball rolling against the raised edge passes under it.
const RIDE_FROM := -0.25
const PLATE_HIGH := 2.0
const HP := 45.0

const PRIMARY_WARN := 1.0
const DOUBLE_SNAP_WARN := 0.9
const DOUBLE_SNAP_LEAD := 0.55
const DOUBLE_SNAP_JUMP_GRACE := 0.25
const DOUBLE_SNAP_RIDE_UP := 15.0
const TURBO_UP := 13.0
const TURBO_KICK := 12.0

const DEPLOY_S := 0.14
const KICK_S := 0.09
const FOLD_S := 0.18

var flings := 0
var rides := 0
var double_snaps := 0
var turbo_launches := 0
var _plate: MeshInstance3D
# Where the plate lies in this strike. A machine with a body of its own has no loose plate to ask.
var _plate_at := Vector3.ZERO
var _laid: LaidPart
var _flap_owners: Array[int] = []
# Its low parts without the flap: boxes, which of them are round, reach.
var _hull_parts := []
var _side := Vector3.RIGHT
var _kicker_dir := Vector3.FORWARD
var _fold_t := 0.0
var _double_snap := false
var _ratchet_sparked := false
var _turbo_used := false
var _rode := false
var _stands := false
var _steep := false
var _jump_bus: Node


func setup(target_ref, terrain_ref, root_ref, live_ref: Callable, threat: float, spec_ref := {}) -> void:
	super(target_ref, terrain_ref, root_ref, live_ref, threat, spec_ref)
	_jump_bus = world_root.get_node_or_null("GameEvents") if world_root != null else null
	if _jump_bus != null and not _jump_bus.jumped.is_connected(_on_player_jumped):
		_jump_bus.jumped.connect(_on_player_jumped)


func reset_for_pool() -> void:
	if is_instance_valid(_jump_bus) and _jump_bus.jumped.is_connected(_on_player_jumped):
		_jump_bus.jumped.disconnect(_on_player_jumped)
	_jump_bus = null
	_turbo_used = false
	_stands = false
	_fold_plate()
	super.reset_for_pool()


func _configure(threat: float) -> void:
	_set_health(HP * threat)
	scrap_value = 4
	weight = 1.2
	warn_seconds = PRIMARY_WARN
	live_seconds = TILT + 0.05
	rest_seconds = 3.0
	attack_range = 26.0


func _build_tool() -> void:
	var parts := _parts()
	if EnemyClips.has_machine(kind):
		_crew.free()
		_crew = null
		machine = EnemyClips.stand_machine(kind, _visual_parent(), -half_height, 0.0)
		var feet := Vector3.DOWN * half_height
		_flap_owners = [Footprint.box(self, FLAP_CENTER + feet, FLAP_SIZE), Footprint.box(self, FLAP_FRONT_CENTER + feet, FLAP_FRONT_SIZE)]
		shape_owner_set_transform(_flap_owners[0], Transform3D(Basis(Vector3.RIGHT, FLAP_PITCH), FLAP_CENTER + feet))
	elif not parts.is_empty():
		_crew.free()
		_crew = null
		var body := MeshInstance3D.new()
		body.name = "RampBody"
		body.mesh = parts["body"]
		body.set_surface_override_material(parts["flash"], _material)
		_visual_parent().add_child(body)
	_plate = MeshInstance3D.new()
	if parts.is_empty():
		_plate.mesh = CraftGeo.bevel_box(Vector3(PLATE_RADIUS * 1.6, 0.18, PLATE_RADIUS * 1.6), 0.06)
		_plate.material_override = Palette.hazard_stripe()
	else:
		_plate.name = "RampPlate"
		_plate.mesh = parts["plate"]
	_plate.position = Vector3(0.0, CREW_HALF + 0.4, -0.4)
	_plate.scale = Vector3.ONE * 0.4
	_visual_parent().add_child(_plate)
	_laid = LaidPart.new([_plate], Vector2.ONE * PLATE_RADIUS * 0.8, 0.22)
	_show_plate()


# A machine with a flap of its own carries that one. The plate is seen from when it is laid down until it is folded.
func _show_plate() -> void:
	if machine == null:
		return
	var out := _plate.top_level or _fold_t > 0.0
	_plate.visible = out
	carry_flap(not out)


# What it carries is drawn on it, solid, and known to the shots.
func carry_flap(on: bool) -> void:
	machine.lend("Part_Flap", not on)
	if _flap_owners.is_empty() or is_shape_owner_disabled(_flap_owners[0]) != on:
		return
	for part in _flap_owners:
		shape_owner_set_disabled(part, not on)
	if not _hull_parts.is_empty():
		set_parts(_hull_parts[0], _hull_parts[1], _hull_parts[2])


# What the crosshair touches a shot hits, so shots know the flap for as long as it carries it.
func set_parts(boxes: Array[AABB], drums: Array[bool], reach: float) -> void:
	_hull_parts = [boxes, drums, reach]
	if _flap_owners.is_empty() or is_shape_owner_disabled(_flap_owners[0]):
		super(boxes, drums, reach)
		return
	var with_flap: Array[AABB] = boxes.duplicate()
	var round_ones: Array[bool] = drums.duplicate()
	for flap in _flap_boxes():
		with_flap.append(flap)
		round_ones.append(false)
		reach = maxf(reach, (flap.get_center().abs() + flap.size * 0.5).length())
	super(with_flap, round_ones, reach)


func _flap_boxes() -> Array[AABB]:
	var feet := Vector3.DOWN * half_height
	var out: Array[AABB] = [AABB(FLAP_FRONT_CENTER + feet - FLAP_FRONT_SIZE * 0.5, FLAP_FRONT_SIZE)]
	var tilt := Transform3D(Basis(Vector3.RIGHT, FLAP_PITCH), FLAP_CENTER + feet)
	var step := Vector3(FLAP_SIZE.x, FLAP_SIZE.y, FLAP_SIZE.z / FLAP_STEPS)
	for i in FLAP_STEPS:
		var along := (i - (FLAP_STEPS - 1) * 0.5) * step.z
		out.append(tilt * AABB(Vector3(0.0, 0.0, along) - step * 0.5, step))
	return out


static func _parts() -> Dictionary:
	return EnemyModelKit.named_parts("res://assets/models/world_one/enemy_ramp_flipper.glb", "ramp_flipper", {
		"body": "RampBody",
		"extras": {"plate": "RampPlate"},
		"default_flash": -1,
		"require_flash": true,
		"missing_flash_warn": "ramp_flipper: fleet_paint missing; keeping greybox crew and plate",
	})


func _approaching_fast(to_ball: Vector3) -> bool:
	var player = _player()
	if player == null or not player.has_method("speed_tier") or int(player.speed_tier()) < SpeedTier.FAST:
		return false
	var vel: Vector3 = target.planar_velocity() if target != null and target.has_method("planar_velocity") else player.planar_velocity()
	if vel.length_squared() <= 1.0 or to_ball.length() <= grown(PLATE_RADIUS) * 1.5:
		return true
	var to_unit := Vector3(-to_ball.x, 0.0, -to_ball.z)
	return to_unit.length_squared() <= 0.01 or vel.normalized().dot(to_unit.normalized()) > 0.0


func _commit(_to_ball: Vector3) -> Node3D:
	_double_snap = _approaching_fast(_to_ball)
	warn_seconds = DOUBLE_SNAP_WARN if _double_snap else PRIMARY_WARN
	_ratchet_sparked = false
	_turbo_used = false
	_rode = false
	_stands = false
	_steep = _double_snap
	var heading: Vector3 = target.planar_velocity()
	var aim: Vector3 = _ball() + heading * (DOUBLE_SNAP_LEAD if _double_snap else LEAD)
	# The edge that rises: ahead of a rolling ball, to the side of a slow one.
	_side = heading.cross(Vector3.UP).normalized() if heading.length() > 1.0 else Vector3.RIGHT
	if _strafe < 0.0:
		_side = -_side
	var player = _player()
	if player != null and player.speed_tier() >= RIDE_TIER:
		_side = heading.normalized()
	if heading.length() > 1.0:
		_kicker_dir = heading.normalized()
	elif _to_ball.length() > 0.1:
		_kicker_dir = Vector3(-_to_ball.x, 0.0, -_to_ball.z).normalized()
	else:
		_kicker_dir = Vector3.FORWARD
	if _double_snap:
		double_snaps += 1
	var ring := _seat_strike(Telegraph.ring(world_root, terrain, Threat.Type.INSTANT, aim, grown(PLATE_RADIUS), 2.0, Palette.HAZARD, true))
	ring.warn_seconds = warn_seconds
	_fold_t = 0.0
	_plate_at = ring.center + Vector3.UP * 0.1
	if _plate != null:
		_plate.top_level = true
		_plate.scale = Vector3.ONE * mark_size
		_plate.global_position = _plate_at
		_show_plate()
	if world_root != null and is_inside_tree():
		FxLibrary.burst(world_root, "slam_dust", ring.center + Vector3.UP * 0.1, 10)
	return ring


func _go_live() -> void:
	if world_root != null and is_inside_tree() and _plate != null:
		FxLibrary.burst(world_root, "brass_spark", _plate.global_position + Vector3.UP * 0.4, 10)
		FxLibrary.burst(world_root, "slam_dust", _plate.global_position, 8)
	if _turbo_used:
		broken_by = "jump"
		return
	if _ride_up():
		return
	var ring := telegraph()
	var player = _player()
	if ring != null and player != null and ring.contains(_real_ball()) and player.state.on_floor() and player.speed_tier() < RIDE_TIER:
		_fling(player)


func _live(_delta: float) -> bool:
	if _turbo_used:
		return false
	_ride_up()
	return true


func _step_counter(delta: float, tick_dt: float) -> void:
	super(delta, tick_dt)
	if not _stands:
		return
	_ride_up()
	if not recovering():
		_stands = false
		_fold_plate()


# The plate is up and any rolling ball may use it.
func is_ramp() -> bool:
	return _stands


# Which way a ball has to roll to go up the plate.
func up_way() -> Vector3:
	return _kicker_dir if _steep else _side


func _fling(player) -> void:
	flings += 1
	hit_player.emit(FLING_DAMAGE, Vector3.ZERO)
	player.crowd_control(String(row["mechanic"]), (Vector3.UP * FLING_UP + _side * FLING_SIDE) / maxf(get_physics_process_delta_time(), 0.001), false)


# A rolling ball on the standing plate goes up it, once.
func _ride_up() -> bool:
	var player = _player()
	if _rode or player == null or player.speed_tier() < RIDE_TIER or not player.state.on_floor():
		return false
	var off: Vector3 = _real_ball() - _plate_at
	if absf(off.y) > PLATE_HIGH or Vector2(off.x, off.z).length() > grown(PLATE_RADIUS):
		return false
	var way: Vector3 = player.planar_velocity().normalized()
	if way.dot(up_way()) < RIDE_FROM:
		return false
	_rode = true
	_ride(way * RIDE_KICK, DOUBLE_SNAP_RIDE_UP if _steep else RIDE_UP)
	return true


func _on_player_jumped(_air: bool) -> void:
	if not _double_snap or _turbo_used or _dead:
		return
	var ring := telegraph()
	if ring == null:
		return
	var ball := _real_ball()
	var flat := Vector2(ball.x - ring.center.x, ball.z - ring.center.z).length()
	if flat > grown(PLATE_RADIUS) + 1.5 or ball.y - ring.center.y > 4.5:
		return
	if phase == Phase.LIVE or (phase == Phase.WARN and _t >= warn_seconds - DOUBLE_SNAP_JUMP_GRACE):
		_turbo_launch()
		broken_by = "jump"


func _turbo_launch() -> void:
	if _turbo_used:
		return
	_turbo_used = true
	turbo_launches += 1
	rides += 1
	var player = _player()
	if player != null:
		var vel: Vector3 = player.planar_velocity()
		var dir := vel.normalized() if vel.length() > 0.5 else _kicker_dir
		var cur_vel: Vector3 = player.state.velocity
		var cur_planar := Vector2(cur_vel.x, cur_vel.z).length()
		var cruise: float = player.tuning.f("cruise") if player.get("tuning") != null else 14.0
		var blazing_floor := cruise * SpeedTier.MULTIPLES[SpeedTier.BLAZING] + 0.5
		var target_speed := maxf(cur_planar + TURBO_KICK, blazing_floor)
		var launch_vel := Vector3(dir.x * target_speed, maxf(cur_vel.y, 0.0) + TURBO_UP, dir.z * target_speed)
		player.set_velocity_now(launch_vel, "launched")
		player.state.velocity = launch_vel
		player.state.tier = SpeedTier.BLAZING
	if world_root != null and is_inside_tree():
		FxLibrary.burst(world_root, "brass_spark", _real_ball(), 16)
		FxLibrary.burst(world_root, "steam_puff", _plate.global_position if _plate != null else global_position, 10)
	if fleet != null:
		fleet.discover("flap_ride", _real_ball())


func _ride(kick: Vector3, up: float) -> void:
	rides += 1
	var step := get_physics_process_delta_time()
	if step > 0.0:
		_player().add_external_accel((Vector3.UP * up + kick) / step)
	if fleet != null:
		fleet.discover("flap_ride", _real_ball())


func _on_end() -> void:
	_stands = phase == Phase.LIVE and not _turbo_used and not is_dead()
	if _stands:
		recover_left = STANDS_S
	_double_snap = false
	_ratchet_sparked = false
	_turbo_used = false
	warn_seconds = PRIMARY_WARN
	if not _stands:
		_fold_plate()


func _fold_plate() -> void:
	if _plate != null:
		_plate.top_level = false
		_plate.position = Vector3(0.0, CREW_HALF + 0.4, -0.4)
		_plate.rotation = Vector3.ZERO
		_plate.scale = Vector3.ONE * 0.4
		_fold_t = FOLD_S if EnemyMotion.motion_scale > 0.0 and _plate.visible else 0.0
		_show_plate()


func part_apart() -> Node3D:
	return _plate if is_instance_valid(_plate) and _plate.top_level else null


func _exit_tree() -> void:
	if is_instance_valid(_jump_bus) and _jump_bus.jumped.is_connected(_on_player_jumped):
		_jump_bus.jumped.disconnect(_on_player_jumped)
	super._exit_tree()


func _pose() -> void:
	if _plate == null:
		return
	_laid.step(_plate.top_level, _real_ball(), get_physics_process_delta_time())
	if not _plate.top_level:
		if _fold_t > 0.0:
			_fold_t = maxf(0.0, _fold_t - get_physics_process_delta_time())
			var r := _fold_t / FOLD_S
			var eased := r * r
			_plate.position = Vector3(0.0, CREW_HALF + 0.4 + 0.35 * eased, -0.4 - 0.55 * eased)
			_plate.rotation = Vector3(-0.45 * eased, 0.0, 0.0)
			_plate.scale = Vector3.ONE * lerpf(0.4, 0.72, eased)
			_show_plate()
		return
	var tilt := 0.0
	if _stands:
		return
	if _double_snap:
		if phase == Phase.WARN:
			var d := clampf(_t / DEPLOY_S, 0.0, 1.0)
			var settle := 1.0 - pow(1.0 - d, 3.0)
			_plate.scale = Vector3.ONE * mark_size * lerpf(0.65, 1.0, settle)
			var u := clampf(_t / maxf(warn_seconds, 0.001), 0.0, 1.0)
			if u < 0.45:
				var a := u / 0.45
				tilt = 0.26 * (a * a * (3.0 - 2.0 * a))
			elif u < 0.55:
				tilt = 0.26
			else:
				if not _ratchet_sparked and world_root != null and is_inside_tree():
					_ratchet_sparked = true
					FxLibrary.burst(world_root, "brass_spark", _plate.global_position + Vector3.UP * 0.3, 8)
				var b := (u - 0.55) / 0.45
				tilt = lerpf(0.26, 0.56, b * b * (3.0 - 2.0 * b))
		elif phase == Phase.LIVE:
			_plate.scale = Vector3.ONE * mark_size
			var k := clampf(_t / KICK_S, 0.0, 1.0)
			tilt = lerpf(0.56, 0.92, 1.0 - pow(1.0 - k, 3.0))
		_plate.rotation = Vector3.ZERO
		_plate.rotate(_kicker_dir.cross(Vector3.UP).normalized() if _kicker_dir.length() > 0.1 else Vector3.RIGHT, tilt)
		return
	if phase == Phase.WARN:
		var d := clampf(_t / DEPLOY_S, 0.0, 1.0)
		var settle := 1.0 - pow(1.0 - d, 3.0)
		_plate.scale = Vector3.ONE * mark_size * lerpf(0.65, 1.0, settle)
		var u := clampf(_t / warn_seconds, 0.0, 1.0)
		tilt = 0.28 * (u * u * (3.0 - 2.0 * u))
	elif phase == Phase.LIVE:
		_plate.scale = Vector3.ONE * mark_size
		var k := clampf(_t / KICK_S, 0.0, 1.0)
		tilt = lerpf(0.28, 0.65, 1.0 - pow(1.0 - k, 3.0))
	_plate.rotation = Vector3(0.0, 0.0, 0.0)
	_plate.rotate(_side.cross(Vector3.UP).normalized() if _side.length() > 0.1 else Vector3.FORWARD, tilt)
