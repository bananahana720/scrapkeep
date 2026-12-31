extends "res://src/combat/enemy.gd"

const Roster := preload("res://src/combat/roster.gd")
const TelegraphRecord := preload("res://src/combat/telegraph_record.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const OnTheHook := preload("res://src/combat/on_the_hook.gd")
const PackPressure := preload("res://src/combat/pack_pressure.gd")
const WaitingPlaces := preload("res://src/combat/waiting_places.gd")
const AbilityState := preload("res://src/core/ability_state.gd")
const CrewLamp := preload("res://src/presentation/crew_lamp.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")
const CraftGeo := preload("res://src/combat/elite_affixes.gd")
const Footprint := preload("res://src/combat/enemy_footprint.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const WayOut := preload("res://src/combat/way_out.gd")
const WayRound := preload("res://src/combat/way_round.gd")


static func reset_for_tests() -> void:
	pass


static func _build_lathe_mesh(rings: Array, segs := 12) -> ArrayMesh:
	return CraftGeo.lathe_mesh(rings, segs)


static func _head_mesh() -> ArrayMesh:
	var r := HEAD_RADIUS
	return CraftGeo.lathe_mesh([
		[-r, 0.0], [-r * 0.72, r * 0.76], [0.0, r * 1.04],
		[r * 0.68, r * 0.78], [r, 0.0],
	], 10)


static func _ear_mesh() -> ArrayMesh:
	return CraftGeo.lathe_mesh([
		[-0.17, 0.0], [-0.17, 0.13], [0.04, 0.075], [0.17, 0.0],
	], 6)

enum Phase { ROAM, WARN, LIVE }

const INTERRUPT := 10.0
const STRIDE_RAMP := 0.15
# No gun shoves a heavy machine faster than this.
const GUN_SHOVE := 4.0
const GAIT_SKIP := ["linker"]
const STAGGER_WINDOW := 1.25
# Half a turn of the model: this long before it may strike again it looks round, whatever is left of the time.
const LOOK_ROUND_S := PI / EnemyGait.TURN_RATE
# How far it sinks meanwhile, against the slump of a stunned one.
const LOOK_ON_SLUMP := 0.6
const STATE_PRIORITY := [0, 1, 3]
const KNOCK_PRIORITY := 2
const BREAK_PRIORITY := 4
const CREW_RADIUS := 0.8
const CREW_HALF := 1.1
const HEAD_RADIUS := 0.38
# Their solid parts lie where they are drawn, so solid and picture turn as one, also while they only watch the ball.
# A turn that would press a part into the ball waits.
const TURNS_WHOLE := ["mag_trapper", "hooker", "ramp_flipper", "drill_crew", "lamp_swarm"]
# So long after a blow its pose stays (SPENT_HOLD in machine_body.gd).
const SPENT_S := 0.6
# So near the ball two machines hold it between them, so far off the second is looked for, and so fast they part.
const HELD_GAP := 0.5
const HELD_NEAR := Tuning.RADIUS + HELD_GAP
const HELD_REACH := 6.0
const LET_OUT_MPS := 12.0
# Held back this long, or no further than STANDS_M in that time, a machine goes another way.
const OTHER_SIDE_AFTER_S := 5.0
const STANDS_M := 1.0
# It is at a place of its way round when this near, and looks anew when the ball went this far.
const ROUND_THERE_M := 0.6
const ROUND_STALE_M := 5.0
# With no way round found it does not search again for this long.
const LOOK_AGAIN_S := 10.0
# So far along the wind-up it stands in that pose.
const WOUND_UP := 0.25
const TAG_SIZE := Vector3(0.36, 0.24, 0.06)

var holds
var fleet
var row := {}
var phase := Phase.ROAM
var warned := 0
var caught := 0
var last_warn := 0.0
var broken_by := ""
var caught_live := 0

var walk_speed := 3.8
var keep_near := 9.0
var keep_far := 24.0
var attack_range := 22.0
var warn_seconds := 1.0
# A warning made longer for a narrow place, and what it was before.
var _longer_warn := 0.0
var _own_warn := 0.0
var _room_mark := 0
# Seconds since a blow was first held back for want of a way out, with none begun since. Below zero: none was.
var _held_back := -1.0
# The sides of the ball it was held back on since its last blow.
var _held_from: Array[Vector3] = []
var _way_round: WayRound
var _stood_at := Vector3.INF
var _stood_s := 0.0
var _look_again_s := 0.0
var _room_s := 0.0
var _settling := false
var live_seconds := 1.0
var rest_seconds := 3.0
var first_rest := 1.5
var interruptible := true
var impact_resist := 1.0
var stun_left := 0.0:
	set(value):
		var starting := value > 0.0 and stun_left <= 0.0
		stun_left = value
		if starting:
			_stun_tick = Engine.get_physics_frames()
			_stride = Vector3.ZERO
			_lod_steer = Vector3.ZERO
			_sync_step_rate()
var _stun_tick := -1
var staggers := 0
var recovery_seconds := TelegraphRecord.RECOVERY
var recover_left := 0.0
var _look_on := 0.0
var _look_on_left := 0.0
var _keeps_to_mark := false

var bounty_home := Vector3.INF
var bounty_wake := 30.0
var bounty_leash := 40.0
var bounty_return_speed := 9.0
var bounty_woken := false
var bounty_met := false
var bounty_seat := Vector3(0.0, 2.35, -0.5)

var _t := 0.0
var _rest := 0.0
var _aim_yaw := INF
var _work_face := Vector3.INF
var _strafe := 1.0
var _crew: MeshInstance3D
var _stride := Vector3.ZERO
var _stride_goal := Vector3.ZERO
var _eye: Node3D
var _crew_built := false
var _rim_parts: Array[int] = []
# Its solid parts from enemy_footprint.gd, and the same again for a kind that lays one down or swings one away.
var _solid_parts: Array[int] = []
var _loose_parts: Array[int] = []
# Which of its parts are too thin for a solid, and the size it had when that was looked up.
var _thin_parts: Array = []
var _thin_at := 0.0
# Counted by the machine itself, so the same fight goes the same way whenever it starts.
var _fit_turn := 0
var _spent_left := 0.0


func setup(target_ref, terrain_ref, root_ref, live_ref: Callable, threat: float, spec_ref := {}) -> void:
	_setup_common(target_ref, terrain_ref, root_ref, live_ref, spec_ref)
	kind = spec.get("kind", "chaser")
	row = Roster.row(kind)
	faction = Roster.faction_of(kind)
	holds = spec.get("holds")
	fleet = spec.get("fleet")
	if holds != null and not holds.released.is_connected(_on_hold_released):
		holds.released.connect(_on_hold_released)
	_work_face = Vector3.INF
	_strafe = float(get_meta("bot_strafe")) if has_meta("bot_strafe") else _spawn_order_sign()
	phase = Phase.ROAM
	_own_warn = 0.0
	_held_back = -1.0
	_held_from.clear()
	_way_round = null
	_stood_s = 0.0
	_look_again_s = 0.0
	warned = 0
	caught = 0
	last_warn = 0.0
	broken_by = ""
	caught_live = 0
	stun_left = 0.0
	_stun_tick = -1
	staggers = 0
	recover_left = 0.0
	look_on_after_miss(0.0)
	bounty_home = Vector3.INF
	bounty_woken = false
	bounty_met = false
	_t = 0.0
	_stride = Vector3.ZERO
	_stride_goal = Vector3.ZERO
	rotation = Vector3.ZERO
	_aim_yaw = INF
	var stage_threat: float = spec.get("stage_threat", threat)
	_configure(stage_threat)
	if spec.has("stage_threat"):
		_set_health(max_hp / stage_threat * threat)
	keep_far = minf(keep_far, attack_range * 0.9)
	_rest = first_rest
	if not _crew_built:
		_crew_built = true
		_build_crew()
		_build_tool()
		PaintKeep.hold(_material)
		var parts := Footprint.attach(self, kind, half_height)
		_solid_parts = parts
		if kind in ["ballast_heavy", "gap_net"]:
			_rim_parts = parts
		if Footprint.has_loose_parts(kind):
			_loose_parts = parts
		EnemyModelKit.dress_enamel(kind, _material)
		# A crew machine has its own lamp.
		if machine == null:
			_eye = CrewLamp.fit(reaction_pivot, kind, world_root)
	else:
		radius = CREW_RADIUS
		half_height = CREW_HALF
		if _crew != null and is_instance_valid(_crew):
			_crew.visible = true
		if machine != null:
			machine.settle()
		_reset_tool_for_pool()
		if _eye != null and is_instance_valid(_eye):
			_eye.visible = true
			_eye.go_out()
	_fit_turn = 0
	_level_solid()
	if walk_speed > 0.0 and not kind in GAIT_SKIP:
		if _gait == null:
			_gait = EnemyGait.new()
			_gait.whole = kind in TURNS_WHOLE
		_gait.steps = machine == null and not EnemyClips.ROWS.has(kind) and Roster.CHASSIS.get(kind, {}).get("move_class", "") != "airborne"
		_sync_counter_reaction_bus()


# The ball can hit an overhang, but only the feet can support a crew on a rim.
# Exclude the overhang only from the crew's own sweep, never from ball contacts.
func _slide_body() -> void:
	if _rim_parts.is_empty() or (is_on_floor() and not is_knocked()):
		super()
		return
	for owner_id in _rim_parts:
		shape_owner_set_disabled(owner_id, true)
	super()
	for owner_id in _rim_parts:
		shape_owner_set_disabled(owner_id, false)


func take_rank(rank: Dictionary) -> void:
	super(rank)
	_level_solid()


func _clear_rank() -> void:
	super()
	_level_solid()


func _level_solid() -> void:
	if not _solid_parts.is_empty():
		Footprint.level(self, kind, half_height / body_size, _solid_parts)
		fit_solid(0.0)


# Whether this part of its solid is not there just now. The part names the poses of the blow it belongs to. Told by the
# fight and not by the picture, so the same fight goes the same way however the machine is drawn.
func solid_part_out(part: String) -> bool:
	return not part.contains(solid_pose())


func solid_pose() -> String:
	match phase:
		Phase.WARN:
			return "windup" if attack_progress() > WOUND_UP else "rest"
		Phase.LIVE:
			return "strike"
	return "spent" if _spent_left > 0.0 else "rest"


func ground_height(at: Vector3) -> float:
	return terrain.height(at.x, at.z) if terrain != null else -INF


# Brings its solid in line with what stands on it now. A part comes back only when the ball is `clear` metres off.
func fit_solid(clear: float) -> void:
	if not _loose_parts.is_empty():
		var size := global_basis.y.length()
		if not is_equal_approx(size, _thin_at):
			_thin_at = size
			_thin_parts = Footprint.thin_parts(kind, size)
		Footprint.refit(self, kind, half_height / body_size, _loose_parts, _real_ball() if clear > 0.0 else Vector3.ZERO, clear, _fit_turn, _thin_parts)
		_fit_turn += 1


# One step of its turn towards this heading.
func turn_to(yaw: float) -> void:
	_turn_body(yaw, warn_seconds)


# The machine gives way, never the ball: a turn that would press a solid part into the ball waits.
func _turn_body(yaw: float, half_turn_seconds: float) -> void:
	var before := rotation
	super(yaw, half_turn_seconds)
	if not kind in TURNS_WHOLE or lod_tier != LodTier.NEAR or target == null:
		return
	var ball := _real_ball()
	if global_position.distance_to(ball) > body_reach + Tuning.RADIUS:
		return
	var after := rotation
	var gap := Footprint.gap(self, ball)
	if gap >= Tuning.RADIUS:
		return
	rotation = before
	if gap >= Footprint.gap(self, ball):
		rotation = after


func set_lod_tier(next_tier: int) -> void:
	super.set_lod_tier(next_tier)
	_sync_counter_reaction_bus()


func _sync_counter_reaction_bus() -> void:
	if not is_instance_valid(_reaction_bus):
		return
	var want := not _dead and lod_tier == LodTier.NEAR
	if want:
		if not _reaction_bus.enemy_killed.is_connected(_on_crew_down):
			_reaction_bus.enemy_killed.connect(_on_crew_down)
		if not _reaction_bus.player_hit.is_connected(_on_ball_hit):
			_reaction_bus.player_hit.connect(_on_ball_hit)
		if not _reaction_bus.near_miss.is_connected(_on_missed):
			_reaction_bus.near_miss.connect(_on_missed)
	else:
		if _reaction_bus.enemy_killed.is_connected(_on_crew_down):
			_reaction_bus.enemy_killed.disconnect(_on_crew_down)
		if _reaction_bus.player_hit.is_connected(_on_ball_hit):
			_reaction_bus.player_hit.disconnect(_on_ball_hit)
		if _reaction_bus.near_miss.is_connected(_on_missed):
			_reaction_bus.near_miss.disconnect(_on_missed)


func _spawn_order_sign() -> float:
	if world_root == null:
		return 1.0
	var serial := int(world_root.get_meta("counter_spawn_serial", 0))
	world_root.set_meta("counter_spawn_serial", serial + 1)
	return 1.0 if serial % 2 == 0 else -1.0


func state_name() -> String:
	return ["roam", "warn", "live"][phase]


func interrupt_speed() -> float:
	return INTERRUPT * impact_resist if interruptible else INF


func _braced() -> bool:
	return phase != Phase.ROAM or super()


func state_priority() -> int:
	return STATE_PRIORITY[phase]


func resolve_interrupt(priorities: Array) -> int:
	return AbilityState.strongest(state_priority(), priorities)


func stunned() -> bool:
	return stun_left > 0.0


func _needs_active_physics() -> bool:
	return stunned()


func recovering() -> bool:
	return recover_left > 0.0


# From now on the model keeps looking along a charge that hit nothing for this long, and shows its back. Only the
# look: steps, attacks and pauses stay as they are. 0: it looks round at once, as every machine does unasked.
func look_on_after_miss(seconds: float) -> void:
	_look_on = seconds
	_look_on_left = minf(_look_on_left, seconds)


func looking_on() -> bool:
	return _look_on_left > 0.0 and _rest > LOOK_ROUND_S


# False if nobody asked for it.
func _look_along_miss() -> bool:
	_look_on_left = _look_on
	if _look_on > 0.0 and _gait != null:
		_gait.committed()
	return _look_on > 0.0


# The body turns to its mark during the warning. The model of one that may have looked on goes there ahead of it, to the
# end of the warning, whatever becomes of its part meanwhile.
func _look_at_mark() -> void:
	if _keeps_to_mark and _gait != null and is_finite(_aim_yaw):
		_gait.aim(_aim_yaw)


func _hang_share() -> float:
	return LOOK_ON_SLUMP if phase == Phase.ROAM and looking_on() else 0.0


func _configure(threat: float) -> void:
	_set_health(40.0 * threat)


func _build_tool() -> void:
	pass


func _wants_attack(to_ball: Vector3) -> bool:
	return to_ball.length() <= attack_range and _on_its_feet()


func _commit(_to_ball: Vector3) -> Node3D:
	return null


func _go_live() -> void:
	pass


func _warn_progress() -> float:
	return _t / warn_seconds


func windup_run() -> float:
	return clampf(_t / maxf(warn_seconds, 0.001), 0.0, 1.0) if phase == Phase.WARN else -1.0


func _live(_delta: float) -> bool:
	return true


# A strike that nothing broke off, just before it ends.
func _ran_its_course() -> void:
	pass


func _on_end() -> void:
	pass


func _pose() -> void:
	pass


const SEEK_LEAD_S := 1.0


func _seek(to_ball: Vector3) -> Vector3:
	var lead := PackPressure.lead_now(spec.get("pressure", {}), target)
	if lead <= 0.0:
		return to_ball
	var at: Vector3 = PackPressure.predict(target, SEEK_LEAD_S * lead) - global_position
	return Vector3(at.x, 0.0, at.z)


func is_bounty() -> bool:
	return bounty_home != Vector3.INF


func carry_bounty(home: Vector3, crate: MeshInstance3D) -> void:
	bounty_home = home
	crate.name = "BountyCrate"
	crate.position = bounty_seat


func _wake_bounty() -> void:
	bounty_woken = true
	bounty_met = true


func note_player_bait(cause_tag := "hit") -> void:
	super(cause_tag)
	if is_bounty():
		_wake_bounty()


# Asleep at its post, or walking back to it from past its leash.
func _hauling(to_ball: Vector3) -> bool:
	if not is_bounty():
		return false
	if not bounty_woken and to_ball.length() <= bounty_wake:
		_wake_bounty()
	return not bounty_woken or _past_leash(to_ball)


func _past_leash(to_ball: Vector3) -> bool:
	var ball := global_position + to_ball
	return Vector2(ball.x - bounty_home.x, ball.z - bounty_home.z).length() > bounty_leash


func _haul(_to_ball: Vector3) -> Vector3:
	if not bounty_woken:
		return Vector3.ZERO
	var back := bounty_home - global_position
	back.y = 0.0
	if back.length() <= 2.0:
		bounty_woken = false
		return Vector3.ZERO
	return back.normalized() * bounty_return_speed


func _roam(to_ball: Vector3) -> Vector3:
	var distance := to_ball.length()
	if distance < 0.1:
		return Vector3.ZERO
	var toward := to_ball / distance
	var far_side := minf(keep_far, PackPressure.HOLD_M) if LandingBook.fight_cap() > 0 else keep_far
	var go := toward.cross(Vector3.UP) * _strafe * walk_speed * 0.5
	if distance > far_side:
		go = toward * walk_speed
	elif distance < keep_near:
		go = -toward * walk_speed
	var room := _waiting_room()
	if room >= PackPressure.WAIT_M:
		var near := clampf(keep_near, PackPressure.WAIT_M + 0.5, PackPressure.HOLD_M)
		if attack_range >= PackPressure.WAIT_M + 1.0:
			near = minf(near, attack_range - 0.5)
		var own := WaitingPlaces.toward(self, _ball(), near, walk_speed)
		if own != Vector3.INF:
			go = own
	return PackPressure.elbow_room(go, global_position, target, walk_speed, room)


# Its way round something solid, or to another side of the ball. Until that is found it goes on as before.
func _along_way_round(roam: Vector3) -> Vector3:
	if _way_round == null:
		return roam
	if WayRound.flat(_way_round.goal, _ball()) > ROUND_STALE_M or _way_round.failed:
		_look_again_s = LOOK_AGAIN_S if _way_round.failed else 0.0
		_way_round = null
		_held_from.clear()
		return roam
	if not _way_round.found:
		_way_round.look()
		return roam
	while not _way_round.points.is_empty() and WayRound.flat(_way_round.points[0], global_position) < ROUND_THERE_M:
		_way_round.points.pop_front()
	if _way_round.points.is_empty():
		_way_round = null
		return roam
	return ((_way_round.points[0] - global_position) * Vector3(1.0, 0.0, 1.0)).normalized() * walk_speed


# After some seconds in which it got nowhere, or no blow from here left the ball a way out, it goes another way.
func _notice_standing(delta: float, wanted: Vector3) -> void:
	_look_again_s -= delta
	if _look_again_s > 0.0 or walk_speed <= 0.0 or lod_tier != LodTier.NEAR or (_way_round != null and not _way_round.found):
		_stood_s = 0.0
		return
	if _held_back >= OTHER_SIDE_AFTER_S and _way_round == null:
		_held_back = -1.0
		_held_from.append((global_position - _ball()) * Vector3(1.0, 0.0, 1.0))
		_go_round()
		return
	if _stood_s == 0.0 or wanted.length() < walk_speed * 0.4 or WayRound.flat(global_position, _stood_at) > STANDS_M:
		_stood_s = 0.0
		_stood_at = global_position
	_stood_s += delta
	if _stood_s >= OTHER_SIDE_AFTER_S:
		_go_round()


func _go_round() -> void:
	_stood_s = 0.0
	_way_round = WayRound.new(self, _ball(), clampf(attack_range * 0.8, keep_near, maxf(keep_near, keep_far)), _held_from)


# Zero outside a big fight. One that strikes from close up comes in only while
# it could be let in.
func _waiting_room() -> float:
	if LandingBook.fight_cap() <= 0:
		return 0.0
	if attack_range > 0.0 and attack_range < PackPressure.WAIT_M and _rest <= 0.0 and AttackBudget.may_come_in(self):
		return attack_range - 0.5
	return PackPressure.WAIT_M


func break_attack() -> void:
	if phase != Phase.ROAM:
		_stagger()


func knockdown(seconds: float, direction := Vector3.UP, force := 14.0) -> void:
	if _dead:
		return
	_stagger()
	stun_left = maxf(stun_left, seconds)
	_rest = maxf(_rest, seconds)
	super(seconds, direction, force)


func knock(direction: Vector3, force: float) -> void:
	super(direction, force)
	if phase == Phase.WARN and not _dead and _knocked_speed() >= interrupt_speed() and resolve_interrupt([KNOCK_PRIORITY]) == 0:
		_stagger()


# An impact holds the pose, but the opening starts when the knock lands.
func advance_frozen_time(delta: float) -> void:
	if stunned() and _in_play() and is_hitstop_frozen():
		_step_timers(delta)


func _step_timers(delta: float) -> void:
	var tick := Engine.get_physics_frames()
	if tick == _stun_tick:
		return
	if stun_left > 0.0:
		_stun_tick = tick
		stun_left -= delta
		if stun_left < 0.000001:
			stun_left = 0.0
	_spent_left = maxf(0.0, _spent_left - delta)
	if phase == Phase.ROAM:
		_rest -= delta
		recover_left = maxf(0.0, recover_left - delta)
		_look_on_left = maxf(0.0, _look_on_left - delta)


func _physics_process(delta: float) -> void:
	var elapsed := should_step_lod(delta)
	if elapsed > 0.0:
		_stride_goal = Vector3.ZERO
		_step_counter(elapsed, _lod_motion_dt if _lod_motion_dt > 0.0 else delta)
		# Roam and commit can both aim. Only commit the last turn.
		if is_finite(_aim_yaw):
			_turn_body(_aim_yaw, PI / EnemyGait.TURN_RATE if phase == Phase.ROAM and kind in TURNS_WHOLE else warn_seconds)
		if target != null:
			fit_solid(Tuning.RADIUS)


# Work lasts one steering decision. Incoming knocks and windups still win.
func work_at(spot: Vector3, machine: Vector3) -> void:
	if phase == Phase.ROAM and not stunned() and rally_to(spot, 0.3):
		_work_face = machine
		_rest = maxf(_rest, 0.45)


func _committed() -> bool:
	return phase != Phase.ROAM or super()


func _step_counter(delta: float, tick_dt: float) -> void:
	_update_flash(delta)
	if not _in_play() or target == null:
		_idle(delta)
		return
	_t += delta
	if _held_back >= 0.0:
		_held_back += delta
	var open := recovering()
	_step_timers(tick_dt if stunned() else delta)
	var to_ball := _flat_to_ball()
	match phase:
		Phase.ROAM:
			var working := _work_face.is_finite()
			var seek := _work_face - global_position if working else _seek(to_ball)
			_work_face = Vector3.INF
			if stunned():
				_move(delta, Vector3.ZERO)
			else:
				var roam := Vector3.ZERO if open or working else (_haul(seek) if _hauling(seek) else _roam(seek))
				# In its pause after a blow it stands still for the ball, also on the side the way out leads to.
				if walk_speed > 0.0 and not open and LandingBook.in_exit(global_position):
					roam = LandingBook.around(global_position, _strafe) * walk_speed
				if lod_tier == LodTier.NEAR and kind not in Roster.PACK_LEADERS:
					roam = _spaced_approach(roam, Engine.get_physics_frames())
				roam = _along_way_round(roam)
				_notice_standing(delta, roam)
				if OnTheHook.holds(self):
					roam = Vector3.ZERO
				if _lod_horde_active and lod_tier == LodTier.MID:
					_stride_goal = roam
				_move(delta, _ramp(tick_dt if _stride_goal != Vector3.ZERO else delta, roam))
				_strode()
			var watches := _gait != null and not looking_on() and not stunned() and _knocked_speed() < 1.0 and seek.length() > 0.5
			if kind in TURNS_WHOLE:
				_aim_yaw = _facing_yaw(seek) if watches else INF
			elif watches:
				_gait.aim(_facing_yaw(seek))
			if not working and not stunned() and not open and _rest <= 0.0 and _knocked_speed() < 1.0 and not _hauling(seek) and _wants_attack(seek):
				if not WayOut.busy() and AttackBudget.ask(self, attack_lead(seek), attack_hurts()):
					_warn(seek)
			else:
				AttackBudget.withdraw(self)
		Phase.WARN:
			_stride = Vector3.ZERO
			_look_at_mark()
			_move(delta, Vector3.ZERO)
			var tele := telegraph()
			if tele != null:
				tele.set_progress(_warn_progress())
			if tele == null:
				_end()
			elif _t >= warn_seconds:
				last_warn = _t
				phase = Phase.LIVE
				_t = 0.0
				caught_live = 0
				_facts_phase(PHASE_STRIKE)
				_go_live()
		Phase.LIVE:
			_move(delta, _live_motion(to_ball))
			var asks := []
			if broken_by != "":
				asks.append(BREAK_PRIORITY)
			if _knocked_speed() >= interrupt_speed():
				asks.append(KNOCK_PRIORITY)
			if resolve_interrupt(asks) >= 0:
				_end()
			elif not _live(delta) or _t >= live_seconds:
				_ran_its_course()
				_end()
	_pose()
	if _eye != null:
		_eye.watch(delta, _t / maxf(warn_seconds, 0.001) if phase == Phase.WARN else (1.0 if phase == Phase.LIVE else 0.0))


# Continue accelerating between steering decisions. Holding the first slow
# step for a full stride leaves a gap when the front rank breaks.
func _continue_stride(dt: float) -> Vector3:
	if _stride_goal != Vector3.ZERO and _lod_steer != Vector3.ZERO and _lod_steer != _stride_goal \
			and lod_tier == LodTier.MID and _lod_horde_active and phase == Phase.ROAM:
		_lod_steer = _ramp(dt, _stride_goal)
	return _lod_steer


func _ramp(delta: float, desired: Vector3) -> Vector3:
	_stride = _stride.move_toward(desired, maxf(walk_speed, desired.length()) / STRIDE_RAMP * delta)
	return _stride


func _strode() -> void:
	var share := walk_share()
	# A gun's shove or slowing is not a stop: the legs keep their pace under it and pick it up where they left it.
	if share < 1.0 and _knocked_speed() < GUN_SHOVE:
		return
	var moved := Vector3(velocity.x, 0.0, velocity.z)
	if _knocked_speed() >= 1.0 or moved.length() < _stride.length():
		_stride = moved


func _move_hover(delta: float, climb: float) -> void:
	if lod_tier == LodTier.NEAR:
		_step_clear_of_iron()
	else:
		# Distant hulls have no collision mask. A sparse step can span several physics frames.
		var motion := velocity * delta
		if lod_tier == LodTier.MID and _lod_horde_active and phase == Phase.ROAM and _knocked_speed() < 1.0:
			motion += _lod_separation * delta
		if climb > 0.0:
			motion.y = velocity.y * (1.0 - exp(-climb * delta)) / climb
		global_position += motion
	_knock = _knock.move_toward(Vector3.ZERO, KNOCK_DECAY * delta)


func _idle(delta: float) -> void:
	_move(delta, Vector3.ZERO)


# The machine gives way, never the ball: with the ball held between two machines, each goes away from the other, and a
# knock carries it that way too.
func _move(delta: float, desired: Vector3) -> void:
	var out := Vector3.ZERO
	# Most stand too far from the ball to hold it: that is asked first.
	if lod_tier == LodTier.NEAR and target != null and global_position.distance_to(_real_ball()) <= maxf(body_reach, radius) + HELD_NEAR:
		out = _off_a_held_ball()
	if out != Vector3.ZERO:
		if _knocked_speed() >= 1.0:
			# Never so fast that parting itself breaks off its blow.
			_knock = out * maxf(_knocked_speed(), minf(LET_OUT_MPS, interrupt_speed() - 0.1)) + Vector3.UP * _knock.y
		desired = out * LET_OUT_MPS
	super(delta, desired)


# Only for one that is near the ball.
func _off_a_held_ball() -> Vector3:
	if not kind in TURNS_WHOLE or _movement_index == null:
		return Vector3.ZERO
	var ball := _real_ball()
	if Footprint.body_gap(self, ball, radius) > HELD_NEAR:
		return Vector3.ZERO
	var out := Vector3.ZERO
	for other: Node3D in _movement_index.query_radius(ball, HELD_REACH, 0.0, self):
		var apart := (global_position - other.global_position) * Vector3(1.0, 0.0, 1.0)
		var between := apart.dot(ball - other.global_position) > 0.0 and apart.dot(global_position - ball) > 0.0
		if apart.length() > 0.1 and between and Footprint.body_gap(other, ball, other.radius) <= HELD_NEAR:
			out += apart.normalized()
	return out.normalized()


func _live_motion(_to_ball: Vector3) -> Vector3:
	return Vector3.ZERO


# Whether the next attack can damage the ball at all.
func attack_hurts() -> bool:
	return true


# Seconds from starting the next attack to the earliest it can hurt the ball.
func attack_lead(_to_ball: Vector3) -> float:
	return warn_seconds


# Seconds a slow ball gets on top of this warning, because a wall or a slope makes its way out longer. INF when no way
# leads out: such a blow does not begin. A row with `fixed_warning` always strikes on its own time.
func _room_for(mark: Node3D, warn_s: float) -> float:
	var player = _player()
	if player == null or spec.get("fixed_warning", false) or not LandingBook.slow() or not player.state.on_floor() or not attack_hurts():
		return 0.0
	var water = get_tree().get_first_node_in_group(WayOut.WATER_GROUP)
	return WayOut.more_time(mark.descriptor(), player.body(), warn_s, water.current if water != null else Callable())


# Settles once for each mark how long it warns, before anybody hears or sees of it. False when it must not begin.
func _makes_room(mark: Node3D) -> bool:
	if mark.get_instance_id() != _room_mark:
		_room_mark = mark.get_instance_id()
		_room_s = _room_for(mark, warn_seconds)
		if _room_s > 0.0 and _room_s < INF:
			_own_warn = warn_seconds
			_longer_warn = warn_seconds + _room_s
			warn_seconds = _longer_warn
	return _room_s < INF


func _facts_begin(tele: Node3D, managed := false) -> void:
	if not _settling or _makes_room(tele):
		super(tele, managed)


func _warn(to_ball: Vector3) -> void:
	if _own_warn > 0.0 and is_equal_approx(warn_seconds, _longer_warn):
		warn_seconds = _own_warn
	_own_warn = 0.0
	_settling = true
	var tele := _commit(to_ball)
	_settling = false
	if tele != null and not _makes_room(tele):
		_clear_telegraph()
		_on_end()
		tele = null
		if _held_back < 0.0:
			_held_back = 0.0
	if tele == null:
		AttackBudget.release(self)
		_rest = 0.5
		return
	_held_back = -1.0
	_held_from.clear()
	_way_round = null
	_voice(tele)
	if _own_warn > 0.0 and tele.warn_seconds > 0.0:
		tele.warn_seconds = warn_seconds
	_facts_manage(tele)
	warned += 1
	broken_by = ""
	phase = Phase.WARN
	if _gait != null:
		_gait.hold()
	_look_on_left = 0.0
	_keeps_to_mark = _look_on > 0.0
	_look_at_mark()
	_t = 0.0


func _voice(tele: Node3D) -> void:
	var motif := _motif()
	tele.owner_voice = Roster.voiced(String(Roster.faction(faction)["voice"]), motif)
	tele.mechanic_tag = Roster.voiced(String(row.get("tag", "")), motif)


func _motif() -> String:
	var player = _player()
	if player == null or player.class_def == null:
		return ""
	return String(player.class_def.motif)


func _on_hold_released(source_id: int, _kind: String, reason: String) -> void:
	if source_id != get_instance_id() or not reason in holds.PLAYER_BREAKS:
		return
	broken_by = reason
	_on_broken(reason)


func _on_broken(_method: String) -> void:
	pass


func stagger() -> void:
	_stagger()


func prime_attack() -> void:
	_rest = 0.0
	recover_left = 0.0
	stun_left = 0.0


func _stagger() -> void:
	_end()
	staggers += 1
	_stun_tick = Engine.get_physics_frames()
	stun_left = STAGGER_WINDOW
	_rest = maxf(_rest, STAGGER_WINDOW)


func _end() -> void:
	recover_left = recovery_seconds if phase == Phase.LIVE else 0.0
	_spent_left = SPENT_S if phase == Phase.LIVE else 0.0
	_facts_end(false)
	if holds != null and holds.held(self):
		holds.release(self, "expired")
	_on_end()
	_clear_telegraph()
	AttackBudget.release(self)
	phase = Phase.ROAM
	_t = 0.0
	_rest = rest_seconds * float(spec.get("rest_scale", 1.0)) * float(spec.get("pressure", {}).get("rest", 1.0))


func _catch(max_seconds := 0.0, shove := Vector3.ZERO, anchor = null) -> bool:
	if holds == null:
		return false
	var fresh: bool = not holds.held(self)
	var ok: bool = holds.catch(self, String(row["mechanic"]), row["breaks"], max_seconds, shove, anchor)
	if ok and fresh:
		caught += 1
		caught_live += 1
	return ok


func _pull(accel: Vector3) -> bool:
	return holds != null and holds.pull(self, accel)


func _holding() -> bool:
	return holds != null and holds.held(self)


func _release(reason := "left") -> void:
	if holds != null:
		holds.release(self, reason)


const NOTICE_DOWN := 12.0
const NOTICE_HIT := 18.0
const NOTICE_MISS := 25.0


func _noticing() -> bool:
	return _gait != null and not _dead and EnemyMotion.active()


func _on_crew_down(_kind: String, at: Vector3, _scrap: int) -> void:
	if _dead or lod_tier != LodTier.NEAR:
		return
	var from := Vector3(at.x - global_position.x, 0.0, at.z - global_position.z)
	if not _noticing() or from.length() > NOTICE_DOWN or from.length() < 0.5:
		return
	if phase == Phase.ROAM:
		_gait.glance(_facing_yaw(from))
	if _react_row.is_empty():
		react("flinch", -from, false, false)


func _on_ball_hit(_amount: float, _source: String) -> void:
	if _dead or lod_tier != LodTier.NEAR:
		return
	if _noticing() and _flat_to_ball().length() <= NOTICE_HIT:
		_gait.hop()


func _on_missed(_threat_kind: String, at: Vector3) -> void:
	if _dead or lod_tier != LodTier.NEAR:
		return
	if not _noticing() or not _just_struck() or global_position.distance_to(at) > NOTICE_MISS:
		return
	for other in AttackBudget.nearby_units(at, NOTICE_MISS, get_tree(), "enemy"):
		if other != self and other.has_method("_just_struck") and other._just_struck() \
				and other.global_position.distance_to(at) < global_position.distance_to(at):
			return
	if _react_row.is_empty():
		react("flinch", _flat_to_ball(), false, false)


func _just_struck() -> bool:
	return phase == Phase.LIVE or recovering()


func _real_ball() -> Vector3:
	return holds.player.ball_position() if holds != null else _ball()


func _ahead(seconds: float, reach: float) -> Vector3:
	var at := _ball()
	if target == null or not target.has_method("planar_velocity"):
		return at
	var keep := float(spec.get("pressure", {}).get("lead_cruise", 1.0))
	seconds *= PackPressure.lead_now({"lead": 1.0, "lead_cruise": keep}, target)
	var on: Vector3 = PackPressure.predict(target, seconds) - at
	on.y = 0.0
	return at + on.limit_length(reach)


func _player() -> Variant:
	return holds.player if holds != null else null


func _reset_tool_for_pool() -> void:
	pass


func reset_for_pool() -> void:
	if holds != null and is_instance_valid(holds):
		if holds.held(self):
			holds.release(self, "source_gone")
		if holds.released.is_connected(_on_hold_released):
			holds.released.disconnect(_on_hold_released)
	if is_instance_valid(_reaction_bus):
		if _reaction_bus.enemy_killed.is_connected(_on_crew_down):
			_reaction_bus.enemy_killed.disconnect(_on_crew_down)
		if _reaction_bus.player_hit.is_connected(_on_ball_hit):
			_reaction_bus.player_hit.disconnect(_on_ball_hit)
		if _reaction_bus.near_miss.is_connected(_on_missed):
			_reaction_bus.near_miss.disconnect(_on_missed)
	_on_end()
	_reset_tool_for_pool()
	if _eye != null and is_instance_valid(_eye):
		_eye.go_out()
	phase = Phase.ROAM
	_t = 0.0
	_rest = 0.0
	stun_left = 0.0
	recover_left = 0.0
	look_on_after_miss(0.0)
	broken_by = ""
	caught_live = 0
	bounty_home = Vector3.INF
	bounty_woken = false
	bounty_met = false
	_stride = Vector3.ZERO
	_stride_goal = Vector3.ZERO
	rotation = Vector3.ZERO
	_aim_yaw = INF
	super.reset_for_pool()


func _die() -> void:
	super._die()
	_sync_counter_reaction_bus()


func _exit_tree() -> void:
	if holds != null and is_instance_valid(holds) and holds.held(self):
		holds.release(self, "source_gone")
	if is_instance_valid(_reaction_bus) and _reaction_bus.enemy_killed.is_connected(_on_crew_down):
		_reaction_bus.enemy_killed.disconnect(_on_crew_down)
		_reaction_bus.player_hit.disconnect(_on_ball_hit)
		_reaction_bus.near_miss.disconnect(_on_missed)
	super._exit_tree()


func _enamel() -> StandardMaterial3D:
	var mat := Palette.solid(Roster.ANCIENT_ENAMEL)
	mat.metallic = 0.2
	mat.roughness = 0.35
	return mat


func _seam(size: Vector3, at: Vector3, parent: Node3D = self) -> MeshInstance3D:
	return _box(size, Roster.ANCIENT_LIGHT, at, 2.2, parent)


func _build_crew() -> void:
	radius = CREW_RADIUS
	half_height = CREW_HALF
	_crew = _add_capsule(CREW_RADIUS, CREW_HALF * 2.0, Palette.RUST)
	_accent(_head_mesh(), Palette.RUST.darkened(0.15), 0.0, Vector3(0.0, CREW_HALF + 0.2, 0.0), _crew)
	for side in [-1.0, 1.0]:
		_accent(_ear_mesh(), Palette.CHARCOAL, 0.0, Vector3(side * 0.2, CREW_HALF + 0.55, 0.0), _crew)
	_accent(CraftGeo.bevel_box(TAG_SIZE, 0.02), Palette.BRASS, 0.8, Vector3(0.0, 0.3, CREW_RADIUS + 0.02), _crew)


func _box(size: Vector3, color: Color, at: Vector3, energy := 0.0, parent: Node3D = self) -> MeshInstance3D:
	return _accent(CraftGeo.bevel_box(size), color, energy, at, parent)


func _cylinder(r: float, h: float, color: Color, at: Vector3, energy := 0.0, parent: Node3D = self) -> MeshInstance3D:
	return _accent(CraftGeo.bevel_cyl(r, r, h), color, energy, at, parent)


func _facing(to_ball: Vector3) -> void:
	if to_ball.length() > 0.5:
		_aim_yaw = _facing_yaw(to_ball)
		if _gait != null:
			_gait.committed()


func _settle_look() -> void:
	super._settle_look()
	if _eye != null:
		_eye.go_out()


func _facing_yaw(to_ball: Vector3) -> float:
	return atan2(to_ball.x, to_ball.z)
