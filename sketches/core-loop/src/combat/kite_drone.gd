extends "res://src/combat/creature_counter.gd"

const SpeedTier := preload("res://src/movement/speed_tier.gd")
const IslandEdge := preload("res://src/combat/island_edge.gd")
const RosterHighdraft := preload("res://src/combat/roster_highdraft.gd")
const SwingArc := preload("res://src/combat/swing_arc.gd")

const HOVER := 6.0
const CLIMB := 4.0
# How far it carries up a ball that hangs from it.
const CARRY_UP := 8.0
# Above that it sinks, slowly enough that the line never jerks.
const CARRY_SINK := 3.0
const DIVE := 0.7
const LANDS_UP_M := 0.5
const MARK_RADIUS := 2.4
const MARK_REACH := 2.0
const AIR_MIN := 2.0
const AIR_BAND := 5.0
const DIVE_DAMAGE := 9.0
const BAT_KICK := 12.0
const HP := 70.0
const RETARGET := 2.0
const THERMAL_REACH := 40.0
const RIDE_ABOVE := 11.0
const CIRCLE := 2.5
const CIRCLE_RATE := 1.2
const AIR_REACH := 2.6
const AIR_RAM_SPEED := 5.0
const AIR_CLEAR := 2.0
const GAP_REACH := 40.0
const GAP_OUT := 6.0
const RIM_DROP := 4.0
const DROP_KICK := 8.0
const FLING := 4.0
const PRIMARY_WARN := 0.9
const PRIMARY_LIVE := DIVE + 0.3
const SWOOP_WARN := 0.9
const SWOOP_LIVE := 1.0
const SWOOP_LENGTH := 26.0
const SWOOP_WIDTH := 4.2
# It dips from its hover to just over a ball on the ground, and meets one this far before and behind its middle.
const SWOOP_DIP := 4.6
const SWOOP_REACH := 2.6
const SWOOP_DAMAGE := 7.0
const SLIPSTREAM_DURATION := 3.0
const SLIPSTREAM_LIFT := 14.0
const SLIPSTREAM_PUSH := 48.0
const SLIPSTREAM_TOP := 32.0
const SLIPSTREAM_HOP := 4.5

var dives := 0
var batted := 0
var swoops := 0
var slipstream_rides := 0
var slipstream_active := false
var slipstream_left := 0.0
var slipstream_origin := Vector3.ZERO
var slipstream_dir := Vector3.FORWARD
var slipstream_carry_m := 0.0
var next_attack := ""
var ride_at := Vector3.ZERO
var ride_y := INF
var riding := ""
var _retarget := 0.0
# The lowest it has been with the ball hanging from it. INF again once the ball has landed.
var _bitten_y := INF
var _orbit := 0.0
var _dive_from := Vector3.ZERO
var _landed := false
var _swoop := false
var _swoop_from := Vector3.ZERO
var _swoop_to := Vector3.ZERO
var _swoop_dir := Vector3.FORWARD
var _swoop_hit := false
# A wall stopped this flight.
var _walled := false
var _swoop_ridden := false
var _wake_mesh: Node3D = null
var _windup_rig: Skeleton3D
var _wing_bones: Array[int] = []
var _paw_bones: Array[int] = []
var _chin: MeshInstance3D
var _pose_clock := 0.0
var bank := 0.0
var _pullout := false
var _tails: Forge.Assembly
var _beacon: StandardMaterial3D


func _configure(threat: float) -> void:
	_set_health(HP * threat)
	scrap_value = 4
	weight = 0.7
	walk_speed = 6.0
	keep_near = 6.0
	keep_far = 16.0
	attack_range = 30.0
	warn_seconds = PRIMARY_WARN
	live_seconds = PRIMARY_LIVE
	rest_seconds = 3.0
	interruptible = false


func _build_tool() -> void:
	if EnemyClips.has_machine(kind):
		_crew.free()
		_crew = null
		machine = EnemyClips.stand_machine(kind, _visual_parent(), -half_height, PI)
		return
	var parts := _parts()
	if not parts.is_empty():
		_crew.free()
		_crew = null
		_base_color = Color.WHITE
		_material.albedo_color = _base_color
		_material.vertex_color_use_as_albedo = true
		Palette.surface_grain(_material)
		_windup_rig = parts.rig.instantiate() as Skeleton3D
		_visual_parent().add_child(_windup_rig)
		for bone_name in ["KiteWingLeft", "KiteWingRight"]:
			_wing_bones.append(_windup_rig.find_bone(bone_name))
		for bone_name in ["KitePawLeft", "KitePawRight"]:
			_paw_bones.append(_windup_rig.find_bone(bone_name))
		for part in parts.meshes:
			var mi := MeshInstance3D.new()
			mi.name = part.name
			mi.mesh = part.mesh
			mi.transform = part.xform
			_visual_parent().add_child(mi)
			if part.skin != null:
				mi.skin = part.skin
				mi.skeleton = mi.get_path_to(_windup_rig)
			for surface in part.flashes:
				Palette.override_surface(mi, surface, _material)
			if part.name == "DiveChin":
				_chin = mi
				_beacon = mi.get_active_material(0).duplicate() as StandardMaterial3D
				_beacon.emission = Palette.SODIUM
				Palette.override_surface(mi, 0, _beacon)
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = preload("res://src/core/craft_prop_meshes.gd").bevel_prop_box(Vector3.ONE)
		batch.instance_count = 4
		_tails = Forge.Assembly.new(batch)
		_tails.name = "SailTails"
		_tails.material_override = Palette.solid(Palette.AMBER, 0.0, false)
		_tails.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_visual_parent().add_child(_tails)
		_pose()
		return
	_box(Vector3(3.2, 0.12, 0.7), Palette.CHARCOAL, Vector3(0.0, CREW_HALF + 0.4, 0.0), 0.0, _crew)
	_cylinder(0.5, 0.9, Palette.RUST, Vector3(0.0, CREW_HALF + 0.1, 0.0), 0.0, _crew)


static func _parts() -> Dictionary:
	return EnemyModelKit.rigged_parts("res://assets/models/world_three/enemy_kite_drone.glb", "kite_drone", {
		"bake_parents": true,
	})


func _reset_tool_for_pool() -> void:
	bank = 0.0
	_pose_clock = 0.0
	_pullout = false
	if _beacon != null:
		_beacon.emission_enabled = false


func _trail(index: int, side: float, sail: Basis, motion: float) -> void:
	var tip := Vector3.UP * 1.5 + sail * Vector3(side * 1.56, 0.0, 0.02)
	for segment in 2:
		var wave := sin(_pose_clock * 17.0 + side - segment * 1.25)
		var bend := -0.58 + wave * motion * (0.28 + segment * 0.32)
		var cloth := sail * Basis(Vector3.UP, -side * 0.52) * Basis(Vector3.RIGHT, bend)
		var span := -cloth.z * 0.52
		var strip := cloth * Basis.from_scale(Vector3(0.19 - segment * 0.06, 0.035, 0.53))
		_tails.place(index * 2 + segment, Transform3D(strip, tip + span * 0.5))
		tip += span


func _pose() -> void:
	if machine != null:
		# It stands turned about in its body.
		machine.set(&"bank", -bank)
		return
	if _windup_rig == null:
		return
	var tension := 0.0
	if phase == Phase.WARN:
		tension = windup_run()
	elif phase == Phase.LIVE:
		tension = 1.0
	var motion := _creature_motion()
	var spring := 0.0
	if phase == Phase.ROAM and _pullout:
		spring = cos(_t * 15.0) * (1.0 - smoothstep(0.0, 0.55, _t))
	var load := smoothstep(0.0, 1.0, tension) + spring
	var pitch := Basis(Vector3.RIGHT, load * motion * 0.64)
	var fold := 5.0 * tension + 22.0 * load * motion
	if phase == Phase.ROAM:
		fold += 6.5 * sin(_pose_clock * 4.2) * motion * (1.0 - spring)
	elif phase == Phase.LIVE:
		fold += 2.5 * sin(_pose_clock * 26.0) * motion
	var inverse := _windup_rig.basis.inverse()
	for i in _wing_bones.size():
		var rest := _windup_rig.get_bone_rest(_wing_bones[i])
		var side := -1.0 if i == 0 else 1.0
		var sail := Basis(Vector3.BACK, bank * motion + side * deg_to_rad(fold)) * pitch
		_trail(i, side, sail, motion)
		var tilt := inverse * sail * _windup_rig.basis
		_windup_rig.set_bone_pose_rotation(_wing_bones[i],
			(tilt * rest.basis).get_rotation_quaternion())
	for bone in _paw_bones:
		var rest := _windup_rig.get_bone_rest(bone)
		_windup_rig.set_bone_pose_position(bone,
			rest.origin + _windup_rig.basis.inverse() * Vector3(0.0, 0.08, -0.08) * tension)
	if _chin != null:
		_chin.rotation.x = deg_to_rad(12.0 * tension + 19.0 * motion * load)
		var lit := phase == Phase.WARN and tension > 0.0
		if _beacon.emission_enabled != lit:
			_beacon.emission_enabled = lit
		if lit:
			_beacon.emission_energy_multiplier = FlashGuard.spike(0.0, 2.8) * tension * tension


func _wants_attack(to_ball: Vector3) -> bool:
	return to_ball.length() <= attack_range


func _use_swoop(_to_ball: Vector3) -> bool:
	if next_attack == "slipstream":
		return true
	if next_attack == "dive":
		return false
	var player = _player()
	if player == null or player.kit.hooked:
		return false
	var ball := _real_ball()
	var crossing_gap: bool = player.kit.gliding \
		or (terrain != null and not player.state.grounded and ball.y - Telegraph.ground_under(terrain, ball) >= 6.0)
	return dives > swoops and crossing_gap


func attack_lead(to_ball: Vector3) -> float:
	return SWOOP_WARN if _use_swoop(to_ball) else PRIMARY_WARN + DIVE


func _commit(to_ball: Vector3) -> Node3D:
	var is_swoop := _use_swoop(to_ball)
	_swoop = is_swoop
	_walled = false
	next_attack = ""
	if is_swoop:
		warn_seconds = SWOOP_WARN
		live_seconds = SWOOP_LIVE
		var flat := Vector3(to_ball.x, 0.0, to_ball.z)
		_swoop_dir = flat.normalized() if flat.length() > 0.1 else Vector3.FORWARD
		_facing(_swoop_dir)
		_swoop_from = global_position
		_swoop_to = _swoop_from + _swoop_dir * SWOOP_LENGTH
		_swoop_hit = false
		var lane := _commit_lane(Threat.Type.LANE, global_position, _swoop_dir, SWOOP_LENGTH, SWOOP_WIDTH, 4.0) as Telegraph
		lane.body_mps = SWOOP_LENGTH / SWOOP_LIVE
		lane.run_body(0.0, SWOOP_REACH)
		return lane
	warn_seconds = PRIMARY_WARN
	live_seconds = PRIMARY_LIVE
	var landing: Vector3 = _ball() + target.planar_velocity() * (DIVE + warn_seconds)
	_facing(to_ball)
	var swing: Vector3 = SwingArc.forecast(_player(), DIVE + warn_seconds)
	if swing != Vector3.INF:
		landing = swing
		var ground: float = terrain.height(landing.x, landing.z) if terrain != null else 0.0
		if landing.y - ground > AIR_MIN:
			_clear_telegraph()
			_telegraph = Telegraph.aerial_ring(world_root, terrain, Threat.Type.INSTANT,
				landing - Vector3.UP * AIR_BAND * 0.5, grown(MARK_RADIUS), AIR_BAND)
			_facts_begin(_telegraph)
			return _telegraph
	return _seat_strike(Telegraph.ring(world_root, terrain, Threat.Type.INSTANT, landing, grown(MARK_RADIUS), MARK_REACH, Palette.HAZARD, true))


# The mark fills until the dive lands, not until it starts.
func _warn_progress() -> float:
	return super() if _swoop else _t / (warn_seconds + DIVE)


func _fitting_charge() -> float:
	return windup_run() if phase == Phase.WARN else 0.0


func _go_live() -> void:
	if _swoop:
		swoops += 1
		_swoop_from = global_position
		_swoop_to = _swoop_from + _swoop_dir * SWOOP_LENGTH
		_swoop_hit = false
		_start_slipstream(_swoop_from, _swoop_dir)
		return
	dives += 1
	# The hover keeps tracking altitude throughout the warning.
	_dive_from = global_position
	_landed = false


func _fly_to(goal: Vector3, delta: float) -> void:
	# A blocked dive must not make up the missing distance in one tick.
	var stride := attack_range / DIVE * minf(delta, get_physics_process_delta_time())
	if not _walled:
		global_position = _short_of_built(global_position, flight_endpoint(global_position, global_position.move_toward(goal, stride)))


func _live(delta: float) -> bool:
	var ring := telegraph()
	if ring == null:
		return false
	if _swoop:
		var frac := clampf(_t / maxf(SWOOP_LIVE, 0.05), 0.0, 1.0)
		var pos := _swoop_from.lerp(_swoop_to, frac)
		pos.y -= sin(frac * PI) * SWOOP_DIP
		_fly_to(pos, delta)
		var lane := ring as Telegraph
		var along := (global_position - lane.center).dot(lane.dir)
		lane.run_body(along, SWOOP_REACH)
		var player = _player()
		var ball := _real_ball()
		if not _swoop_hit and player != null and player.state.grounded \
				and player.speed_tier() < SpeedTier.CRUISE and ring.contains(ball) \
				and absf((ball - lane.center).dot(lane.dir) - along) <= SWOOP_REACH and absf(ball.y - global_position.y) <= 3.0 and _met(global_position, ball).is_empty():
			_swoop_hit = true
			hit_player.emit(SWOOP_DAMAGE, _swoop_dir * 4.0 + Vector3.UP * 5.0)
		return _t < SWOOP_LIVE
	if _t < DIVE:
		ring.set_progress((warn_seconds + _t) / (warn_seconds + DIVE))
		_fly_to(_dive_from.lerp(_dive_goal(ring), _t / DIVE), delta)
		return true
	if not _landed:
		_fly_to(_dive_goal(ring), delta)
		_landed = true
		ring.set_progress(1.0)
		var ball := _real_ball()
		if ring.contains(ball) and _met(global_position, ball).is_empty():
			var dir := ball - global_position
			dir.y = 0.0
			dir = dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD
			hit_player.emit(DIVE_DAMAGE, dir * 6.0 + Vector3.UP * 3.0)
		elif fleet != null:
			fleet.discover("thermal_dive", ball)
	return false


func _on_end() -> void:
	_pullout = phase == Phase.LIVE
	_swoop = false
	warn_seconds = PRIMARY_WARN
	live_seconds = PRIMARY_LIVE


func _start_slipstream(origin: Vector3, dir: Vector3) -> void:
	_clear_wake()
	slipstream_active = true
	_sync_step_rate()
	slipstream_left = SLIPSTREAM_DURATION
	slipstream_origin = origin
	slipstream_dir = dir
	slipstream_carry_m = 0.0
	_swoop_ridden = false
	if world_root != null:
		var ribbon := Node3D.new()
		ribbon.name = "SlipstreamWake"
		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(SWOOP_WIDTH * 0.8, 0.35, SWOOP_LENGTH)
		mesh.mesh = box
		var wake_mat := Palette.unshaded(Color(Palette.ICE, 0.28))
		Palette.surface_grain(wake_mat)
		mesh.material_override = wake_mat
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ribbon.add_child(mesh)
		world_root.add_child(ribbon)
		ribbon.global_position = origin + dir * (SWOOP_LENGTH * 0.5)
		ribbon.global_basis = Basis.looking_at(dir, Vector3.UP)
		_wake_mesh = ribbon


func _step_slipstream(delta: float) -> void:
	if not slipstream_active:
		return
	slipstream_left -= delta
	if slipstream_left <= 0.0:
		_clear_wake()
		return
	var player = _player()
	if player == null:
		return
	var ball := _real_ball()
	var rel := ball - slipstream_origin
	var along := Vector3(rel.x, 0.0, rel.z).dot(slipstream_dir)
	var side := slipstream_dir.cross(Vector3.UP).normalized()
	var lateral := absf(Vector3(rel.x, 0.0, rel.z).dot(side))
	var dy := ball.y - slipstream_origin.y
	if along < -2.0 or along > SWOOP_LENGTH + 2.0 or lateral > SWOOP_WIDTH * 0.85 or dy < -6.0 or dy > 10.0:
		return
	if player.state.grounded or player.kit.hooked or player.planar_velocity().dot(slipstream_dir) < 2.0:
		return
	if not _swoop_ridden:
		_swoop_ridden = true
		slipstream_rides += 1
		player.shove(Vector3.UP * SLIPSTREAM_HOP)
		if fleet != null:
			fleet.discover("thermal_dive", ball)
	player.carry(slipstream_dir, SLIPSTREAM_TOP, SLIPSTREAM_PUSH, delta)
	player.add_external_accel(Vector3.UP * SLIPSTREAM_LIFT)
	slipstream_carry_m += maxf(0.0, player.planar_velocity().dot(slipstream_dir)) * delta


func _clear_wake() -> void:
	slipstream_active = false
	slipstream_left = 0.0
	if is_instance_valid(_wake_mesh):
		_wake_mesh.queue_free()
	_wake_mesh = null


func _exit_tree() -> void:
	_clear_wake()
	super._exit_tree()


# Stop at the first contact along a committed dive or swoop.
func flight_endpoint(from: Vector3, to: Vector3) -> Vector3:
	var ball := _real_ball()
	var spine := Vector3.UP * maxf(half_height - radius, 0.0)
	var nearest := Geometry3D.get_closest_point_to_segment(from, ball - spine, ball + spine)
	if (to - from).dot(from - nearest) >= 0.0:
		return to
	# A blocked dive can have a clear destination on the far side of the ball.
	var stop := to
	if not _touching(stop, ball):
		var pair := Geometry3D.get_closest_points_between_segments(from - ball, to - ball, -spine, spine)
		var gap := pair[0].distance_to(pair[1])
		var reach := Tuning.RADIUS + radius
		if gap >= reach or is_equal_approx(gap, reach):
			return to
		stop = ball + pair[0]
	if _touching(from, ball):
		return from
	var clear := 0.0
	var blocked := 1.0
	for i in 15:
		var mid := (clear + blocked) * 0.5
		if _touching(from.lerp(stop, mid), ball):
			blocked = mid
		else:
			clear = mid
	return from.lerp(stop, clear)


# It flies into no wall and through no floor. What stands between it and the ball when it lands keeps the ball safe.
func _short_of_built(from: Vector3, to: Vector3) -> Vector3:
	var way := (to - from).normalized()
	if way == Vector3.ZERO:
		return to
	var hit := _met(from, to + way * radius)
	if hit.is_empty():
		return to
	var at: Vector3 = hit["position"]
	var up: Vector3 = hit["normal"]
	if up.y < WALL_UP:
		_walled = true
		return from + way * maxf(from.distance_to(at) - radius, 0.0)
	return to if to.y >= at.y + LANDS_UP_M else Vector3(to.x, minf(from.y, at.y + LANDS_UP_M), to.z)


func _touching(at: Vector3, ball: Vector3) -> bool:
	var spine := maxf(half_height - radius, 0.0)
	var offset := ball - at
	var along := clampf(offset.y, -spine, spine)
	var gap := Vector3(offset.x, offset.y - along, offset.z).length()
	return gap < Tuning.RADIUS + radius


func _dive_goal(ring: Node3D) -> Vector3:
	return ring.center + Vector3.UP * (ring.reach_up * 0.5 if ring.aerial else LANDS_UP_M)


func _diving() -> bool:
	return phase == Phase.LIVE and not _landed


func _step_counter(delta: float, tick_dt: float) -> void:
	super(delta, tick_dt)
	_step_slipstream(tick_dt)
	if _dead or not _in_play() or target == null:
		return
	if _retarget <= 0.0:
		_retarget = RETARGET
		_pick_ride()
	_watch_air_ram()


func _pick_ride() -> void:
	var ball := _real_ball()
	var under: float = terrain.height(ball.x, ball.z) if terrain != null else ball.y
	if RosterHighdraft.grown(self):
		var rim := IslandEdge.nearest_rim(terrain, ball, GAP_REACH, RIM_DROP)
		if not rim.is_empty():
			riding = "gap"
			ride_at = (rim["at"] as Vector3) + (rim["dir"] as Vector3) * GAP_OUT
			ride_y = (rim["at"] as Vector3).y + RIDE_ABOVE
			return
	var best := {}
	var best_d := THERMAL_REACH
	for spec in _thermals():
		var at: Vector2 = spec["at"]
		var d := Vector2(ball.x, ball.z).distance_to(at)
		if d <= best_d:
			best_d = d
			best = spec
	if best.is_empty():
		riding = ""
		ride_y = INF
		return
	var at: Vector2 = best["at"]
	var base: float = terrain.height(at.x, at.y) if terrain != null else 0.0
	riding = "thermal"
	ride_at = Vector3(at.x, base, at.y)
	ride_y = clampf(under + RIDE_ABOVE, base + 4.0, base + float(best["height"]) - 2.0)


func _thermals() -> Array:
	var out := []
	if terrain == null:
		return out
	var source = terrain if terrain.has_method("map") else (terrain.get("ctx").terrain if terrain.get("ctx") != null else null)
	if source == null or not source.has_method("map"):
		return out
	var m = source.map()
	if m == null or m.get("contraptions") == null:
		return out
	for spec in m.contraptions:
		if String(spec.get("kind", "")) == "thermal" and spec.get("at") is Vector2:
			out.append(spec)
	return out


func _watch_air_ram() -> void:
	var player = _player()
	if player == null or phase == Phase.LIVE or player.state.grounded:
		return
	if _real_ball().distance_to(global_position) > AIR_REACH or player.state.velocity.length() < AIR_RAM_SPEED:
		return
	if terrain != null and global_position.y - terrain.height(global_position.x, global_position.z) < AIR_CLEAR:
		return
	last_damage_source = "air_ram"
	if RosterHighdraft.grown(self) and riding == "gap":
		var heading: Vector3 = player.planar_velocity()
		heading = heading.normalized() if heading.length() > 0.1 else Vector3.ZERO
		var tick := 1.0 / float(Engine.physics_ticks_per_second)
		player.add_external_accel((Vector3.DOWN * DROP_KICK + heading * FLING) / tick)
	if fleet != null:
		fleet.discover("thermal_dive", global_position)
	take_damage(hp + 1.0)


func on_struck(kind: String, _part: String, _result: Dictionary) -> void:
	if _gait != null:
		_gait.flinch(_react_direction, 1.1)
	if kind == "ram" and _diving() and _player().speed_tier() >= SpeedTier.CRUISE:
		batted += 1
		broken_by = "batted"
		knock(Vector3.UP + (_dive_from - global_position).normalized(), BAT_KICK)
	elif kind != "ram" and kind != "slam" and not _diving() and fleet != null:
		fleet.discover("thermal_dive", global_position)


func _needs_active_physics() -> bool:
	return slipstream_active or super._needs_active_physics()


func _needs_airborne_wake() -> bool:
	return false


func _ball_hangs() -> bool:
	if _player() == null:
		return false
	if _player().state.grounded:
		_bitten_y = INF
		return false
	return _player().kit.hooked and _player().kit.anchor_body == self


func _move_body(delta: float, desired: Vector3) -> void:
	if lod_tier != LodTier.FAR:
		_retarget -= delta
		if _creature_motion() > 0.0:
			_pose_clock += delta
	var horizontal := Vector3(_knock.x, 0.0, _knock.z)
	if horizontal.length() < 1.0:
		horizontal = desired
	if ride_y != INF and phase == Phase.ROAM and not stunned() and horizontal == desired:
		_orbit += CIRCLE_RATE * delta
		var goal := ride_at + Vector3(cos(_orbit), 0.0, sin(_orbit)) * CIRCLE - global_position
		goal.y = 0.0
		horizontal = goal.normalized() * minf(walk_speed, goal.length() / maxf(delta, 0.001)) if goal.length() > 0.05 else Vector3.ZERO
	var climb := CLIMB
	if _diving():
		velocity = Vector3.ZERO
	else:
		var ground: float = terrain.height(global_position.x, global_position.z) if terrain != null else 0.0
		var ball_y := _ball().y if target != null else ground
		var height := maxf(ground + 2.0, ball_y + HOVER) if ride_y == INF else ride_y
		# It flies above the ball and the ball hangs from it, so each would lift the other without end. One lift, and the
		# next only after the ball has landed.
		var hanging := _ball_hangs()
		if hanging:
			_bitten_y = minf(_bitten_y, global_position.y)
			height = maxf(ground + 2.0, minf(height, _bitten_y + CARRY_UP))
		var ascent := clampf((height - global_position.y) * CLIMB, -attack_range / DIVE, attack_range / DIVE)
		if hanging:
			ascent = maxf(ascent, -CARRY_SINK)
		velocity = Vector3(horizontal.x, ascent, horizontal.z)
		if _knock.y > 0.0:
			velocity.y = _knock.y
			climb = 0.0
		_knock.y = 0.0
	var crosswind := clampf(velocity.dot(global_basis.x) / walk_speed, -1.0, 1.0)
	bank = lerpf(bank, -0.42 * crosswind, 1.0 - exp(-12.0 * delta))
	_move_hover(delta, climb)
	if _lod_physics_paused and not _lod_manual_tick and lod_tier != LodTier.FAR and target != null and _in_play():
		_watch_air_ram()
