extends "res://src/combat/creature_counter.gd"

const RosterHighdraft := preload("res://src/combat/roster_highdraft.gd")
const IslandEdge := preload("res://src/combat/island_edge.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")

const FLIGHT := 1.1
const RING_RADIUS := 2.6
const RING_REACH := 40.0
const GAP_HEIGHT := 5.0
const REBITE_WINDOW := 0.5
const REBITE_KICK := 4.0
const LANDING_DAMAGE := 8.0
const LANDING_SHOVE := 4.0
const LANDING_LIFT := 2.0
const HEIGHT := 2.2
const STING := 4.0
const HP := 38.0
const SPIN_RATE := 0.9
const PRIMARY_WARN := 0.9
const PRIMARY_LIVE := FLIGHT + 0.2
const BOOMERANG_WARN := 0.9
const BOOMERANG_OUT := 0.65
const BOOMERANG_RETURN := 0.65
const BOOMERANG_LENGTH := 22.0
const BOOMERANG_WIDTH := 3.0
const BAT_DISC_RADIUS := 3.2
const BOOMERANG_RINGOUT_KNOCK := 34.0
const RIM_SEARCH := 28.0
const RIM_DROP := 4.0
# A ring that has landed out there is lost. The crew bolts on the next one this much later.
const NEW_RING_S := 1.2
# A ball without a line that has been slow for this long is attacked without another cause.
const IDLE_BALL_S := 2.0
# From the middle of the drawn ring to the tips of its teeth.
const DISC_RADIUS := 1.4

# Throws at a ball on its line or in the air, and those at a ball on the ground.
var throws := 0
var ground_throws := 0
# After a throw at a line it goes for the ball once more, also for a slow one without a line. A grown cutter
# goes on doing so.
var follow_up_due := false
var cuts := 0
var dodged := 0
var grazed := 0
var rebites := 0
var landing_hits := 0
var boomerangs := 0
var boomerangs_batted := 0
var returning_disc := false
var next_attack := ""
var last_bat := {}
var aim := "line"

var _disc: MeshInstance3D
var _launch := Vector3.ZERO
var _target := Vector3.ZERO
var _bump := 0.0
var _landed := false
var _boomerang := false
var _boom_dir := Vector3.FORWARD
var _boom_apex := Vector3.ZERO
var _boom_cut_done := false
var _boom_out := 0.0
var _at_ground_ball := false
var _spends_follow_up := false
var _boom_batted := false
var _body: MeshInstance3D
var _throw_arm: MeshInstance3D
var _pose_clock := 0.0
var _bare_left := 0.0


class ShearRig extends CreatureRig:
	var jaws: Forge.Assembly
	var sparks: Forge.Assembly
	var pivot: Vector3 = RosterHighdraft.FITTINGS.line_cutter.hinge
	var mirror := Basis(Vector3.UP, PI)
	var resting := false
	var glow := -1.0

	func _init(parent: Node3D) -> void:
		super(parent, {}, parent, 0.0)
		jaws = Forge.cluster(parent, "Shears", 2, Palette.ICE)
		var burst := MultiMesh.new()
		burst.transform_format = MultiMesh.TRANSFORM_3D
		burst.mesh = EnemyModelKit.cached_mesh("shear_spark", spark_mesh)
		burst.instance_count = 7
		sparks = Forge.Assembly.new(burst)
		sparks.name = "ShearSparks"
		sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sparks.set_meta("no_shadow", true)
		parent.add_child(sparks)
		for index in burst.instance_count:
			var ray := Basis(Vector3.BACK, TAU * index / burst.instance_count)
			sparks.place(index, Transform3D(ray, ray.y * (0.51 + 0.12 * (index % 3))))

	static func spark_mesh() -> ArrayMesh:
		var mesh := CraftGeo.bevel_box(Vector3(0.065, 0.52, 0.065), 0.02)
		mesh.surface_set_material(0, Palette.solid(Palette.LEDGER, 4.0, false))
		return mesh

	func reset() -> void:
		if jaws != null:
			resting = false
			step(0.0, Vector3.ZERO, 0.0, -1.0, 0.0)

	func step(_delta: float, _travel: Vector3, charge: float, strike_age: float, amount: float) -> void:
		var at_rest := charge <= 0.0 and (strike_age < 0.0 or strike_age >= 0.39)
		if resting and at_rest:
			return
		resting = at_rest
		var spread := smoothstep(0.0, 0.88, charge)
		var snap := 1.0 - smoothstep(0.045, 0.19, strike_age) if strike_age >= 0.0 else 0.0
		var kick := sin(PI * smoothstep(0.11, 0.39, strike_age)) * amount
		var angle := 0.44 - 0.69 * spread + 0.72 * snap - 0.23 * kick
		var hinge := pivot
		hinge.y += (0.24 * spread - 0.18 * snap) * amount
		var fold := Basis(Vector3.BACK, angle)
		jaws.place(0, Transform3D(fold, hinge))
		jaws.place(1, Transform3D(mirror * fold, Vector3(-hinge.x, hinge.y, hinge.z)))
		var flash := 1.0 - smoothstep(0.0, 0.11, strike_age) if strike_age >= 0.0 else 0.0
		var energy := 0.6 + 3.6 * smoothstep(0.55, 1.0, charge) + 6.0 * flash * amount
		if not is_equal_approx(energy, glow):
			glow = energy
			jaws.set_instance_shader_parameter(&"inst_emit_energy", glow)
		var flashing := flash > 0.0 and amount > 0.0
		if sparks.visible != flashing:
			sparks.visible = flashing
		if flashing:
			sparks.position = Vector3(0.0, hinge.y + 1.45, hinge.z + 0.15)
			sparks.scale = Vector3.ONE * (0.66 + 0.62 * (1.0 - flash))


func _fitting_charge() -> float:
	return maxf(0.0, windup_run())


func _configure(threat: float) -> void:
	_set_health(HP * threat)
	scrap_value = 4
	weight = 1.0
	warn_seconds = PRIMARY_WARN
	live_seconds = PRIMARY_LIVE
	rest_seconds = 3.0
	attack_range = 28.0
	keep_near = 12.0


func _build_tool() -> void:
	if EnemyClips.has_machine(kind):
		_crew.free()
		_crew = null
		machine = EnemyClips.stand_machine(kind, _visual_parent(), -half_height, PI)
		_disc = machine.shot()
		_disc.name = "CutterRing"
		_disc.visible = false
		add_child(_disc)
		return
	_fittings = ShearRig.new(_visual_parent())
	_material.rim_enabled = true
	_material.rim = 0.48
	_material.rim_tint = 0.35
	var parts := _parts()
	if not parts.is_empty():
		_crew.free()
		_crew = null
		_base_color = Color.WHITE
		_material.albedo_color = _base_color
		_material.vertex_color_use_as_albedo = true
		Palette.surface_grain(_material)
		for part in parts:
			if part.mesh != null and part.mesh.has_meta("bake_safe"):
				part.mesh.remove_meta("bake_safe")
			var mi := MeshInstance3D.new()
			mi.name = part.name
			mi.mesh = part.mesh
			mi.transform = part.xform
			if part.flash >= 0:
				mi.set_surface_override_material(part.flash, _material)
			_visual_parent().add_child(mi)
			match part.name:
				"CutterCrewBody": _body = mi
				"ThrowArm": _throw_arm = mi
				"CutterDisc": _disc = mi
		return
	_disc = _cylinder(0.7, 0.08, Palette.HAZARD, Vector3(0.0, CREW_HALF + 1.0, 0.0), 0.6, _visual_parent())


static func _parts() -> Array:
	return EnemyCasting.parts("res://assets/models/world_three/enemy_line_cutter.glb", "line_cutter")


func _pose() -> void:
	if _bare_left > 0.0:
		_bare_left -= get_physics_process_delta_time()
		if _bare_left <= 0.0 and not _disc.top_level:
			machine.show_load(1.0)
	if _body == null or _throw_arm == null:
		return
	var cock := clampf(_t / warn_seconds, 0.0, 1.0) if phase == Phase.WARN else 0.0
	var motion := _creature_motion()
	if phase == Phase.LIVE and motion > 0.0:
		var follow := 1.0 - clampf(_t / 0.28, 0.0, 1.0)
		var ease_f := follow * follow * (3.0 - 2.0 * follow)
		_body.rotation = Vector3(-0.16 * ease_f * motion, -0.28 * ease_f * motion, _body.rotation.z)
		_throw_arm.position = _body.basis * Vector3(-0.48, 0.7, 0.0)
		_throw_arm.rotation.x = 0.68 * ease_f * motion
		return
	if phase != Phase.ROAM or _body.rotation.x != 0.0 or _body.rotation.y != 0.0:
		_body.rotation = Vector3(0.08 * cock, 0.0, _body.rotation.z)
		_throw_arm.rotation.x = -0.52 * cock
	_throw_arm.position = _body.basis * Vector3(-0.48, 0.7, 0.0)
	if phase == Phase.WARN and not _disc.top_level:
		_disc.position = _throw_arm.transform * Vector3(0.48, 1.4, 0.0)
		if motion > 0.0:
			_disc.rotation.y = TAU * 4.5 * cock * cock * motion
	elif phase == Phase.ROAM and motion > 0.0:
		var dt := get_physics_process_delta_time()
		_pose_clock += dt
		_body.rotation.z = deg_to_rad(3.0 * sin(_pose_clock * 2.8)) * motion
		if _disc != null and not _disc.top_level:
			_disc.rotation.y = wrapf(_disc.rotation.y + 3.2 * dt * motion, -PI, PI)
	else:
		_body.rotation.z = 0.0


func _wants_attack(to_ball: Vector3) -> bool:
	var player = _player()
	if player == null or not super(to_ball):
		return false
	if next_attack == "boomerang":
		return true
	return player.kit.hooked or not player.state.on_floor() or _ball_idles() \
		or (follow_up_due and player.speed_tier() < SpeedTier.CRUISE)


func _ball_idles() -> bool:
	var player = _player()
	return player != null and not player.kit.hooked and player.state.on_floor() and LandingBook.slow_for(IDLE_BALL_S)


# Only the ring dropped on it can hurt such a ball. A hop over a bump does not count as leaving the ground.
func _ball_on_ground() -> bool:
	var player = _player()
	return player != null and not player.kit.hooked and (player.state.grounded or player.state.coyote > 0.0)


func _use_boomerang() -> bool:
	if next_attack == "boomerang":
		return true
	if next_attack == "line":
		return false
	return follow_up_due and not _ball_on_ground() and not RosterHighdraft.grown(self)


func attack_lead(_to_ball: Vector3) -> float:
	return BOOMERANG_WARN if _use_boomerang() else PRIMARY_WARN + FLIGHT


func _commit(to_ball: Vector3) -> Node3D:
	var is_boom := _use_boomerang()
	_boomerang = is_boom
	_at_ground_ball = next_attack == "" and _ball_on_ground()
	var idle := _at_ground_ball and _ball_idles()
	_spends_follow_up = is_boom or _at_ground_ball and not idle and not RosterHighdraft.grown(self)
	next_attack = ""
	if is_boom:
		aim = "boomerang"
		warn_seconds = BOOMERANG_WARN
		live_seconds = BOOMERANG_OUT + BOOMERANG_RETURN + 0.15
		var flat := Vector3(to_ball.x, 0.0, to_ball.z)
		_boom_dir = flat.normalized() if flat.length() > 0.1 else Vector3.FORWARD
		_facing(_boom_dir)
		_launch = global_position + Vector3.UP * HEIGHT * body_size
		_boom_apex = _launch + _boom_dir * BOOMERANG_LENGTH
		_boom_cut_done = false
		_boom_batted = false
		returning_disc = false
		return _commit_lane(Threat.Type.LANE, global_position, _boom_dir, BOOMERANG_LENGTH, BOOMERANG_WIDTH, RING_REACH)
	warn_seconds = PRIMARY_WARN
	live_seconds = PRIMARY_LIVE
	var landing: Vector3 = _ball()
	if not idle:
		landing += target.planar_velocity() * (FLIGHT + warn_seconds)
	aim = "landing" if _at_ground_ball or RosterHighdraft.grown(self) and throws % 2 == 1 else "line"
	_target = landing
	if aim == "landing" and terrain != null:
		_target.y = terrain.height(landing.x, landing.z)
	_facing(landing - global_position)
	var ring := _commit_ring(Threat.Type.PROJECTILE, landing, RING_RADIUS, RING_REACH)
	_launch = global_position + Vector3.UP * HEIGHT * body_size
	_bump = Threat.lob_bump(GRAVITY, FLIGHT)
	ring.set_flight(_launch, _bump)
	return ring


# The reticle stays open through the wind-up and closes over the flight; the boomerang lane fills.
func _warn_progress() -> float:
	if _boomerang:
		return clampf(_t / maxf(warn_seconds, 0.001), 0.0, 1.0)
	return 0.0


func _go_live() -> void:
	_landed = false
	_boom_cut_done = false
	_boom_out = 0.0
	_boom_batted = false
	returning_disc = false
	if _boomerang:
		boomerangs += 1
	if _spends_follow_up:
		follow_up_due = false


func _live(_delta: float) -> bool:
	var ring := telegraph()
	if ring == null:
		return false
	if _boomerang:
		return _live_boomerang(ring)
	if _t < FLIGHT:
		_let_fly()
		_disc.global_position = Threat.flight_point(_launch, _target, _bump, _t / FLIGHT)
		_disc.rotate_y(SPIN_RATE)
		ring.set_progress(_t / FLIGHT)
		return true
	if _landed:
		return false
	_landed = true
	# The flight never takes the ring to its end, so the landing is drawn as the disc arrives.
	ring.land()
	_rest_disc()
	if machine != null:
		_bare_left = NEW_RING_S
		machine.show_load(0.0)
	if _at_ground_ball:
		ground_throws += 1
	else:
		throws += 1
		follow_up_due = true
	var player = _player()
	var ball := _real_ball()
	if player == null or not ring.contains(ball):
		return false
	if aim == "landing":
		if player.state.grounded:
			landing_hits += 1
			var flight := Vector3(_target.x - _launch.x, 0.0, _target.z - _launch.z).normalized()
			hit_player.emit(LANDING_DAMAGE, flight * LANDING_SHOVE + Vector3.UP * LANDING_LIFT)
		else:
			dodged += 1
		return false
	if player.kit.hooked and not player.kit.gliding and not _over_gap(ball):
		grazed += 1
	elif player.kit.hooked and not player.kit.gliding:
		player.cut_line("line_cutter")
		cuts += 1
		hit_player.emit(STING, Vector3.ZERO)
		_offer_rebite(player)
	else:
		dodged += 1
		if fleet != null:
			fleet.discover("line_cut", ball)
	return false


func _live_boomerang(lane: Node3D) -> bool:
	if _boom_batted:
		return false
	var total := BOOMERANG_OUT + BOOMERANG_RETURN
	if _t >= total:
		returning_disc = false
		_rest_disc()
		return false
	var player = _player()
	var ball := _real_ball()
	_let_fly()
	_disc.rotate_y(SPIN_RATE * 1.4)
	if _t < BOOMERANG_OUT:
		returning_disc = false
		var frac := clampf(_t / BOOMERANG_OUT, 0.0, 1.0)
		var side := _boom_dir.cross(Vector3.UP).normalized()
		_disc.global_position = _launch.lerp(_boom_apex, frac) + side * sin(frac * PI) * 1.6
		var passes := _disc_passes(ball)
		if passes and not _boom_cut_done and player != null and lane.contains(ball):
			if player.kit.hooked and not player.kit.gliding and _over_gap(ball):
				_boom_cut_done = true
				player.cut_line("line_cutter")
				cuts += 1
				hit_player.emit(STING, Vector3.ZERO)
				_offer_rebite(player)
			elif player.kit.hooked and not player.kit.gliding and not _over_gap(ball):
				_boom_cut_done = true
				grazed += 1
		return true
	returning_disc = true
	var rfrac := clampf((_t - BOOMERANG_OUT) / BOOMERANG_RETURN, 0.0, 1.0)
	var home := global_position + Vector3.UP * HEIGHT * body_size
	var rside := _boom_dir.cross(Vector3.UP).normalized()
	_disc.global_position = _boom_apex.lerp(home, rfrac) - rside * sin(rfrac * PI) * 1.6
	if player != null and ball.distance_to(_disc.global_position) <= BAT_DISC_RADIUS \
			and (player.speed_tier() >= SpeedTier.CRUISE or player.planar_velocity().length() >= 12.0):
		bat_return_disc()
		return false
	return true


# Whether the ring on its way out went by the ball in this tick, measured along the lane: the lane is as
# wide and as tall as its mark says, wherever in it the ring is drawn.
func _disc_passes(ball: Vector3) -> bool:
	var before := _boom_out
	_boom_out = (_disc.global_position - _launch).dot(_boom_dir)
	var along := (ball - _launch).dot(_boom_dir)
	var margin := DISC_RADIUS * body_size
	return along >= before - margin and along <= _boom_out + margin


func bat_return_disc() -> bool:
	if not returning_disc or _boom_batted or is_dead():
		return false
	_boom_batted = true
	returning_disc = false
	boomerangs_batted += 1
	broken_by = "boomerang_bat"
	last_damage_source = "boomerang_bat"
	var disc_at := _disc.global_position if _disc != null else global_position
	last_bat = {"at": disc_at, "frame": Engine.get_physics_frames()}
	var rim := IslandEdge.nearest_rim(terrain, global_position, RIM_SEARCH, RIM_DROP) if terrain != null else {}
	var out_dir: Vector3 = rim["dir"] if not rim.is_empty() else (global_position - _real_ball())
	out_dir.y = 0.0
	out_dir = out_dir.normalized() if out_dir.length() > 0.1 else _boom_dir
	_rest_disc()
	knock(out_dir + Vector3.UP * 0.4, BOOMERANG_RINGOUT_KNOCK)
	if fleet != null:
		fleet.discover("line_cut", global_position)
	return true


func on_struck(hit_kind: String, _part: String, _result: Dictionary) -> void:
	if _gait != null:
		_gait.flinch(_react_direction, 1.0)
	if returning_disc and hit_kind in ["ram", "slam", "stomp"]:
		bat_return_disc()


func _over_gap(ball: Vector3) -> bool:
	return terrain == null or ball.y - Telegraph.ground_under(terrain, ball) >= GAP_HEIGHT


func _offer_rebite(player) -> void:
	if player.get("events") == null:
		return
	var deadline := Engine.get_physics_frames() + int(ceil(REBITE_WINDOW * Engine.physics_ticks_per_second))
	var me: WeakRef = weakref(self)
	player.events.grapple_fired.connect(func(_anchor: Vector3):
		if Engine.get_physics_frames() > deadline or not is_instance_valid(player):
			return
		var heading: Vector3 = player.planar_velocity()
		heading = heading.normalized() if heading.length() > 0.1 else Vector3.ZERO
		player.add_external_accel(heading * REBITE_KICK * float(Engine.physics_ticks_per_second))
		var cutter = me.get_ref()
		if cutter != null:
			cutter.rebites += 1, CONNECT_ONE_SHOT)


func _on_end() -> void:
	_boomerang = false
	returning_disc = false
	_boom_batted = false
	warn_seconds = PRIMARY_WARN
	live_seconds = PRIMARY_LIVE
	_rest_disc()


# With a machine the ring leaves the spindle bare for as long as it is out.
func _let_fly() -> void:
	if machine != null and not _disc.top_level:
		_disc.basis = Basis.IDENTITY
		machine.show_load(0.0)
		_disc.visible = true
	_disc.top_level = true
	if machine != null:
		_disc.scale = Vector3.ONE * body_size


func _reset_tool_for_pool() -> void:
	_bare_left = 0.0
	_rest_disc()


func _rest_disc() -> void:
	if machine != null:
		_disc.visible = false
		if _bare_left <= 0.0:
			machine.show_load(1.0)
	if _disc != null:
		_disc.top_level = false
		_disc.position = Vector3(0.0, CREW_HALF + 1.0, 0.0)
		_disc.basis = Basis.IDENTITY
