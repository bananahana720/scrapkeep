extends "res://src/combat/creature_counter.gd"

const IslandEdge := preload("res://src/combat/island_edge.gd")
const EdgeRail := preload("res://src/combat/edge_rail.gd")
const RosterHighdraft := preload("res://src/combat/roster_highdraft.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const EyeLight := preload("res://src/combat/eye_light.gd")

const HP := 900.0
const WALK := 3.0
const DAMAGE_TAKEN := 0.1
const BEACHED_HP := 140.0
const PLANT_WEIGHT := 2.4
# Off its feet, while it lifts its slab and while it lies slumped over it: a ram goes through it and throws it, and the
# ball keeps its speed (PlayerBall.SWARM_BOWL_WEIGHT).
const BRACE_WEIGHT := 0.6
# How long it lies slumped after a slam.
const SLUMP_S := 1.4
# "Hit here" on its chest, lit only then: from the body's middle, before the plates, and its size beside the lens it is.
const LENS_AT := Vector3(0.0, 0.5, 0.7)
const LENS_SIZE := 0.4
const RING_DROP := 3.0
const RIM_DROP := 4.0
const SEEK := 90.0
# It stops this far in from the edge, so a ball that rams it over has room to stop. Where the ground runs down to the
# edge, a ball needs more: it stops where the slope begins, at most POST_FAR in. An island with less than RUN_UP of
# ground behind that has no room for such a ram, and there it stands right at the edge.
const POST_IN := 24.0
const POST_AT_EDGE := 1.5
const RUN_UP := 20.0
const POST_FAR := 42.0
const POST_SLOPE := 0.12
# A blow this hard while it is off its feet carries it over the edge from there, with OVER of it to spare. The slowest
# ram there is, from a ball that set off when it saw the light, is a little harder.
const THROWN_FROM := 11.0
const OVER := 1.2
const POST_NEAR := 1.0
const EDGE_GUARD := 1.5
const RESCAN := 1.0
# Where it found no edge it looks again every RESCAN, this many of the sixteen directions in one step.
const LOOKS := 2
const SLAM_RADIUS := 5.0
const SLAM_REACH := 2.5
const SLAM_DAMAGE := 12.0
const SLAM_SHOVE := 16.0
const SLAM_LIFT := 5.0
const STAKE_BACK := 4.0
const STAKE_REACH := 2.2
const SLAB_SIZE := Vector3(2.2, 0.5, 1.2)
const BRAKE_DROP := 0.3
const PRIMARY_WARN := 1.1
const PRIMARY_LIVE := 0.2
const TUG_WARN := 0.90
const TUG_LIVE := 1.60
const TUG_LENGTH := 16.0
const TUG_WIDTH := 3.4
const TUG_PULL_ACCEL := 14.0
const CATAPULT_KNOCK := 24.0
# It does not lift its slab to pull: it digs in and leans back on its line.
const TUG_POSES := {"windup": "clench", "strike": "fling", "spent": "clench"}

var ring_outs := 0
var reeled := 0
var slams := 0
var tugs := 0
var catapults := 0
var tug_active := false
var next_attack := ""
var last_catapult := {}
var beached := false
var posted := false
var rim := {}
var perch_y := INF
var perch_at := Vector3.ZERO
var stake: Node3D
var staked := false
# How far in from its rim it stands, and how long it still lies slumped after its slam.
var stands_in := POST_IN
var spent_left := 0.0

var _scan := 0.0
var _looked := 0
var _looks_from := Vector3.ZERO
var _seen := {}
var _slab: MeshInstance3D
var _body: MeshInstance3D
var _body_rest_y := 0.0
var _brakes: MeshInstance3D
var _brakes_y := 0.0
var _pose_clock := 0.0
var _lens: EyeLight
var _counter_tug := false
var _tug_dir := Vector3.FORWARD
var _tug_stake_temp := false
static var _shared: Array = []


func _configure(threat: float) -> void:
	_set_health(HP * threat)
	scrap_value = 8
	weight = PLANT_WEIGHT
	walk_speed = WALK
	warn_seconds = PRIMARY_WARN
	live_seconds = PRIMARY_LIVE
	rest_seconds = 3.2
	first_rest = 2.0
	attack_range = SLAM_RADIUS + 2.5
	interruptible = true
	spent_left = 0.0
	impact_resist = 0.6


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
		EnemyCasting.dress_painted(_material)
		Palette.enamel_wear(_material)
		_material.metallic = 0.46
		_material.roughness = 0.52
		_material.next_pass = InkOutline.ink("enemy")
		for part in parts:
			var mi := MeshInstance3D.new()
			mi.name = part.name
			mi.mesh = part.mesh
			mi.transform = part.xform
			if part.flash >= 0:
				mi.set_surface_override_material(part.flash, _material)
			_visual_parent().add_child(mi)
			if part.name == "BallastBrakes":
				_brakes = mi
				_brakes_y = mi.position.y
			elif part.name == "BallastBody":
				_body = mi
				_body_rest_y = mi.position.y
		return
	_slab = _box(SLAB_SIZE, Palette.CHARCOAL, Vector3(0.0, CREW_HALF + 0.6, 0.0), 0.0, _visual_parent())
	for side in [-1.0, 1.0]:
		_box(Vector3(0.5, 0.7, 0.5), Palette.RUST.darkened(0.3), Vector3(side * 0.75, 0.35 - CREW_HALF + 0.35, 0.0), 0.0, _visual_parent())


func _step_counter(delta: float, tick_dt: float) -> void:
	spent_left = maxf(0.0, spent_left - delta)
	weight = BRACE_WEIGHT if phase == Phase.WARN or stunned() or spent() else PLANT_WEIGHT
	super(delta, tick_dt)
	_light_lens(delta)
	if _dead or not _in_play() or target == null:
		return
	_scan -= delta
	if _scan <= 0.0:
		_read_rim()
	_watch_stake()
	_watch_footing()


# The lens shows while a ram throws the machine and nothing comes from it. While it lifts its slab only the danger shows.
func _light_lens(delta: float) -> void:
	var on := spent() and not _dead and not is_knocked() and drawn_near()
	if _lens == null:
		if not on:
			return
		_lens = EyeLight.new()
		add_child(_lens)
	var hold: Node3D = _body if _body != null else _visual_parent()
	var front := Basis.from_scale(Vector3.ONE * LENS_SIZE)
	if machine != null:
		var body: EnemyClips.MachineBody = machine
		_lens.shine(Transform3D(hold.global_basis * front, body.socket_at("Chest")), on, delta)
		return
	_lens.shine(hold.global_transform * Transform3D(front, LENS_AT), on, delta)


# Whether the light on its chest says so now.
func hit_here() -> bool:
	return _lens != null and _lens.lit()


# It stays down in the pose in which its slab struck (EnemyClips).
func strike_held() -> bool:
	return spent()


# It has just slammed and lies over its slab: the moment to ram it.
func spent() -> bool:
	return spent_left > 0.0


# Off its feet it goes over the edge it stands at, from whichever side inland it is rammed, and tears its stake out.
func _apply_knock(direction: Vector3, force: float) -> void:
	var level := direction.normalized().slide(Vector3.UP).length()
	if weight == BRACE_WEIGHT and force * level >= THROWN_FROM and not rim.is_empty() and direction.dot(rim.dir) > 0.0:
		direction = rim.dir * level + Vector3.UP * direction.normalized().y
		var way := maxf(0.0, (rim.at - global_position).dot(rim.dir))
		force = maxf(force, sqrt(2.0 * KNOCK_DECAY * way) * OVER * weight / level)
		_snap_stake()
	super(direction, force)


func _watch_footing() -> void:
	if _on_its_feet() and _knocked_speed() < 1.0:
		perch_y = global_position.y
		perch_at = global_position
	elif perch_y != INF and global_position.y < perch_y - RING_DROP:
		_ring_out()


func _ring_out() -> void:
	if is_instance_valid(stake):
		_snap_stake()
		reeled += 1
		global_position = perch_at + Vector3.UP * 0.2
		velocity = Vector3.ZERO
		_knock = Vector3.ZERO
		return
	ring_outs += 1
	if fleet != null:
		fleet.discover("ring_out", global_position)
	ring_out()


func _rings_out(_grounded: bool) -> bool:
	return false


func _read_rim() -> void:
	if not rim.is_empty():
		_scan = RESCAN
		return
	if beached:
		if _looked == 0:
			_looks_from = global_position
			_seen = {}
		var upto := mini(_looked + LOOKS, IslandEdge.DIRECTIONS)
		_seen = IslandEdge.look_for_breaks(terrain, _looks_from, SEEK, RIM_DROP, _looked, upto, _seen)
		_looked = upto % IslandEdge.DIRECTIONS
		if _looked != 0:
			return
		rim = IslandEdge.best_break(_seen)
	else:
		rim = IslandEdge.nearest_break(terrain, global_position, SEEK, RIM_DROP)
	_scan = RESCAN
	if not rim.is_empty():
		stands_in = post_in(terrain, rim)
		EdgeRail.raise(world_root, terrain, rim, self, holds.player if holds != null else null)
	if rim.is_empty() and not beached:
		_beach()


func _beach() -> void:
	beached = true
	hp = minf(hp, BEACHED_HP * float(spec.get("stage_threat", 1.0)))
	max_hp = hp
	keep_near = 0.0
	keep_far = SLAM_RADIUS * 0.6
	if _slab != null:
		_slab.visible = false


func take_damage(amount: float) -> float:
	if _gait != null and not _dead:
		_gait.flinch(_react_direction, 0.65)
	return super(amount if beached else amount * DAMAGE_TAKEN)


# How far in from this rim it stands.
static func post_in(land, edge: Dictionary) -> float:
	if IslandEdge.depth(land, edge, POST_IN + RUN_UP, RIM_DROP) < POST_IN + RUN_UP:
		return POST_AT_EDGE
	return IslandEdge.level_from(land, edge, POST_IN, POST_FAR, POST_SLOPE)


func _post() -> Vector3:
	var at: Vector3 = rim["at"]
	return at - (rim["dir"] as Vector3) * stands_in


# It carries its crate to the edge, so a ball beside that edge has not led it away.
func _past_leash(to_ball: Vector3) -> bool:
	if not super(to_ball):
		return false
	var ball := global_position + to_ball
	return rim.is_empty() or Vector2(ball.x - rim.at.x, ball.z - rim.at.z).length() > bounty_leash


func _roam(to_ball: Vector3) -> Vector3:
	if spent():
		return Vector3.ZERO
	_facing(to_ball)
	if beached:
		return super(to_ball)
	if rim.is_empty():
		return Vector3.ZERO
	var to := _post() - global_position
	to.y = 0.0
	if posted and to.length() > POST_NEAR * 3.0:
		posted = false
	if posted:
		return Vector3.ZERO
	if to.length() <= POST_NEAR:
		posted = true
		_plant_stake()
		return Vector3.ZERO
	return to.normalized() * walk_speed


func _move_body(delta: float, desired: Vector3) -> void:
	if desired.length_squared() > 0.0 and IslandEdge.falls_ahead(terrain, global_position, desired, EDGE_GUARD, RING_DROP * 0.5):
		desired = Vector3.ZERO
	super(delta, desired)


func _wants_attack(to_ball: Vector3) -> bool:
	if not _on_its_feet():
		return false
	if next_attack == "counter_tug" and not beached:
		return to_ball.length() <= TUG_LENGTH
	return to_ball.length() <= (TUG_LENGTH if slams > tugs and not beached else attack_range)


func _use_counter_tug() -> bool:
	if beached:
		return false
	if next_attack == "counter_tug":
		return true
	if next_attack == "slam":
		return false
	return slams > tugs


func _commit(to_ball: Vector3) -> Node3D:
	var is_tug := _use_counter_tug()
	_counter_tug = is_tug
	next_attack = ""
	if machine != null:
		var body: EnemyClips.MachineBody = machine
		body.play_instead(TUG_POSES if is_tug else {})
	if is_tug:
		warn_seconds = TUG_WARN
		live_seconds = TUG_LIVE
		tug_active = true
		var flat := Vector3(to_ball.x, 0.0, to_ball.z)
		_tug_dir = flat.normalized() if flat.length() > 0.1 else Vector3.FORWARD
		_facing(_tug_dir)
		_ensure_tug_stake()
		return _commit_lane(Threat.Type.LANE, global_position, _tug_dir, TUG_LENGTH, TUG_WIDTH, 3.0)
	warn_seconds = PRIMARY_WARN
	live_seconds = PRIMARY_LIVE
	tug_active = false
	_facing(to_ball)
	return _seat_strike(Telegraph.ring(world_root, terrain, Threat.Type.INSTANT, global_position, grown(SLAM_RADIUS), SLAM_REACH, Palette.HAZARD, true))


func _go_live() -> void:
	if _counter_tug:
		tugs += 1
		return
	slams += 1
	spent_left = SLUMP_S
	var ring := telegraph()
	var ball := _real_ball()
	if ring == null or not ring.contains(ball):
		return
	var away := ball - global_position
	away.y = 0.0
	away = away.normalized() if away.length() > 0.01 else -global_transform.basis.z
	hit_player.emit(SLAM_DAMAGE, away * SLAM_SHOVE + Vector3.UP * SLAM_LIFT)


func _live(_delta: float) -> bool:
	if _counter_tug:
		if not tug_active:
			return false
		var lane := telegraph()
		var player = _player()
		var ball := _real_ball()
		if lane != null and player != null and lane.contains(ball):
			if player.state.grounded and not player.state.carving and player.speed_tier() < SpeedTier.CRUISE:
				var pull := global_position - ball
				pull.y = 0.0
				if pull.length() > 0.5:
					player.add_external_accel(pull.normalized() * TUG_PULL_ACCEL)
		return _t < live_seconds
	return _t < live_seconds


func _on_end() -> void:
	_counter_tug = false
	tug_active = false
	warn_seconds = PRIMARY_WARN
	live_seconds = PRIMARY_LIVE
	if _tug_stake_temp:
		_tug_stake_temp = false
		_snap_stake()


func _pose() -> void:
	var lift := clampf(_t / warn_seconds, 0.0, 1.0) if phase == Phase.WARN else 0.0
	var motion := EnemyMotion.motion_scale if EnemyMotion.active() else 0.0
	if motion > 0.0:
		_pose_clock += get_physics_process_delta_time()
	if _brakes != null:
		_brakes.position.y = _brakes_y - BRAKE_DROP * lift
	if _body != null:
		if motion <= 0.0:
			_body.position.y = _body_rest_y
			_body.rotation = Vector3.ZERO
		elif phase == Phase.WARN:
			var ease_l := lift * lift * (3.0 - 2.0 * lift)
			var tremor := 0.025 * lift * sin(_pose_clock * 30.0) if lift > 0.65 else 0.0
			_body.position.y = _body_rest_y + (0.36 * ease_l + tremor) * motion
			_body.rotation.x = deg_to_rad(-14.0 * ease_l) * motion
		elif phase == Phase.LIVE:
			var slam_u := 1.0 - clampf(_t / maxf(PRIMARY_LIVE, 0.05), 0.0, 1.0)
			_body.position.y = _body_rest_y - 0.16 * slam_u * motion
			_body.rotation.x = deg_to_rad(16.0 * slam_u) * motion
		else:
			_body.position.y = _body_rest_y + 0.04 * absf(sin(_pose_clock * 2.1)) * motion
			_body.rotation.x = 0.0
	if _slab == null or beached:
		return
	var slab_slam := -0.22 * (1.0 - clampf(_t / maxf(PRIMARY_LIVE, 0.05), 0.0, 1.0)) * motion if phase == Phase.LIVE and motion > 0.0 else 0.0
	_slab.position.y = CREW_HALF + 0.6 + 1.0 * lift + slab_slam
	_slab.rotation.x = -0.3 * lift + (0.28 * (1.0 - clampf(_t / maxf(PRIMARY_LIVE, 0.05), 0.0, 1.0)) * motion if phase == Phase.LIVE else 0.0)


func _plant_stake() -> void:
	if staked or rim.is_empty() or not RosterHighdraft.grown(self):
		return
	staked = true
	_tug_stake_temp = false
	_spawn_stake_node()


func _ensure_tug_stake() -> void:
	if is_instance_valid(stake):
		return
	_tug_stake_temp = true
	_spawn_stake_node()


func _spawn_stake_node() -> void:
	if world_root == null:
		return
	var back_dir: Vector3 = (rim["dir"] as Vector3) if not rim.is_empty() else -_tug_dir
	var back := global_position - back_dir * STAKE_BACK
	stake = Node3D.new()
	stake.name = "BallastStake"
	world_root.add_child(stake)
	stake.global_position = Vector3(back.x, terrain.height(back.x, back.z) if terrain != null else back.y, back.z)
	var stake_mi := _cylinder(0.14, 1.5, Palette.BRASS, Vector3(0.0, 0.75, 0.0), 0.9, stake)
	if stake_mi != null and stake_mi.material_override is StandardMaterial3D:
		Palette.surface_grain(stake_mi.material_override as StandardMaterial3D)


func _watch_stake() -> void:
	if not is_instance_valid(stake):
		return
	var ball := _real_ball()
	if Vector2(ball.x - stake.global_position.x, ball.z - stake.global_position.z).length() <= STAKE_REACH \
			and absf(ball.y - stake.global_position.y) < 2.5:
		var during_tug := tug_active
		_tug_stake_temp = false
		_snap_stake()
		if during_tug:
			_catapult_off_cliff()


func _catapult_off_cliff() -> void:
	tug_active = false
	_counter_tug = false
	catapults += 1
	broken_by = "stake_catapult"
	last_catapult = {"at": global_position, "frame": Engine.get_physics_frames()}
	weight = BRACE_WEIGHT
	var out_dir: Vector3 = (rim["dir"] as Vector3) if not rim.is_empty() else -_tug_dir
	out_dir.y = 0.0
	out_dir = out_dir.normalized() if out_dir.length() > 0.1 else Vector3.FORWARD
	knock(out_dir + Vector3.UP * 0.45, CATAPULT_KNOCK)
	if fleet != null:
		fleet.discover("ring_out", global_position)


func _snap_stake() -> void:
	if is_instance_valid(stake):
		stake.queue_free()
	stake = null


static func _parts() -> Array:
	if _shared.is_empty():
		_shared = EnemyCasting.parts("res://assets/models/world_three/enemy_ballast_heavy.glb", "ballast_heavy")
	return _shared


func _exit_tree() -> void:
	_snap_stake()
	super._exit_tree()
