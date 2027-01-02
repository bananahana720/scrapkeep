extends "res://src/combat/creature_counter.gd"

# It digs its way under the ball and snaps shut on the second. A standing or slow ball is hurt and thrown
# up: the jaw adds lift and leaves the way the ball is going alone. A rolling ball is
# already past, the jaw shuts on nothing right behind it and is stuck, and a hook pulls it out like a tooth.
# All jaws share one turn at the ball: one warns at a time, and after a throw none does for a while.

const FloorRule := preload("res://src/combat/floor_rule.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const EnemyBossCraft := preload("res://src/presentation/craft/enemy_boss_craft.gd")
const PropMotionRig := preload("res://src/presentation/prop_motion_rig.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const PitJawRig := preload("res://src/combat/pit_jaw_rig.gd")
const Spoil := preload("res://src/combat/burrower_spoil.gd")
const MachineDin := preload("res://src/combat/machine_din.gd")
const LaidPart := preload("res://src/combat/laid_part.gd")

const JAW_RADIUS := 2.4
const LEAD := 0.7
const BITE_DAMAGE := 6.0
const THROW_UP_M := 5.8
const TURN := &"jaw_turn"
# Whoever is in this group says with `holds(at)` where no jaw digs in.
const KEEPS_OFF := &"keeps_jaws_off"
const ALONE_S := 4.0
# How far behind a rolling ball the middle of the mark lies, on top of the jaw's own radius.
const BEHIND := 1.2
# The mark has to lie about as high as the ball, or the jaw would bite over an edge.
const STEP := 1.5
# Shares of the warning: under the floor, on the way, up again.
const DIVE := Vector2(0.0, 0.12)
const TRAVEL := Vector2(0.06, 0.56)
const RISE := Vector2(0.52, 0.68)
const SINK := 1.35
const SHUT_S := 0.2
const STUCK_S := 2.0
const STUCK_TILT := 0.2
const TIPPED := 0.94
const DUST_EVERY := 0.6
# While the thrown ball is up the jaw digs itself off the place it comes down on.
const LEAVE_S := 0.75
# A fast ball is forty metres on before the jaw is free: loud enough to be heard there.
const RATTLE_DB := 5.0
# The machine is solid again once the ball is this far from its middle over the ground: a ball it threw up
# comes down on the floor, not on a lid.
const CLEAR := 4.4
const HP := 40.0
const PRIMARY_WARN := 1.0
const PRIMARY_LIVE := 0.5
const JAW_SPREAD := 0.06
const JAW_GAPE := 0.6
const SPIT_WARN := 1.0
const SPIT_LIVE := 0.70
const SPIT_RADIUS := 3.2
const SPIT_DAMAGE := 9.0
const SPIT_SHOVE := 5.0
const BENCH_SKIP_LIFT := 26.0
const CANNON_RADIUS := 3.2
# It holds its load down with shut jaws, then flings it.
const SPIT_POSES := {"notice": "release", "gather": "release", "windup": "clench", "release": "clench", "strike": "fling", "spent": "rest"}
const BODY := "res://assets/models/world_two/enemy_pit_jaw.glb"

var bitten := 0
var slam_kills := 0
var spits := 0
var cannon_launches := 0
var clenched := false
var next_attack := ""
var last_cannon_launch := {}
var stuck := 0
var _shut := false
var _missed := false
var _flush := false
var _dug_from := Vector3.ZERO
var _threw := false
var _leave_to := Vector3.ZERO
var _leave_t := INF
var _depth := 0.0
var _spoil: Spoil
var _spring_spit := false
var _jaw: Node3D
var _lips: Array[Node3D] = []
var _laid: LaidPart
var _jaw_rest := Vector3.ZERO
var _jaw_set := Vector3.ZERO
var _jaw_rig: PropMotionRig
var _pose_clock := 0.0
var _hardware: PitJawRig
var _din := MachineDin.new(self)

func setup(target_ref, terrain_ref, root_ref, live_ref: Callable, threat: float, spec_ref := {}) -> void:
	super(target_ref, terrain_ref, root_ref, live_ref, threat, spec_ref)
	if _reaction_bus != null:
		_reaction_bus.slammed.connect(_on_slammed)
	if _spoil == null:
		_spoil = Spoil.new(self)
	_shut = false
	_missed = false
	_depth = 0.0
	_set_flush(false)


func _configure(threat: float) -> void:
	_set_health(HP * threat)
	scrap_value = 4
	# Light enough that a rolling ball goes on over it (player_ball.gd _can_bowl).
	weight = 0.6
	warn_seconds = 1.0
	live_seconds = PRIMARY_LIVE
	rest_seconds = 4.0
	attack_range = 20.0


func _build_tool() -> void:
	if EnemyClips.has_machine(kind):
		_crew.free()
		_crew = null
		machine = EnemyClips.stand_machine(kind, _visual_parent(), -half_height, PI)
		# Bare: only the place of the jaw in an attack. The machine draws it.
		_jaw = Node3D.new()
		_jaw.name = "PitJawPivot"
		_visual_parent().add_child(_jaw)
		_jaw_rest = Vector3(0.0, -half_height + 0.06, 0.0)
		_jaw.position = _jaw_rest
		return
	var parts := _parts()
	if parts.is_empty():
		_jaw = MeshInstance3D.new()
		_jaw.name = "PitJaw"
		_jaw.mesh = EnemyBossCraft.pit_jaw_fallback_mesh(1.5, 0.12)
		_jaw.material_override = EnemyBossCraft.craft_shader_material("pit_jaw_fallback", "oil_slicked_iron", Palette.CHARCOAL, Palette.RUST, 0.64, 0.42, Palette.HAZARD, 0.85)
		_visual_parent().add_child(_jaw)
	else:
		_crew.free()
		_crew = null
		_base_color = Color.WHITE
		_material.albedo_color = _base_color
		_material.vertex_color_use_as_albedo = true
		Palette.machine_grain(_material)
		_jaw = Node3D.new()
		_jaw.name = "PitJawPivot"
		_visual_parent().add_child(_jaw)
		for part in parts:
			var mi := MeshInstance3D.new()
			mi.name = part.name
			mi.mesh = part.mesh
			mi.transform = part.xform
			if part.flash >= 0:
				Palette.override_surface(mi, part.flash, _material)
			if part.name in ["PitJawA", "PitJawB"]:
				_jaw.add_child(mi)
				mi.position.y = 0.0
				_lips.append(mi)
			elif part.name in ["PitJaw", "CatchCup"]:
				_jaw.add_child(mi)
				mi.position.y = 0.0
			else:
				_visual_parent().add_child(mi)
	_hardware = PitJawRig.new(_jaw, _lips)
	_laid = LaidPart.new(_lips, Vector2(1.3, 2.18), 0.16, true)
	_jaw_rest = Vector3(0.0, -half_height + 0.06, 0.0)
	_jaw.position = _jaw_rest
	_jaw_rig = PropMotionRig.new()
	if _jaw != null and PropMotionRig.is_visual_pivot(_jaw):
		_jaw_rig.add_part("jaw", _jaw, {
			"sway": true,
			"sway_stiffness": 18.0,
			"sway_damping": 5.2,
			"sway_gain": 0.014,
			"sway_max_rad": 0.12,
			"sway_ambient_amp": 0.032,
			"sway_ambient_hz": 0.72,
			"bob_amp": 0.025,
			"bob_hz": 0.85,
		})


static func warm_model() -> void:
	_parts()


static func _parts() -> Array:
	return EnemyCasting.parts(BODY, "pit_jaw")


func _wants_attack(to_ball: Vector3) -> bool:
	var player = _player()
	if player == null or not FloorRule.on_floor(player.state):
		return false
	if to_ball.length() > attack_range or not _has_turn():
		return false
	var mark := _mark()
	if [_ball(), mark, _ball() + target.planar_velocity() * LEAD].any(_kept_off):
		return false
	var way := mark - global_position
	way.y = 0.0
	return way.length() <= attack_range and (terrain == null
		or absf(Telegraph.ground_under(terrain, mark) - Telegraph.ground_under(terrain, _ball())) <= STEP)


# The ground this park keeps clear of jaws (combat.gd clear_ground), and the places packs stay out of: it would dig in under the wall.
func _kept_off(at: Vector3) -> bool:
	for places: Node in get_tree().get_nodes_in_group(KEEPS_OFF):
		if places.call("holds", at):
			return true
	var clear: Dictionary = spec.get("clear_ground", {})
	return not clear.is_empty() and Vector2(at.x - clear["centre"].x, at.z - clear["centre"].z).length() < clear["radius"]


func _has_turn() -> bool:
	var turn: Dictionary = _player().get_meta(TURN, {})
	if turn.is_empty():
		return true
	if Engine.get_physics_frames() < int(turn["free_at"]):
		return false
	var other = instance_from_id(int(turn["by"]))
	return other == null or other == self or other.is_dead() or other.phase == Phase.ROAM


func _take_turn(alone_s := 0.0) -> void:
	_player().set_meta(TURN, {"by": get_instance_id(), "free_at": Engine.get_physics_frames() + roundi(alone_s * Engine.physics_ticks_per_second)})


# Under a slow ball where it will be at the snap, right behind a rolling one.
func _mark() -> Vector3:
	var motion: Vector3 = target.planar_velocity()
	var at := _ball() + motion * PRIMARY_WARN
	if _rolls():
		at -= motion.normalized() * (grown(JAW_RADIUS) + BEHIND)
	return at


func _rolls() -> bool:
	return _player().speed_tier() >= SpeedTier.CRUISE


func _use_spring_spit() -> bool:
	if next_attack == "spring_spit":
		return true
	if next_attack == "bite":
		return false
	return bitten > spits


func part_apart() -> Node3D:
	return _jaw if machine == null and is_instance_valid(_jaw) and _jaw.top_level else null


func _commit(to_ball: Vector3) -> Node3D:
	_take_turn()
	var is_spit := _use_spring_spit()
	_spring_spit = is_spit
	next_attack = ""
	if machine != null:
		@warning_ignore("unsafe_method_access")
		machine.play_instead(SPIT_POSES if is_spit else {})
	if is_spit:
		warn_seconds = SPIT_WARN
		live_seconds = SPIT_LIVE
		clenched = true
		var aim_spit: Vector3 = _ball() + target.planar_velocity() * LEAD
		var spit_ring := _commit_ring(Threat.Type.PROJECTILE, aim_spit, SPIT_RADIUS, 3.0)
		spit_ring.set_flight(global_position + Vector3.UP * 0.5, Threat.lob_bump(GRAVITY, SPIT_WARN))
		_jaw.top_level = true
		_jaw.global_position = Vector3(global_position.x, Telegraph.ground_under(terrain, global_position) + 0.06, global_position.z)
		_jaw_set = _jaw.global_position
		return spit_ring
	warn_seconds = PRIMARY_WARN
	live_seconds = PRIMARY_LIVE
	clenched = false
	_missed = false
	_dug_from = global_position
	_set_flush(true)
	var aim := _mark()
	# The motor housing sticks out at the back: out of a rolling ball's way.
	var motion: Vector3 = target.planar_velocity()
	_facing(motion.cross(Vector3.UP) * _strafe if _rolls() else to_ball)
	var ring := _seat_strike(Telegraph.ring(world_root, terrain, Threat.Type.INSTANT, aim, grown(JAW_RADIUS), 2.0, Palette.HAZARD, true))
	_jaw.top_level = true
	_seat_jaw()
	return ring


func _seat_jaw() -> void:
	_jaw_set = _floor_point(global_position) + Vector3.UP * (0.06 - _depth)
	_jaw.global_position = _jaw_set


func _floor_point(point: Vector3) -> Vector3:
	point.y = Telegraph.ground_under(terrain, point) if terrain != null else point.y - half_height
	return point


func _move_body(delta: float, desired: Vector3) -> void:
	if phase == Phase.WARN and not _spring_spit and telegraph() != null:
		_dig(telegraph().center, windup_run())
		return
	if _leave_t < LEAVE_S:
		_leave_t = minf(_leave_t + delta, LEAVE_S)
		_dig(_leave_to, _leave_t / LEAVE_S)
		if _leave_t >= LEAVE_S:
			_surface()
		return
	if _flush:
		return
	super(delta, desired)


# In the ground it digs. Above it walks like any other.
func _moves_own_way() -> bool:
	return phase != Phase.ROAM or _flush or _leave_t < LEAVE_S


# Back the way it came, or behind a ball that rolls on; sideways where the ground there does not serve.
func _leave() -> void:
	var here := _floor_point(global_position)
	var motion: Vector3 = target.planar_velocity()
	var way := -motion if motion.length() > 1.0 else _dug_from - here
	way.y = 0.0
	way = way.normalized() if way.length() > 0.1 else Vector3.BACK
	for turn in [0.0, 0.5, -0.5, 1.0]:
		var to := _floor_point(here + way.rotated(Vector3.UP, turn * PI) * (CLEAR + 1.0) * mark_size)
		if absf(to.y - here.y) <= STEP and not _kept_off(to):
			_leave_to = to
			_leave_t = 0.0
			soa_dirty = true
			_dug_from = here
			_jaw.top_level = true
			_seat_jaw()
			return


func _die() -> void:
	if _leave_t < LEAVE_S:
		_surface()
	super()


func _surface() -> void:
	_leave_t = INF
	global_position.y += _depth
	_depth = 0.0
	_spoil.hide()
	_rest_jaw()


func _dig(to: Vector3, progress: float) -> void:
	var way := Vector3(to.x - _dug_from.x, 0.0, to.z - _dug_from.z)
	var under := smoothstep(DIVE.x, DIVE.y, progress) * (1.0 - smoothstep(RISE.x, RISE.y, progress))
	_depth = SINK * mark_size * under * clampf(way.length() / JAW_RADIUS, 0.0, 1.0)
	var at := _floor_point(_dug_from.lerp(to, smoothstep(TRAVEL.x, TRAVEL.y, progress)))
	global_position = at + Vector3.UP * (half_height - _depth)
	_seat_jaw()
	if _depth > 0.05 and not is_proxy_rendered():
		_spoil.pose(at, _pose_clock, progress, -1.0, -1.0, _creature_motion())
	else:
		_spoil.hide()


# Level with the floor nothing rolls against it.
func _set_flush(value: bool) -> void:
	_flush = value
	soa_dirty = true
	set_collision_layer_value(3, not value and not is_dead())


func set_lod_tier(next_tier: int) -> void:
	super(next_tier)
	if _flush:
		_set_flush(true)


func _step_counter(delta: float, tick_dt: float) -> void:
	super(delta, tick_dt)
	var off := _real_ball() - global_position
	if _flush and _leave_t >= LEAVE_S and phase == Phase.ROAM and Vector2(off.x, off.z).length() > CLEAR * mark_size:
		_set_flush(false)
	if _shut and not recovering():
		_shut = false
		_spoil.hide()
		_rest_jaw()
	if _shut:
		_din.rattle("jaw_rattle", delta, RATTLE_DB)


func is_stuck() -> bool:
	return _shut


# A hook that bites it now pulls it out of the floor and swings it (movement/grip.gd).
func comes_loose() -> bool:
	return _shut


func _go_live() -> void:
	if not _spring_spit:
		_dig(telegraph().center, 1.0)
		_din.clank("jaw_snap")
		_snap()
		return
	spits += 1
	var ring := telegraph()
	if ring == null:
		return
	var player = _player()
	var ball := _real_ball()
	if player != null and FloorRule.on_floor(player.state) and player.speed_tier() < SpeedTier.CRUISE and ring.contains(ball):
		var out: Vector3 = ball - ring.center
		out.y = 0.0
		var dir := out.normalized() if out.length() > 0.1 else Vector3.FORWARD
		hit_player.emit(SPIT_DAMAGE, dir * SPIT_SHOVE + Vector3.UP * 4.0)


func _snap() -> void:
	var player = _player()
	_missed = player == null or not telegraph().contains(_real_ball()) or not FloorRule.on_floor(player.state) or _rolls()
	if _missed:
		return
	bitten += 1
	_threw = true
	hit_player.emit(BITE_DAMAGE, Vector3.ZERO)
	_take_turn(ALONE_S)
	var lift: float = sqrt(2.0 * player.tuning.f("gravity") * THROW_UP_M) - player.state.velocity.y
	player.crowd_control("jaw_throw", Vector3.UP * maxf(0.0, lift) / maxf(get_physics_process_delta_time(), 0.001), false)


func _live(_delta: float) -> bool:
	if telegraph() == null:
		return false
	return _spring_spit or not _missed or _t < SHUT_S


func _fire_bench_skip_cannon(at: Vector3) -> void:
	cannon_launches += 1
	var launch_pos := _jaw.global_position if _jaw != null and _jaw.is_inside_tree() else global_position
	last_cannon_launch = {"at": launch_pos, "slam_at": at, "lift": BENCH_SKIP_LIFT, "frame": Engine.get_physics_frames()}
	var player = _player()
	if player != null:
		if player.has_method("body") and player.body() != null and player.has_method("add_velocity"):
			# The jaw throws the ball up. It adds lift and takes nothing from the way the ball is going.
			var rising: float = player.body().linear_velocity.y
			player.add_velocity(Vector3.UP * maxf(0.0, BENCH_SKIP_LIFT - rising))
		elif player.has_method("crowd_control"):
			player.crowd_control("bench_skip_cannon", Vector3.UP * BENCH_SKIP_LIFT / maxf(get_physics_process_delta_time(), 0.001))
	if fleet != null:
		fleet.discover("jaw_slam", launch_pos)
	_end()
	stun_left = STAGGER_WINDOW


func on_struck(kind_hit: String, _part: String, _result: Dictionary) -> void:
	if _gait != null:
		_gait.flinch(_react_direction, 1.0)
	if kind_hit == "slam" and clenched and _spring_spit and not is_dead():
		_fire_bench_skip_cannon(global_position)


func _on_slammed(at: Vector3, _strength: float, _flatness: float) -> void:
	if is_dead() or (phase != Phase.WARN and phase != Phase.LIVE):
		return
	if clenched and _spring_spit:
		var jaw_pos := _jaw.global_position if _jaw != null and _jaw.is_inside_tree() else global_position
		if Vector2(at.x - jaw_pos.x, at.z - jaw_pos.z).length() <= grown(CANNON_RADIUS):
			_fire_bench_skip_cannon(at)
		return
	if phase == Phase.LIVE:
		return
	var ring := telegraph()
	if ring == null:
		return
	if Vector2(at.x - ring.center.x, at.z - ring.center.z).length() <= grown(JAW_RADIUS):
		slam_kills += 1
		if fleet != null:
			fleet.discover("jaw_slam", at)
		_dig(ring.center, 1.0)
		take_damage(hp)


func _on_end() -> void:
	_shut = _missed and phase == Phase.LIVE and not _spring_spit and not is_dead()
	if _shut:
		stuck += 1
		recover_left = STUCK_S
		_take_turn(STUCK_S)
	_missed = false
	clenched = false
	_spring_spit = false
	if _shut:
		_spoil.dive(_floor_point(global_position))
	if _depth > 0.0:
		global_position.y += _depth
		_depth = 0.0
	if _spoil != null:
		_spoil.hide()
	warn_seconds = PRIMARY_WARN
	live_seconds = PRIMARY_LIVE
	_leave_t = INF
	_rest_jaw()
	if _threw and not is_dead():
		_leave()
	_threw = false


func _rest_jaw() -> void:
	if _jaw != null:
		_jaw.top_level = false
		if _hardware != null:
			_hardware.set_load(0.0)
			_close_lips(0.0)
			_hardware.plant(-1.0)
		_jaw.position = _jaw_rest
		_jaw.rotation = Vector3.ZERO
		_jaw.scale = Vector3.ONE


func _close_lips(closed: float, trailing := 0.0) -> void:
	for lip in _lips:
		lip.rotation.x = (-closed if lip.name == &"PitJawA" else closed + trailing) * PI * 0.5


func _pose() -> void:
	if _jaw == null:
		return
	var dt := get_physics_process_delta_time()
	_pose_clock += dt
	var motion := _creature_motion()
	if machine != null:
		_tug_machine(motion)
		return
	_laid.step(_jaw.top_level, _real_ball(), dt)
	if _shut:
		_pose_stuck(motion)
		return
	if not _jaw.top_level:
		var breath := 0.5 + 0.5 * sin(_pose_clock * 4.4)
		_close_lips((0.032 + 0.045 * breath) * motion)
		if _jaw_rig != null:
			_jaw_rig.reduced_motion = MotionPrefs.reduced_motion or EnemyMotion.motion_scale <= 0.0
			_jaw_rig.step(dt, Vector3.ZERO)
		if motion > 0.0:
			var chatter := 0.065 * absf(sin(_pose_clock * 4.4)) * motion
			_jaw.scale = Vector3(1.0 + chatter * 0.45, 1.0 + chatter, 1.0 + chatter * 0.45)
		else:
			_jaw.scale = Vector3.ONE
		return
	if _jaw_rig != null:
		_jaw_rig.reset()
	if clenched and _spring_spit:
		var coil := clampf(_warn_progress(), 0.0, 1.0) if phase == Phase.WARN else 0.0
		_close_lips(0.82 + 0.16 * coil if phase == Phase.WARN else 0.96 * (1.0 - smoothstep(0.0, 0.16, _t)))
		var rattle := deg_to_rad(6.0 * coil * sin(_pose_clock * 30.0)) * motion if coil > 0.5 else 0.0
		var lift := 0.04 * (1.0 - coil)
		_jaw.global_position = _jaw_set + Vector3.UP * lift
		_jaw.rotation.y = rattle
		_jaw.scale = Vector3(1.0 - 0.15 * coil, 1.0 + 0.35 * coil, 1.0 - 0.15 * coil) * mark_size
		_hardware.set_load(coil)
		_hardware.plant(-1.0, lift)
		return
	var part := smoothstep(0.0, 1.0, windup_run())
	var closed := part * 0.19
	var trailing := 0.0
	var heat := part
	if phase == Phase.LIVE:
		part = 1.0 - smoothstep(0.0, PitJawRig.SNAP, _t)
		heat = 1.0 - smoothstep(PitJawRig.SNAP, 0.22, _t)
		var spring := 0.0 if _missed else _t - 0.18
		closed = lerpf(0.94, 0.19, part)
		var open := smoothstep(0.0, 0.21, spring)
		trailing = closed * (open - smoothstep(0.06, 0.29, spring)) * motion
		closed *= 1.0 - open
		closed += 0.085 * motion * sin(PI * smoothstep(0.21, 0.285, spring))
	_close_lips(closed, trailing)
	_hardware.set_load(heat)
	var snap_squash := 0.15 * motion * sin(PI * smoothstep(0.0, 0.17, _t)) if phase == Phase.LIVE else 0.0
	var tremor := deg_to_rad(7.0 * part * sin(_pose_clock * 28.0)) * motion if phase == Phase.WARN and part > 0.5 else 0.0
	_jaw.global_position = _jaw_set
	_jaw.rotation.y = global_rotation.y + tremor
	_jaw.scale = Vector3(1.0 + JAW_SPREAD * part + snap_squash * 0.5, maxf(0.55, 1.0 + JAW_GAPE * part - snap_squash),
		1.0 + JAW_SPREAD * part + snap_squash * 0.5) * mark_size
	_hardware.plant(_t if phase == Phase.LIVE and motion > 0.0 else -1.0)


# Shut with its lips crossed, shaking to get free in a cloud of dust.
func _pose_stuck(motion: float) -> void:
	var tug := absf(sin(_pose_clock * 2.6)) * motion
	var shake := sin(_pose_clock * 34.0) * (0.35 + 0.65 * tug) * motion
	for lip in _lips:
		lip.rotation.x = (-0.98 if lip.name == &"PitJawA" else 0.78) * PI * 0.5 + 0.05 * shake
	_jaw.position = _jaw_rest + Vector3.UP * 0.1 * tug
	_jaw.rotation = Vector3(0.05 * shake, 0.035 * shake, STUCK_TILT + 0.045 * shake)
	_jaw.scale = Vector3.ONE
	_throw_dust(motion)


# Stuck or bowled over it is posed apart from its attack.
func _tug_machine(motion: float) -> void:
	@warning_ignore("unsafe_method_access")
	machine.answer("spent" if _shut else "stumble" if reaction_pivot.basis.y.y < TIPPED else "")
	@warning_ignore("unsafe_method_access")
	machine.strain((0.35 + 0.65 * absf(sin(_pose_clock * 2.6))) * motion if _shut else 0.0)
	if _shut:
		_throw_dust(motion)


# A hook has it: until it is let go it takes no steps of its own.
func pulled_loose() -> void:
	if machine != null:
		@warning_ignore("unsafe_method_access")
		machine.answer("hang")
		@warning_ignore("unsafe_method_access")
		machine.strain(0.0)
	_spoil.hide()


func _throw_dust(motion: float) -> void:
	if motion > 0.0 and drawn_near():
		_spoil.pose(_floor_point(global_position), _pose_clock, 0.0, -1.0, fmod(STUCK_S - recover_left, DUST_EVERY), motion)
	else:
		_spoil.hide()
