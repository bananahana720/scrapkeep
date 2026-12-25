extends "res://src/boss/colossal_boss.gd"

const MonsterHeft := preload("res://src/combat/monster_heft.gd")
const Worlds := preload("res://src/core/worlds.gd")
const WakingFloors := preload("res://src/boss/waking_floors.gd")
const Finale := preload("res://src/boss/waking_finale.gd")
const Lens := preload("res://src/boss/waking_lens.gd")
const BossModel := preload("res://src/boss/boss_model.gd")
const ArenaWakingDress := preload("res://src/presentation/arena_waking_dress.gd")
const Hazard := preload("res://src/boss/hazard.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const AttackRupture := preload("res://src/boss/attack_rupture.gd")
const Rim := preload("res://src/boss/waking_rim.gd")
const BallRules := preload("res://src/movement/ball_rules.gd")

const BOSS_ID := "waking"
const FLOOR_NAMES := ["Sweep", "Sort", "Throw out"]
const CRACKED_CALL := "Slam the cracked plate"
# Said the moment the second or third floor can go, and no longer than it can.
const HOLE_CALL := "Smash through a hole"
const CALLS := ["Crack a floor plate", "Break five floor plates", "Crack plates, dodge sweeper", "Ride up the ramp"]
const FAIR_WARN := 0.9
const BLOW_HEIGHT := 2.2
const BLOW_SECONDS := 0.14
# A slam that did nothing answers too, but not the tail of one that did.
const DULL_AFTER := 0.3
# A roll slower than this is no try. The same leaf says "faster" no more often than this.
const SLOW_FROM := 4.0
const SLOW_AGAIN := 1.5
# How often the machine is heard, and where the look has left it: past the first angle, back inside the second.
const BREATH := 1.8
const LOST_AT := 0.96
const FOUND_AT := 0.79
const KNOCK_PLACE := "waking_bolts"
# Where a ball that left the arena may come back: turns from the place it left by, nearest first.
const BACK_TURNS := [0.0, 0.3, -0.3, 0.6, -0.6, 0.9, -0.9, 1.2, -1.2, 1.5, -1.5, 1.8, -1.8, 2.1, -2.1, 2.5, -2.5, PI]
const BACK_TURNS_LANE := [0.0, 0.2, -0.2, -0.36]
const BEFORE_FOOT := 0.5
const BACK_OFF_MACHINE := 9.0
const BACK_OFF_CART := 4.0
const BANK_IN := Rim.BANK_IN
# The cut of the rim is in waking_rim.gd.
const BANK_BEND := Rim.BANK_BEND
const BANK_TURN := Rim.BANK_TURN
const BANK_CURL := Rim.BANK_CURL
const BANK_LIP := Rim.BANK_LIP
const BANK_STEPS := Rim.BANK_STEPS
# The highest point of the slope above its lip, at the edge of the floor.
const BANK_RISE := 7.0
const BANK_SEGMENTS := 48
const BANK_COLOR := Color(0.56, 0.50, 0.40)

var floors: WakingFloors
var _floor_bodies := {}
var _center := Vector3.ZERO
var _dropped_at := -INF
var _drop_height := 0.0
var _arena_dress
var _sieve: ArenaWakingDress.Sieve
var attacks: Array = []
var _motion := AttackRupture.Motion.new()
var _phases: FightPhases
var _slam := Vector3.INF
var _last_broom := -INF
var _rolls_on := -1
var _rolls_best := 0.0
var _rolls_asked := 0.0
var _told_slow := {}
var _open_said := false
var _last_chip := -INF
var _finale := Finale.new()
var _lens := Lens.new()
# Where the last scene plays, from the middle of the hall. Not given, it picks its own place.
var stage_at := Vector3.INF
var _quiet := false
var _promised := false
# The ball has rolled out through the way out.
var _left := false
var _blow: Node3D
var _blow_spent := false
var _struck_at := -INF
var _breath := 0.0
var _behind := false
var _strips: Array[Node3D] = []
var _falling := false
var _last_speed := 0.0
var _trace_enabled := OS.get_environment("WAKING_TRACE") == "1"
var _swing_pass := -1
var _landed_at := -INF
var _from_bank := false
# What leads a ball back that is thrown out over the rim.
var rim := Rim.new()
# How hard the rim pushes a slow ball back in at this moment.
var gave := 0.0
# Whether a ball that was thrown out over the rim is being led back.
var _led := false
var _air: ArenaWakingDress.RimAir = null
# What went past while the ball was up on the bank.
var _passed := {}
var _broom_side := 0.0


func setup(ctx_ref) -> void:
	super(ctx_ref)
	name = "WakingBoss"
	process_priority = 1
	ctx.events.slammed.connect(_slam_at)
	ctx.events.boosted.connect(_boosted)
	ctx.deep_beat.falls.connect(func(beat: Dictionary): _heard(beat, true))
	ctx.deep_beat.struck.connect(_knocked)
	ctx.deep_beat.dropped.connect(func(beat: Dictionary): _heard(beat, false))
	ctx.events.shot_fired.connect(_shot)


func _slam_at(at: Vector3, _strength: float, _flatness: float) -> void:
	if active():
		_slam = at


func _place_ball(center: Vector3, entry_velocity: Vector3) -> void:
	var entry := center + Vector3.UP * (WakingFloors.SPACING * FLOOR_NAMES.size() + ENTRY_LIFT)
	var from := -Vector3(entry_velocity.x, 0, entry_velocity.z).normalized()
	ctx.player.reset_to(entry + (Vector3.BACK if from.is_zero_approx() else from) * ENTRY_R, entry_velocity)


static func prepare_arena() -> void:
	ArenaWakingDress.Sieve.prepare_models()


static func warm_arena() -> bool:
	return ArenaWakingDress.Sieve.warm_models()


static func settle_arena() -> void:
	ArenaWakingDress.Sieve.settle_models()


func enter_arena(entry_velocity: Vector3) -> void:
	super(entry_velocity)
	_center = pad.global_position + Vector3.UP * PAD_THICK * 0.5
	_add_bank(pad)
	_lens.hold(ctx.camera, _center, _bowl_at)
	floors = WakingFloors.new(FLOOR_NAMES)
	_set_difficulty()
	floors.arrive((ctx.player.shown_position() - _center) * Vector3(1, 0, 1), entry_velocity, _gaze())
	_sieve = ArenaWakingDress.Sieve.new()
	add_child(_sieve)
	_sieve.global_position = _center
	for k in range(1, floors.floor_count() + 1):
		var body := StaticBody3D.new()
		body.name = "WakingFloor%d" % k
		body.collision_mask = 0
		ctx.root.add_child(body)
		body.global_position = _center + Vector3.UP * (floors.floor_height(k) - PAD_THICK * 0.5)
		_add_bank(body)
		_sieve.build_floor(body, k, PAD_THICK * 0.5, PAD_RADIUS)
		_floor_bodies[k] = body
	_sieve.line_shaft(ArenaWakingDress.WALL_RADIUS + 1.0)
	_sieve.build_tools()
	_air = ArenaWakingDress.RimAir.new()
	add_child(_air)
	_sieve.lay_walk(PAD_RADIUS, BANK_RISE - 0.05)
	_sieve.pose(floors, floors.floor_height(1))
	warden.collision_layer = 0
	warden.collision_mask = 0
	warden.set_physics_process(false)
	# Nothing on its body gives way. What to hit lies on the floor and is lit there.
	warden.set_meta("guardless", true)
	_seat()
	_phases = FightPhases.new(BOSS_ID, 4, BOSS_ID, ctx.events)
	_phases.enter(1, 0.0)
	warden.set_meta("plate_name", objective_text())
	_arena_dress = ArenaWakingDress.attach(self)
	if _arena_dress != null:
		_sieve.light_machine(_arena_dress.get_node("Eye"), _arena_dress.get_node("Furnace"))
	_trace("start")
	# The first phase is announced like the later ones, so whoever waits for a phase hears of it.
	ctx.events.boss_phase_changed.emit(phase, floors.phase_name())


func exit_arena() -> void:
	_still(false)
	_lens.let_go()
	if is_instance_valid(_arena_dress):
		_arena_dress.release_lights()
	for node in [_arena_dress, _sieve, _air]:
		if is_instance_valid(node):
			remove_child(node)
			node.queue_free()
	_arena_dress = null
	_sieve = null
	_air = null
	for body in _floor_bodies.values():
		_free_body(body)
	_floor_bodies.clear()
	_clear_strips()
	_clear_blow()
	floors = null
	_dropped_at = -INF
	_drop_height = 0.0
	_last_broom = -INF
	_last_chip = -INF
	_told_slow.clear()
	_swing_pass = -1
	_struck_at = -INF
	_breath = 0.0
	_behind = false
	_landed_at = -INF
	_from_bank = false
	_passed.clear()
	_finale = Finale.new()
	_promised = false
	_left = false
	_falling = false
	_slam = Vector3.INF
	_phases = null
	_motion = AttackRupture.Motion.new()
	super()


func _physics_process(delta: float) -> void:
	# The end plays on after the win, while the player rolls where they like.
	if _finale.running():
		gave = 0.0
		clock += delta
		var rolling: Vector3 = ctx.player.shown_position()
		if not _left:
			lead_back((rolling - _center) * Vector3(1, 0, 1), rolling.y - _top())
			_show_air(rolling, delta)
		_play_finale(delta, rolling)
		return
	if not active() or not is_instance_valid(warden):
		return
	clock += delta
	_phases.tick(clock)
	var ball: Vector3 = ctx.player.shown_position()
	var flat := ball - _center
	flat.y = 0.0
	var clearance := ball.y - _top()
	lead_back(flat, clearance)
	give_back(flat, clearance, delta)
	_show_air(ball, delta)
	if _falling and clearance < 2.0 and ctx.player.state.grounded:
		_falling = false
		_landed_at = clock
		_trace("land")
	_step_blow(delta, flat)
	if not active():
		return
	# The Warden's look arrives a little after the Warden.
	BossModel.hide_warden_body(warden)
	if phase == 1 and floors.met_at < 0.0 and (floors.glimpsed or in_picture()):
		floors.meet()
	floors.on_deck = not _falling
	var cue := floors.tick(delta, flat, ctx.player.planar_velocity())
	_step_strips(delta)
	_seat()
	if floors.opening >= 0:
		_clear_strips()
		if clearance < -1.0:
			_advance(phase + 1)
	else:
		# A new floor attacks nobody for its first seconds, but it takes a blow at once.
		_cue(cue, flat, clearance)
		if not active():
			return
		if phase == 4:
			var was_riding := floors.riding
			if floors.ride(ball - _center, ctx.player.state.grounded):
				seat_bolt()
				# The floors work no more. Posed once more, they would lift the bolt again.
				return
			elif was_riding != floors.riding:
				_trace("ramp" if floors.riding else "miss")
		elif not _falling:
			var slam := _slam.is_finite() and absf(_slam.y - _top()) < 2.5
			# Clear a primed seam before the stock slam can plant the ball on it.
			var diving: bool = ctx.player.kit.slamming and ctx.player.state.velocity.y < 0.0
			var burst: bool = diving and clearance < 2.4 and floors.ready(WakingFloors.sector(flat))
			if burst or slam or (clearance < 2.0 and ctx.player.state.grounded):
				var at := Vector3(_slam.x - _center.x, 0, _slam.z - _center.z) if slam else flat
				if floors.strike(at, slam or burst, ctx.player.planar_velocity().length()):
					_struck(at)
					_tell("hit_big")
					if slam or burst:
						_slammed(_deck() + at)
				elif slam and clock - _struck_at > DULL_AFTER:
					_dull(at)
	_watch_rolls(flat, clearance)
	_last_speed = ctx.player.planar_velocity().length()
	if ctx.player.state.grounded:
		_from_bank = flat.length() > BANK_IN + 1.0
	_slam = Vector3.INF
	_sieve.pose(floors, _top() - _center.y, _gaze())
	_say_open()
	_breathe(delta)
	_name_job()
	# A blow on its body counts for nothing and leaves nothing behind.
	warden.posture_model().posture = 0.0
	ctx.flow.boss_plating = live_plating()
	_publish_posture()


# A ball in the air that was thrown out over the rim. The rope is the player's, and what touches something is not in the air.
func lead_back(flat: Vector3, clearance: float) -> void:
	_led = false
	var player = ctx.player
	if player.kit.hooked or player.state.grounded or player.in_set_piece() or player.body().get_contact_count() > 0:
		rim.let_go()
		return
	var push := rim.lead_back(flat, clearance, player.state.velocity, get_physics_process_delta_time())
	if push != Vector3.ZERO:
		_led = true
		player.add_external_accel(push)


# With a boost the pilot goes their own way.
func _boosted(_direction: Vector3) -> void:
	rim.forget()


# A ball that comes back slow from the curl of the rim. Boost, slam and rope end the push until the next time it goes out. The last scene foretells how a ball rolls, so it is left out there.
func give_back(flat: Vector3, clearance: float, delta: float) -> void:
	gave = 0.0
	var player = ctx.player
	if player.kit.hooked or player.kit.slamming or player.in_set_piece():
		rim.forget()
		return
	var push := rim.give_back(flat, clearance, player.state.velocity, _holds_against(flat), delta, player.state.grounded)
	if push != Vector3.ZERO:
		gave = push.length()
		player.add_external_accel(push)


# What pushes the ball at the rim is seen and heard: air that runs inwards.
func _show_air(ball: Vector3, delta: float) -> void:
	var pushing := _led or gave > 0.0
	if pushing and not _air.blows():
		_sound("boost_air", ball, 0.75, -4.0)
	var inward := (_center - ball) * Vector3(1, 0, 1)
	if not inward.is_zero_approx():
		_air.blow(ball, inward.normalized(), pushing, delta)


func air_blows() -> bool:
	return is_instance_valid(_air) and _air.blows()


# The pilot steers outwards or brakes.
func _holds_against(flat: Vector3) -> bool:
	var body = ctx.player.body()
	if body.intent == null:
		return false
	return body.intent.brake_held or (not BallRules.at_rest(body.intent.move) and BallRules.level_way(body.intent, body.drive_basis).dot(flat) > 0.0)


# Where the player looks, level with the deck. The machine moves itself into this
# view. The view is never moved to the machine.
func _gaze() -> Vector3:
	if ctx.camera == null or not ctx.camera.has_method("yaw_basis"):
		return Vector3.FORWARD
	return -ctx.camera.yaw_basis().z


# A slam that hit nothing that counts. A dull knock, dust where it fell, and the leaf that
# would have counted lights up. On a leaf cracked too early the machine itself comes over.
# A roll over a leaf that was no blow because it was too slow. Said when the ball leaves the leaf,
# so whoever still gathers speed on it hears nothing. It knocks low and hollow, dust comes off and
# the ring of the leaf lights up. Nothing cracks.
func _watch_rolls(flat: Vector3, clearance: float) -> void:
	var on := floors.over(flat) if clearance < 2.0 and ctx.player.state.grounded and not _falling else -1
	if on != _rolls_on:
		var leaf := _rolls_on
		if leaf >= 0 and _rolls_asked > 0.0 and _rolls_best > SLOW_FROM and _rolls_best < _rolls_asked \
				and floors.opening < 0 and clock - _struck_at > DULL_AFTER and clock - float(_told_slow.get(leaf, -INF)) > SLOW_AGAIN:
			_told_slow[leaf] = clock
			_sound("clank", _deck() + floors.target(leaf), 0.5, 2.0)
			_sieve.answer_shot(_deck() + floors.target(leaf), leaf)
			_trace("slow")
		_rolls_on = on
		_rolls_best = 0.0
		_rolls_asked = floors.asks_speed(on) if on >= 0 else 0.0
	if on >= 0:
		_rolls_best = maxf(_rolls_best, ctx.player.planar_velocity().length())


# The floor says over its whole width that it can go now. One low bell, once for each time.
func _say_open() -> void:
	var now := _sieve.says_open()
	if now and not _open_said:
		_sound("arena_unlock_bells", _deck(), 0.6, 2.0)
		_trace("open")
	_open_said = now


func says_open() -> bool:
	return _sieve.says_open()


func _dull(at: Vector3) -> void:
	var there := _deck() + at
	_sound("clank", there, 0.5, 2.0)
	if floors.call_machine(at):
		_trace("call")
		_sound("scrap_rip", _sieve.face_at(), 0.6)
		_sieve.answer_shot(there, floors.called, WakingFloors.CALL_SECONDS)
		return
	_trace("dull")
	_sieve.answer_shot(there, floors.next_leaf(), 1.2)


# The plate above the bar says the job of this floor, and on the first one which plate to hit.
func _name_job() -> void:
	var words := objective_text()
	if warden.get_meta("plate_name", "") != words:
		warden.set_meta("plate_name", words)


# Heard from where it stands, all the time, and louder while it is out of the player's view.
func _breathe(delta: float) -> void:
	var to: Vector3 = (_sieve.face_at() - ctx.player.shown_position()) * Vector3(1, 0, 1)
	var off: float = to.angle_to(_gaze()) if not to.is_zero_approx() else 0.0
	_behind = off > (FOUND_AT if _behind else LOST_AT)
	_breath += delta
	if _breath >= BREATH:
		_breath = 0.0
		_sound("seal_ratchet", _sieve.face_at(), 0.6, 8.0 if _behind else 1.0)


# The whole face is before the player's own camera.
func in_picture() -> bool:
	var eye = ctx.camera.get("cam") if ctx.camera != null else null
	return is_instance_valid(eye) and is_instance_valid(_sieve) and eye.is_position_in_frustum(_sieve.face_at())


# Where the machine is, for the arrow at the edge of the picture.
func whereabouts() -> Vector3:
	return _sieve.face_at() if active() and not _finale.running() and is_instance_valid(_sieve) else Vector3.INF


# Where the loose bolts lie that jump at the end.
func loose_bolts() -> Array[Vector3]:
	return _sieve.loose_bolts()


func machine_at() -> Vector3:
	return _sieve.face_at()


# How far the machine has sunk forward since the last blow, in radians, and whether the ring on its ram still
# marks a goal.
func machine_bows() -> float:
	return _sieve.machine_bows()


func goal_lit() -> bool:
	return _sieve.goal_lit()


func _struck(at: Vector3) -> void:
	var broken := floors.opening >= 0
	_struck_at = clock
	if broken:
		# The floor goes, and with it the blow that was coming. No mark may stay and mean nothing.
		_clear_blow()
	_trace("break" if broken else "crack")
	_sound("breach_crack" if broken else "armor_crack", _deck() + at, 0.8 if broken else 1.1)
	_sieve.scatter(at, _top() - _center.y, broken)
	if phase == 2 and not broken and not floors.repairs.is_empty():
		_sound("swarm_scatter", _deck() + floors.work_at(), 1.25, -1.0)
		_trace("shaken")
	if phase == 2 and floors.repairs.has(floors.last_struck):
		# One more lamp. Its click climbs, so the ear counts along.
		_sound("seal_ratchet", _deck() + at, 0.85 + 0.09 * floors.lamps())
	if broken:
		# As on a swatter vault, the dive landed here. Holding the same
		# press must not plant a second slam on the floor nine metres down.
		var kit = ctx.player.kit
		if kit.slamming:
			kit.slamming = false
			kit.slam_fall = 0.0
			kit.slam_buffer = 0.0
			kit.brake_from_ground = true
		# Clear the rim and neighbouring edges too. A fast ball can cross
		# a seam before its centre clears the underside of the chosen leaf.
		_floor_bodies[phase].collision_layer = 0
		_drop_height = floors.floor_height(phase)
		_dropped_at = clock
		_discover(CodexEntries.WAKING_FLOOR_DROP, _deck() + at)
		if phase == 2:
			_discover(CodexEntries.WAKING_FLOOR_CHAIN, _deck() + at)


func _slammed(at: Vector3) -> void:
	if _from_bank:
		_discover(CodexEntries.WAKING_LIP_DROP, at)
	if phase > 1 and clock - _landed_at <= 2.0:
		_discover(CodexEntries.WAKING_BREACH_SLAM, at)


func _went_past(what: String, flat: Vector3) -> void:
	if flat.length() < BANK_IN:
		return
	_passed[what] = true
	if _passed.size() == 3:
		_discover(CodexEntries.WAKING_WALL_HOME, _deck() + flat)


func _cue(cue: String, flat: Vector3, clearance: float) -> void:
	var at := _deck()
	match cue:
		"rattle", "loose":
			ctx.events.boss_attack_telegraphed.emit("waking_" + ("bite" if cue == "rattle" else "fall"), floors.warn)
			_sound("grown_rattle", at + _blow_point(cue == "rattle"), 1.12)
			_trace("throw_" + ("bite" if cue == "rattle" else "fall"))
			_commit_blow(cue == "rattle")
		"bite", "fall":
			_sound("slam_boom", at + _blow_point(cue == "bite"), 0.84)
			if not _land_blow(cue, flat):
				_went_past(cue, flat)
		"patch", "sweep":
			_sound("seal_ratchet", at + floors.work_at(), 1.1)
			if cue == "sweep":
				_discover("plate_drop", at + floors.work_at())
		"guide":
			_sound("seal_ratchet", at + floors.guide_at(), 1.1)
		"reverse":
			# The broom turns at a plate that goes, and that plate is heard as any other.
			_sound("seal_ratchet", at + floors.work_at(), 1.1)
			_discover("plate_drop", at + floors.work_at())
			_clear_strips()
			_sound("grown_rattle", at + floors.work_at(), 0.75)
	if phase == 3 and floors.age >= WakingFloors.BROOM_START and floors.reversing <= 0.0:
		var along := Vector3(sin(floors.broom), 0, cos(floors.broom))
		var turn := floori(floors.broom / TAU)
		if turn != _swing_pass:
			_swing_pass = turn
			_sound("scrap_rip", at + along * WakingFloors.RING, 0.7)
		var side := angle_difference(floors.broom, atan2(flat.x, flat.z))
		if side * _broom_side < 0.0 and absf(side) < 0.5:
			_trace("throw_broom")
			_went_past("broom", flat)
			if clock - _last_broom > 1.0:
				_tell("missed")
		_broom_side = side
		if clock - _last_broom > DamageRule.BIG_HIT_GAP_S and floors.brush_hits(flat, ctx.player.planar_velocity(), clearance):
			_last_broom = clock
			# It throws the ball ahead of itself, a little faster than it comes, so one pass strikes once.
			var ahead := maxf(11.0, absf(floors.broom_rate()) * flat.length() + 2.0)
			_hurt("broom", along.rotated(Vector3.UP, floors.direction * PI * 0.5) * ahead + Vector3.UP * 4.0)


func _blow_point(bite: bool) -> Vector3:
	if not bite:
		return floors.debris
	return floors.lane_from if phase == 2 else floors.hump


# Shots cannot hurt it. They chip dust off it, and it answers by showing the leaf that can.
func _shot(_weapon: String, from: Vector3, to: Vector3) -> void:
	if not active() or _finale.running() or not is_instance_valid(_sieve):
		return
	var at: Vector3 = _sieve.shot_meets(from, to)
	if not at.is_finite() or clock - _last_chip < 0.12:
		return
	_last_chip = clock
	_sound("clank", at, 1.35)
	_sieve.answer_shot(at, floors.next_leaf())


# The one shared mark for a blow on the deck. It says where and when, it draws
# itself, and its own outline decides who is hit.
func _commit_blow(bite: bool) -> void:
	_clear_blow()
	var mark := Hazard.new()
	mark.warn_floor = FAIR_WARN
	mark.ground = Callable(self, "ground_height_at")
	# Off the climb the slab comes for a ball on the deck, also under the planks.
	if phase == 4 and floors.debris.y <= 0.0:
		mark.ground = Callable(self, "_deck_height_at")
	if phase < 3:
		mark.drawn_on = _on_bars.bind(floors.hump)
	var at := _deck() + _blow_point(bite)
	if bite and phase == 2:
		mark.commit_lane("waking_bite", Hazard.Threat.Type.INSTANT, at, floors.lane_dir, 0.0, floors.lane_length,
			WakingFloors.LANE_HALF, BLOW_HEIGHT, floors.warn, BLOW_SECONDS)
	else:
		mark.commit_annulus("waking_bite" if bite else "waking_fall", Hazard.Threat.Type.INSTANT, at,
			Vector2(0.0, WakingFloors.CLIMB_REACH if phase > 2 else WakingFloors.BITE_REACH), BLOW_HEIGHT, floors.warn, BLOW_SECONDS)
	# A slab comes down from above. Jaws and teeth come along the floor and end where it climbs.
	mark.tall = not bite
	ctx.root.add_child(mark)
	_blow = mark
	_blow_spent = false


# The bars of the first two floors bow over the drum. What is painted on them lies on top.
func _on_bars(point: Vector3, hump: Vector3) -> float:
	return ground_height_at(point) + _sieve.bars_over(point - _center, hump) + 0.1


# As long as the mark is lit it hits, also whoever rolls into it a moment late. Once.
func _step_blow(delta: float, flat: Vector3) -> void:
	if not is_instance_valid(_blow):
		return
	_blow.step(delta)
	if _blow.is_live():
		_catch(flat)
	if is_instance_valid(_blow) and _blow.is_done():
		var missed := not _blow_spent
		_clear_blow()
		if missed:
			_tell("missed")


# The broom's own warning: the shared sweep, one strip ahead of the arm and always
# on the side it is about to go to. It lies flat: how high to jump is told by the arm itself.
func _step_strips(delta: float) -> void:
	for mark in _strips:
		mark.step(delta)
	while not _strips.is_empty() and _strips[0].is_done():
		_strips.pop_front().queue_free()
	var strip := floors.next_strip()
	if strip.is_empty():
		return
	var mark := Hazard.new()
	mark.warn_floor = 0.0
	mark.fine_lines = true
	mark.hatched = true
	mark.commit_sector("waking_broom", Hazard.Threat.Type.WAVE, _deck(), Vector2(WakingFloors.BROOM_IN, WakingFloors.BROOM_OUT),
		PI * 0.5 - strip["from"], PI * 0.5 - strip["to"], 0.0, strip["warn"], strip["live"])
	# Heard from the strip itself, so whoever looks elsewhere knows the side it comes from.
	mark.heard_at = _deck() + Vector3.BACK.rotated(Vector3.UP, (strip["from"] + strip["to"]) * 0.5) * WakingFloors.RING
	if not _strips.is_empty():
		mark.hold_fill_until_clear(_strips.back())
	ctx.root.add_child(mark)
	_strips.append(mark)


func _clear_strips() -> void:
	for mark in _strips:
		if is_instance_valid(mark):
			mark.queue_free()
	_strips.clear()


# The rules say when. Bring the mark to the very same tick, then ask it who stood there.
func _land_blow(kind: String, flat: Vector3) -> bool:
	if not is_instance_valid(_blow):
		return false
	if not _blow.is_live():
		_blow.step(_blow.seconds_until_live() + 0.0001)
	_catch(flat)
	if not _blow_spent:
		_trace("out_" + kind)
	return _blow_spent


func _catch(flat: Vector3) -> void:
	if _blow_spent or not _blow.contains(ctx.player.shown_position()):
		return
	_blow_spent = true
	var kind := String(_blow.attack_id).trim_prefix("waking_")
	_trace("in_" + kind)
	_hurt(kind, _out_of(kind == "bite", flat))


func _clear_blow() -> void:
	if is_instance_valid(_blow):
		_blow.queue_free()
	_blow = null


# The ball is on its way down to the next floor.
func falling() -> bool:
	return _falling


# The last thing the ball rolled on was the rim bank.
func off_bank() -> bool:
	return _from_bank


# What has gone past while the ball was up on the bank.
func outlasted() -> Array:
	return _passed.keys()


# A committed warning, or null. For the bots and the checks.
func blow() -> Node3D:
	return _blow if is_instance_valid(_blow) else null


# Where the next marked blow lands and how far its mark has filled, 0 to 1. Empty while none is coming.
func coming_blow() -> Dictionary:
	if blow() == null or _blow.is_done():
		return {}
	var at: Vector3 = _blow.centre
	if phase == 2 and _blow.attack_id == "waking_bite":
		at += floors.lane_dir * floors.lane_length * 0.5
	return {"at": at, "share": _blow.warn_fraction()}


func active_hazards() -> Array:
	return ([_blow] + _strips).filter(func(mark): return is_instance_valid(mark) and not mark.is_done())


# The way a blow throws the ball: out of the mark, never back along its own roll.
func _out_of(bite: bool, flat: Vector3) -> Vector3:
	var away := flat - _blow_point(bite) * Vector3(1, 0, 1)
	if bite and phase == 2:
		away -= floors.lane_dir * away.dot(floors.lane_dir)
	if away.length() < 0.2:
		away = Vector3.RIGHT if ctx.player.planar_velocity().is_zero_approx() else ctx.player.planar_velocity().cross(Vector3.UP)
	return away.normalized() * 9.0 + Vector3.UP * 5.0


func _hurt(kind: String, push: Vector3) -> void:
	if not ctx.run.big_hit("waking_" + kind, ChallengeDials.damage("waking", 1.0, phase)):
		_trace("spared_" + kind)
		return
	_trace("hit_" + kind)
	floors.thrown = floors.age
	ctx.player.add_velocity(DamageRule.shove(ctx.player.state.velocity, push))


# Everything a harder shift changes here: how hard, how often, how long the warning,
# how many blows in a row, how fast the crew repairs and how well a patch holds.
func _set_difficulty() -> void:
	floors.pace = ChallengeDials.period(BOSS_ID, 1.0, phase)
	# No shift takes more from a mark than the tenth of a second it has to spare.
	for kind: String in WakingFloors.WARNS:
		var full: float = WakingFloors.WARNS[kind]
		floors.warns[kind] = ChallengeDials.tell(BOSS_ID, full, full - WakingFloors.SPARE)
	floors.chain = ChallengeDials.combo(BOSS_ID)
	floors.patch_time = ChallengeDials.punish(BOSS_ID, WakingFloors.PATCH_SECONDS)
	floors.patch_holds = not _weak_dial_on()


# Something the crew may have a word for. The chooser spaces them. Nothing in the last scene, and nothing over a blow
# that is on its way.
func _tell(what: String) -> void:
	if not _finale.running() and coming_blow().is_empty():
		ctx.events.moment_seen.emit("boss_cue", {"who": BOSS_ID, "what": what})


func _trace(event: String) -> void:
	if _trace_enabled:
		print("SIEVE %d %.3f %d %s %.2f %.2f %s armor=%.1f" % [Engine.get_process_frames(), clock, phase, event,
			ctx.run.hp, _last_speed if event == "break" else ctx.player.planar_velocity().length(), str(ctx.player.shown_position() - _center), ctx.run.mass])


func _audio():
	var view = ctx.root.get("presentation") if ctx != null else null
	return view.audio if view != null else null


func _sound(sound: String, at: Vector3, pitch: float, db := -2.0) -> void:
	var audio = _audio()
	if audio != null:
		audio.play_at("weak_point_opened", at, db, pitch, "SFX", sound)


# The ball met the last bolt. In this tick the bolt goes in, the hall answers once and the bar is
# empty. From here on nothing can hurt and nothing holds the ball.
func seat_bolt() -> void:
	_trace("crest")
	_clear_blow()
	_clear_strips()
	_finale.tick(0.0001)
	_sound("slam_boom", _center + floors.ramp_at(WakingFloors.RAMP_ARC), 0.62, 2.0)
	_sieve.drive_home(floors)
	warden.posture_model().chunks = 0
	# The hall answers. The glow at the edges of the picture for a lost piece stays out of it.
	_posture_seen = _posture_signature()


func _play_finale(delta: float, ball: Vector3) -> void:
	var eye: Camera3D = ctx.camera.get("cam") if ctx.camera != null else null
	var gate := _finale.needs(delta)
	var beats := _finale.tick(delta, gate == "" or _sieve.finale_seen(gate, eye))
	floors.follow((ball - _center) * Vector3(1, 0, 1))
	if beats.has("win"):
		_win(ball)
	if beats.has("go"):
		if stage_at.is_finite():
			_sieve.set_stage(stage_at)
		else:
			_sieve.take_stage(ball - _center, ctx.player.planar_velocity(), eye)
	_sieve.play_finale(floors, _finale)
	var at: Vector3 = _sieve.finale_at()
	# It asks until a beat is its own. Another one may still be falling, or a pause cut it off.
	if _finale.waits() and not _promised:
		ctx.deep_beat.fall(KNOCK_PLACE, at)
	for beat in beats:
		match beat:
			"place":
				_trace("place")
				_sound("seal_ratchet", at, 1.25)
				_still(true)
			"speak":
				ctx.events.boss_spoke.emit("waking.downstairs")
			"over":
				_trace("over")
				_still(false)
				# Nobody has to find the way out. Whoever rolls on, or missed it, is taken on now.
				ctx.flow.end_play_out(true)
	if not _left and _sieve.ball_left(ball - _center, ctx.player.planar_velocity()):
		_left = true
		_trace("leaves")
	if _left and _finale.seen():
		_still(false)
		ctx.flow.end_play_out(true)


func _win(ball: Vector3) -> void:
	_trace("win")
	_discover(CodexEntries.WAKING_FINAL_FLOOR, ball)
	floors.chunks_shattered(4)
	warden.queue_free()
	_sieve.open_way_out(ball - _center, ctx.player.planar_velocity(), _gaze(), BANK_IN)
	_on_warden_died(ball, 0)


# Whether the end still plays, from the blow until its last word is said.
func scene_running() -> bool:
	return _finale.running() and not _finale.over()


# Where the player may leave once the fight is won, INF before.
func way_out_at() -> Vector3:
	return _sieve.way_out_at() if is_instance_valid(_sieve) else Vector3.INF


# How far out the light on the floor has run, 0 when there is none.
func floor_light() -> float:
	return _sieve.floor_light()


# The knock from below, one long blow and one short. The two sounds stand in until
# ctx.deep_beat brings its own, then this keeps only the hop.
func _knocked(which: int, beat: Dictionary) -> void:
	if beat.get("place", "") != KNOCK_PLACE or not _finale.blow(which):
		return
	_trace("knock%d" % which)
	var below := _center + Vector3.DOWN * 14.0
	_sound("grown_sub", below, 0.62 if which == 1 else 1.0)
	_sound("slam_boom", below, 0.4 if which == 1 else 0.66)


# Whether the scene's own beat is on its way.
func _heard(beat: Dictionary, coming: bool) -> void:
	if beat.get("place", "") == KNOCK_PLACE:
		_promised = coming


# How high the last blow has thrown the bolts, and where the last scene plays.
func bolts_up() -> float:
	return _sieve.bolts_up()


func finale_props() -> Array[Vector3]:
	return _sieve.finale_props()


func finale_at() -> Vector3:
	return _sieve.finale_at()


func _still(on: bool) -> void:
	if _quiet != on:
		_quiet = on
		ctx.events.quiet_scene.emit(on)


func _seat() -> void:
	var offset := floors.hump if phase == 1 else Vector3.ZERO
	if phase == 4:
		offset = floors.ramp_at(WakingFloors.RAMP_ARC)
	warden.global_position = _deck() + offset + Vector3.UP * (-6.0 if phase < 4 else -2.0)


func _advance(next: int) -> void:
	for k in range(phase, next):
		_free_body(_floor_bodies[k])
		_floor_bodies.erase(k)
	_clear_blow()
	_clear_strips()
	floors.descend(next - 1)
	phase = next
	_set_difficulty()
	_falling = true
	warden.posture_model().chunks = 5 - phase
	_seat()
	if phase == 4:
		_sieve.raise_ramp(floors.ramp_line)
	_phases.enter(phase, clock)
	warden.set_meta("plate_name", objective_text())
	ctx.events.boss_phase_changed.emit(phase, floors.phase_name())
	_trace("phase")


func jump_to_phase(next: int) -> void:
	if active() and next > phase:
		_advance(mini(4, next))


func _deck() -> Vector3:
	return Vector3(_center.x, _top(), _center.z)


func arena_center() -> Vector3:
	return _center


func dropping_floor() -> int:
	return phase if floors.opening >= 0 else 0


# After the last blow nothing winds up any more, so the deck shows no mark of it either.
func floor_warning_fraction() -> float:
	if _finale.running():
		return 0.0
	return minf(1.0, maxf(floors.bite_left, floors.debris_left))


func seconds_since_floor_drop() -> float:
	return clock - _dropped_at


func last_drop_height() -> float:
	return _drop_height


func attack_motion() -> AttackRupture.Motion:
	_motion.wind = floor_warning_fraction()
	_motion.recoil = maxf(0.0, 1.0 - seconds_since_floor_drop() * 2.0)
	return _motion


# Punch does not decide this fight. A plating number would make the death
# card and the arena card ask for more scrap.
func live_plating() -> float:
	return 0.0


# Seconds since the ball met the last bolt, 0 until then.
func seating() -> float:
	return _finale.clock


func floor_bodies() -> Dictionary:
	return _floor_bodies


func top_floor() -> int:
	return floors.current_floor() if floors != null else 0


func _top() -> float:
	return _center.y + floors.floor_height(phase) if top_floor() != 0 else super()


func ground_height_at(point: Vector3) -> float:
	if not is_instance_valid(pad):
		return super(point)
	if phase == 4 and floors != null and not _finale.running():
		return _top() + maxf(floors.ramp_surface(point - _center), _bank_rise_at(point))
	return _top() + _bank_rise_at(point)


func _deck_height_at(point: Vector3) -> float:
	return _top() + _bank_rise_at(point)


# Where a ball that left the arena is set down. On the last floor always in the open lane before the foot: in the
# direction it fell, the closed foot of the climb may stand. On the other floors as near to where it left as there is
# room beside the machine, its carts, an open plate and every mark that is lit.
func rescue_point(near = null) -> Vector3:
	var plain: Vector3 = super(near)
	if floors == null or not is_instance_valid(pad):
		return plain
	var on_deck := Vector3(plain.x - _center.x, 0.0, plain.z - _center.z)
	var turns := BACK_TURNS
	if phase == 4:
		on_deck = floors.ramp_line.rotated(Vector3.UP, -BEFORE_FOOT) * WakingFloors.ENTRY
		turns = BACK_TURNS_LANE
	for turn: float in turns:
		var at := on_deck.rotated(Vector3.UP, turn)
		if _room_at(at):
			return Vector3(_center.x + at.x, plain.y, _center.z + at.z)
	return Vector3(_center.x + on_deck.x, plain.y, _center.z + on_deck.z)


func _room_at(at: Vector3) -> bool:
	if floors.opening >= 0 and WakingFloors.sector(at) == floors.opening:
		return false
	if phase < 3 and at.distance_to(floors.hump) < BACK_OFF_MACHINE:
		return false
	if phase == 2 and floors.brood.any(func(cart: Vector3) -> bool: return at.distance_to(cart) < BACK_OFF_CART):
		return false
	for mark in active_hazards():
		for beside: Vector3 in [Vector3.ZERO, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
			if mark.contains(_deck() + at + beside * 1.5 + Vector3.UP):
				return false
	return true


# A ball that left over the rim comes back rolling inward with the speed it
# kept. Outward, it would climb the bank and leave again.
func rescue_velocity(landing: Vector3, rolling: Vector3) -> Vector3:
	var out := (landing - _center) * Vector3(1, 0, 1)
	return rolling.bounce(out.normalized()) if rolling.dot(out) > 0.0 else rolling


func _warden_spec() -> Dictionary:
	var spec := super()
	# The plate breaks the piece of this floor as far as the work on it has gone.
	spec["work"] = func() -> float: return minf(floors.floor_share(), 0.99) if floors != null else 0.0
	spec["posture_gate"] = func() -> bool: return true
	spec["charge_allowed"] = func() -> bool: return false
	spec["monster_heft"] = MonsterHeft.waking_threshold()
	return spec


# The shared plate reader defaults to the ship's guard/core instructions.
# The sorter gives its goals on the floor, with no plate label or edge target.
func plate_reading() -> Dictionary:
	return {"state": ""} if active() else {}


func plate_targets() -> Array[Dictionary]:
	return []


func objective_text() -> String:
	if state != FIGHT:
		return super()
	if phase in [2, 3] and floors != null and floors.open_now():
		return HOLE_CALL
	return CRACKED_CALL if phase == 1 and floors != null and floors.leaves.has(WakingFloors.CRACK) else CALLS[phase - 1]


# What the line for a stuck player says: the job of this floor, not one for the whole fight.
func goal_words() -> String:
	return objective_text()


func _row() -> Dictionary:
	return Worlds.BOSSES[BOSS_ID]


func _boss_id() -> String:
	return BOSS_ID


func music_state() -> Dictionary:
	var score := super()
	if not score.is_empty():
		score["id"] = String(_row().get("music", BOSS_ID))
		score["phase"] = floors.music_phase()
		score["anthem_bpm_delta"] = floors.anthem_bpm_delta()
	return score


# The rim in one cut: how far out and how high above the deck, from its foot over its lip to the wall.
static func bank_profile() -> PackedVector2Array:
	var out := PackedVector2Array()
	for j in BANK_STEPS.x:
		var a := BANK_TURN * j / BANK_STEPS.x
		out.append(Vector2(BANK_IN + BANK_BEND * sin(a), BANK_BEND * (1.0 - cos(a))))
	var from := Vector2(BANK_IN + (BANK_BEND - BANK_CURL) * sin(BANK_TURN), BANK_BEND - (BANK_BEND - BANK_CURL) * cos(BANK_TURN))
	for j in BANK_STEPS.y + 1:
		var a := lerpf(BANK_TURN, BANK_LIP, float(j) / BANK_STEPS.y)
		out.append(from + BANK_CURL * Vector2(sin(a), -cos(a)))
	out.append(Vector2(PAD_RADIUS, BANK_RISE))
	return out


# How high the rim stands under this place. Under the part that bends over, that is its lower face.
func _bank_rise_at(point: Vector3) -> float:
	var r := Vector2(point.x - _center.x, point.z - _center.z).length()
	if r <= BANK_IN or r > PAD_RADIUS:
		return 0.0
	var out := r - BANK_IN
	var turn := BANK_BEND * sin(BANK_TURN)
	if out <= turn:
		return BANK_BEND - sqrt(BANK_BEND * BANK_BEND - out * out)
	var middle := (BANK_BEND - BANK_CURL) * sin(BANK_TURN)
	if out > middle + BANK_CURL:
		var lip := bank_profile()[-2]
		return lerpf(lip.y, BANK_RISE, (r - lip.x) / (PAD_RADIUS - lip.x))
	var x := out - middle
	return BANK_BEND - (BANK_BEND - BANK_CURL) * cos(BANK_TURN) - sqrt(BANK_CURL * BANK_CURL - x * x)


# The faces of a rim with this cut, for the wall the ball rides on. The checks try other cuts with it.
static func bank_faces(profile: PackedVector2Array) -> PackedVector3Array:
	var faces := PackedVector3Array()
	for i in BANK_SEGMENTS:
		var from := Vector2.from_angle(TAU * i / BANK_SEGMENTS)
		var to := Vector2.from_angle(TAU * (i + 1) / BANK_SEGMENTS)
		for j in profile.size() - 1:
			var corner: Array[Vector3] = []
			for at in [profile[j], profile[j + 1]]:
				for way in [from, to]:
					corner.append(Vector3(way.x * at.x, at.y, way.y * at.x))
			for k in [0, 3, 2, 0, 1, 3]:
				faces.append(corner[k])
	return faces


# Deck and bank, and beyond the lip as high as the lip.
func _bowl_at(point: Vector3) -> float:
	var out := Vector2(point.x - _center.x, point.z - _center.z).length()
	return _top() + (BANK_RISE if out >= PAD_RADIUS else _bank_rise_at(point))


func _add_bank(body: StaticBody3D) -> void:
	var top := PAD_THICK * 0.5
	var profile: Array[Vector2] = []
	for at in bank_profile():
		profile.append(at + Vector2(0.0, top))
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in BANK_SEGMENTS:
		var a0 := TAU * i / BANK_SEGMENTS
		var a1 := TAU * (i + 1) / BANK_SEGMENTS
		for j in profile.size() - 1:
			var p := profile[j]
			var q := profile[j + 1]
			var lo0 := Vector3(cos(a0) * p.x, p.y, sin(a0) * p.x)
			var lo1 := Vector3(cos(a1) * p.x, p.y, sin(a1) * p.x)
			var hi0 := Vector3(cos(a0) * q.x, q.y, sin(a0) * q.x)
			var hi1 := Vector3(cos(a1) * q.x, q.y, sin(a1) * q.x)
			var u0 := float(i) / float(BANK_SEGMENTS) * 16.0
			var u1 := float(i + 1) / float(BANK_SEGMENTS) * 16.0
			var v0 := float(j) / float(profile.size() - 1) * 2.0
			var v1 := float(j + 1) / float(profile.size() - 1) * 2.0
			var tri_verts := [lo0, hi1, hi0, lo0, lo1, hi1]
			var tri_uvs := [Vector2(u0, v0), Vector2(u1, v1), Vector2(u0, v1), Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1)]
			for idx in 6:
				surface.set_uv(tri_uvs[idx])
				surface.add_vertex(tri_verts[idx])
	var shape := CollisionShape3D.new()
	shape.name = "RimBank"
	var trimesh := ConcavePolygonShape3D.new()
	trimesh.set_faces(bank_faces(PackedVector2Array(profile)))
	trimesh.backface_collision = true
	shape.shape = trimesh
	body.add_child(shape)
	surface.generate_normals()
	surface.generate_tangents()
	var material := StandardMaterial3D.new()
	material.albedo_color = BANK_COLOR
	material.roughness = 0.64
	material.metallic = 0.22
	Palette.surface_grain(material)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	surface.set_material(material)
	var mesh := MeshInstance3D.new()
	mesh.name = "RimBankMesh"
	mesh.mesh = surface.commit()
	body.add_child(mesh)


func _free_body(body) -> void:
	if is_instance_valid(body):
		body.collision_layer = 0
		body.queue_free()
