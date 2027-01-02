extends "res://src/boss/colossal_boss.gd"

# The last fight. A clock keeps time with the music: its hand marks the floor, comes down on the beat, and its guard
# is open until it lifts. It learns the way in the ball uses, loses its time, and at the end has no beat at all.

const MonsterHeft := preload("res://src/combat/monster_heft.gd")
const Worlds := preload("res://src/core/worlds.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const MindAttacks := preload("res://src/boss/mind_attacks.gd")
const MindDress := preload("res://src/boss/mind_dress.gd")
const MindBeat := preload("res://src/boss/mind_beat.gd")
const MindGuard := preload("res://src/boss/mind_guard.gd")
const MindRoom := preload("res://src/boss/mind_room.gd")
const MindGloves := preload("res://src/boss/mind_gloves.gd")
const WrongWay := preload("res://src/boss/mind_wrong_way.gd")
const MindRest := preload("res://src/boss/mind_rest.gd")
const ClockHand := preload("res://src/boss/mind_clock_hand.gd")
const MindBelow := preload("res://src/boss/mind_below.gd")
const MindHands := preload("res://src/boss/mind_hands.gd")
const MindBells := preload("res://src/boss/mind_bells.gd")
const BigBlow := preload("res://src/boss/big_blow.gd")
const Hazard := preload("res://src/boss/hazard.gd")
const ArenaMindDress := preload("res://src/presentation/arena_mind_dress.gd")
const AttackRupture := preload("res://src/boss/attack_rupture.gd")
const Habits := preload("res://src/combat/habits.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const AllyHusk := preload("res://src/combat/ally_husk.gd")

const BOSS_ID := "mind"
const TAKEOVER_COOLDOWN := 9.0
const TAKEOVER_RANGE := 42.0

const MARK := 2
# Its big blow is marked a count sooner, and no count before it is missed.
const BIG_MARK := 1
const BANG := 4
const OPEN_COUNTS := [3, 3, 3]
# It answers a blow that counted: its foot is marked, and on the first count that is at least
# this far off the gloves clap shut there. One blow and away. Nothing is marked before the blow, where a ball is asked to come.
const CLAP_COUNTS := 1.5
const CLAPS_FROM := 2
const SLAP_LANDS := 6
const JAM_COUNTS := 8.0
const WALK_OUT_COUNTS := 10.0
const TOWER_R := 2.4
const TOWER_UP := 9.0
# How high on the tower a ball lands its blow: one that rolls at it, and at most one that comes over the gloves.
const STRIKE_UP := Vector2(1.6, 7.0)
const AXLE_CLEAR := 6.0
# A ball that is set back comes down no nearer to the middle than this, and this far beside the clock's hand.
const COMES_BACK_R := 22.0
const HAND_ASIDE := 6.0
const LAST_PHASE := 4
const CONTACTS := Rules.CONTACT_KINDS
const SLOW_SHARE := 0.5
# A ball that had set off before the guard shut still lands its blow: how long after, from how near, and how straight.
const LATE_SECONDS := 0.4
const LATE_NEAR := 8.0
const LATE_STRAIGHT := 0.7
const LATE_SPEED := 4.0
# A blow that counted: how long nothing calls the machine guarded. One that did not: how often it rings, and how near the
# machine a flash would read as a blow on it.
const STRUCK_SECONDS := 1.0
# How long the plate that flies off has the picture before anything new comes.
const PLATE_SECONDS := 0.7
# From how near the last glove reaches for a ball that comes at its shut side, so a blow it turns away meets the glove.
const PARRY_NEAR := 10.0
const CLANG_APART := 0.25
# A slower ball has no line to read.
const BEND_SPEED := 4.0
const BEND_MOST := 2.5
const BEND_SECONDS := 0.8
# A line that passes this near the machine ends at it.
const BLOCKED_R := 4.0
# For this long after a hit no other strike lands.
const SPARES_FOR := 3.0
# The clock leans on the music. A strike that comes this much too soon waits for the end of that time. One that comes
# sooner still goes out.
const WAITS := 0.25
const JUST_BEFORE := 0.001
# A count falls between two ticks: a strike marked this much too soon is on time.
const ON_TIME := 0.03
const GUARD_PAD := 0.4
const SOUNDS := ["cog_tick", "cog_tick", "cog_tick", "lock_tick", "arena_lock_slam", "dry_tick", "dry_tick", "dry_tick"]

const LOOSE_SPEED := 6.0
const LOOSE_R := 14.0
const LOOSE_TURN := 0.32
# A ball that has been slow for this long out of the last glove's reach is walked up to, this near and at most this far out.
const COMES_AFTER := 2.0
const COMES_NEAR := 20.0
const COMES_OUT := 23.0
# It keeps this far from the weights that lie on the floor.
const WEIGHT_CLEAR := 2.9
const FACE_RATE := 1.45
const FACE_RATE_TIRED := 0.65
const TIRED_SECONDS := 20.0
const BEHIND := deg_to_rad(100.0)
const IN_FRONT := deg_to_rad(80.0)
const SLAP_AT := deg_to_rad(55.0)
const SLAP_RANGE := MindAttacks.LOOSE_REACH
# How far round from where it faces the last glove can still slap.
const SLAP_ROUND := deg_to_rad(145.0)
const SLAP_REST := 0.5
const LOOSE_WARN := 1.0
# How far ahead of the ball the shadow of the clock's hand comes to a stop.
const HANDS_AHEAD := 20.0
const OFFER_AHEAD := 5.0
const OFFER_ASIDE := 5.0
const OFFER_TICK := 0.9
# After a blow in the last phase the glove whips round to the ball before the machine can be hit again.
const WHIP_RATE := 5.0
const WHIP_SECONDS := 1.2
const QUIET_DOOR := 5.0
# The air outside is heard again once the machine is quiet.
const WIND := "high_wind_bed"
# Until then the ball rolling through the empty hall is all there is between the blows from below.
const ROLL := "hall_roll_bed"
const ROLL_FULL := 16.0
const ROLL_EASE := 0.12
const ROLL_PITCH := Vector2(0.75, 1.3)
# Where the gloves come down: ahead of the ball, by turns left and right of its way.
const REST_AHEAD := 13.0
const REST_ASIDE := 6.5
const REST_APART := 2.5
const REST_REACH := 41.0
const EYE_BACK := 8.0
const SIGHT_NEAR := 5.0
const SIGHT_SHARE := 0.5
const REST_CLEAR := 7.0
const REST_SOUNDS := ["drop_thud", "drop_thud", "drop_thud", "arena_lock_slam"]
# A ball that leans on its foot is too slow to hit it, and is told to back up.
const FOOT_R := 7.0
const FOOT_CLEAR := 9.0
const FOOT_SECONDS := 0.5

var beat := MindBeat.new()
var guard := MindGuard.new()
var rest := MindRest.new()
var bells := MindBells.new()
var below: MindBelow
var hands: MindHands
var room: MindRoom
var gloves: MindGloves
var hand: ClockHand
var attacks: Array = []
var landings: Array = []
var attack_count := 0
var takeovers_started := 0
var takeovers_interrupted := 0
var takeovers_completed := 0

var _takeover_husk: AllyHusk.HuskUnit = null
var _takeover_cd := 3.0
var _arena_dress
var _hidden_stage_nodes: Array = []
var _disabled_colliders: Array = []
var _paused_viewports: Array = []
var _phases: FightPhases
var _armed_phase := 0
var _cycle := 0
var _struck := false
var _shut_due := false
var _late := 0.0
var _blow_at := -INF
var _clang_at := -INF
var _plate_left := 0.0
var _aim := Vector3.FORWARD
var _loose_since := 0.0
var _step_off := Vector3.FORWARD
var _slap_rest := 0.0
var big_blow := BigBlow.new()
var _mark_at := MARK
# The last strike landed, so the next one goes wide.
var hit_at := -INF
var _opened_in := 0
var _behind := false
var _leaning := 0.0
var _whip := 0.0
var _went := Vector3.ZERO
var _bend := 0.0
var _slow_for := 0.0
var _comes := false
var _roll_heard := 0.0


func setup(ctx_ref) -> void:
	super(ctx_ref)
	name = "MindBoss"


func _row() -> Dictionary:
	return Worlds.BOSSES[BOSS_ID]


func _boss_id() -> String:
	return BOSS_ID


func bound_r() -> float:
	return MindRoom.rim_r() + 8.0


# The ramps and the weights inside COMES_BACK_R turn solid later, and the hand only once the ball is off it.
func may_set_down(at: Vector3) -> bool:
	if (at - _hub()).slide(Vector3.UP).length() < COMES_BACK_R:
		return false
	if hand.pose in [ClockHand.Pose.FALLING, ClockHand.Pose.DOWN] and hand.over(at, HAND_ASIDE):
		return false
	return super(at)


# It stands on its axle while the clock runs, and walks round it once the clock is off.
func _route(_elapsed: float) -> Vector3:
	if phase < LAST_PHASE:
		return Vector3.ZERO
	if _comes:
		return _up_to_ball()
	return _step_off.rotated(Vector3.UP, _loose_since * LOOSE_TURN) * LOOSE_R


# Where the machine stands so that the last glove reaches the ball. It stops as soon as it is near enough.
func _up_to_ball() -> Vector3:
	var ball: Vector3 = (ctx.player.ball_position() - _hub()).slide(Vector3.UP)
	if ball.distance_to(_travel) <= COMES_NEAR:
		return _travel
	var out := ball.normalized()
	var at := out * minf(ball.length() - COMES_NEAR, COMES_OUT)
	for weight in _lying_weights():
		if at.distance_to(weight) < WEIGHT_CLEAR:
			at = weight + _aside(out, at - weight) * WEIGHT_CLEAR
	return at


# Straight there, or past the weight that lies in the way.
func _step_towards(to: Vector3) -> Vector3:
	for weight in _lying_weights():
		var by := Geometry3D.get_closest_point_to_segment(weight, _travel, to)
		if by.distance_to(weight) < WEIGHT_CLEAR - 0.05:
			to = weight + _aside((to - _travel).normalized(), by - weight) * (WEIGHT_CLEAR + 0.5)
	return to


# Square to the `way`, on the side `off` lies on.
static func _aside(way: Vector3, off: Vector3) -> Vector3:
	var side := way.cross(Vector3.UP)
	return side if side.dot(off) >= 0.0 else -side


func _lying_weights() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for weight in room.weights:
		out.append((weight.global_position - _hub()).slide(Vector3.UP))
	return out


# The Warden steps once more after its room is gone, and stays where it stood.
func mount_offset(_body, elapsed: float) -> Vector3:
	if not is_instance_valid(pad):
		return _travel
	var to := _route(elapsed)
	# The machine takes one more step after its arena is gone.
	if phase == LAST_PHASE and is_instance_valid(pad):
		to = _step_towards(to)
	_travel = _travel.move_toward(to, LOOSE_SPEED * get_physics_process_delta_time())
	return _travel


func _warden_spec() -> Dictionary:
	var spec := super()
	spec["family"] = Roster.MIND
	spec["variant"] = ""
	spec["monster_heft"] = MonsterHeft.mind_threshold()
	spec["fleet"] = ctx.spawner.fleet if ctx.spawner != null and "fleet" in ctx.spawner else null
	return spec


static func prepare_arena() -> void:
	ArenaMindDress.prepare()
	MindDress.prepare()


static func settle_arena() -> void:
	ArenaMindDress.settle()
	MindDress.settle()


static func warm_arena() -> bool:
	return ArenaMindDress.warm_kit()


func enter_arena(entry_velocity: Vector3) -> void:
	_opening.reset()
	super(entry_velocity)
	phase = 1
	_takeover_husk = null
	_takeover_cd = 3.0
	landings.clear()
	attack_count = 0
	takeovers_started = 0
	takeovers_interrupted = 0
	takeovers_completed = 0
	_cycle = 0
	_armed_phase = 0
	_struck = false
	_shut_due = false
	_late = 0.0
	_blow_at = -INF
	_clang_at = -INF
	hit_at = -INF
	big_blow = BigBlow.new()
	_mark_at = MARK
	_opened_in = 0
	_plate_left = 0.0
	if not ctx.events.strike_deflected.is_connected(_on_bounced):
		ctx.events.strike_deflected.connect(_on_bounced)
	_aim = Vector3.FORWARD
	_loose_since = 0.0
	_step_off = Vector3.FORWARD
	_slap_rest = 0.0
	_behind = false
	_leaning = 0.0
	_whip = 0.0
	_went = Vector3.ZERO
	_bend = 0.0
	_slow_for = 0.0
	_comes = false
	guard = MindGuard.new()
	rest = MindRest.new()
	beat = MindBeat.new()
	beat.tempo(1)
	beat.stop()
	_phases = FightPhases.boss(BOSS_ID, ctx.events, FightPhases.BOSS_MAX)
	_phases.enter(1, 0.0)
	AttackRupture.prepare(self)
	_arena_dress = ArenaMindDress.attach(self)
	_dress = MindDress.attach(self)
	bells.hang(_hub(), _arena_dress, _sound())
	_hide_stage_behind_arena()
	# The first phase is announced like the later ones, so whoever waits for a phase hears of it.
	ctx.events.emit_signal("boss_phase_changed", MindAttacks.anthem_phase(phase), "")


# The room is whole before the ball is put in it.
func _place_ball(center: Vector3, entry_velocity: Vector3) -> void:
	_stand_tall()
	super(center, entry_velocity)


# The machine is a tower, and a ball that comes over the gloves meets it as high as it looks.
func _stand_tall() -> void:
	var shape := CollisionShape3D.new()
	shape.name = "Tower"
	var column := CylinderShape3D.new()
	column.radius = TOWER_R
	column.height = TOWER_UP
	shape.shape = column
	shape.position.y = TOWER_UP * 0.5 - Warden.HALF_HEIGHT
	warden.add_child(shape)


func _build_pad(center: Vector3) -> void:
	super(center)
	room = MindRoom.new()
	pad.add_child(room)
	room.position = Vector3.UP * PAD_THICK * 0.5
	room.build()
	room.cabinet_burst.connect(_on_cabinet_burst)
	room.weight_fell.connect(_on_weight_fell)
	hand = ClockHand.new()
	room.add_child(hand)
	gloves = MindGloves.new()
	gloves.ground = room.surface
	room.add_child(gloves)
	hands = MindHands.new()
	room.add_child(hands)
	below = MindBelow.new()
	below.ground = room.surface
	room.add_child(below)
	below.build(_sound(), room.cabinet_tops(), ctx.deep_beat)
	below.blow.connect(_on_blow_below)


func _hide_stage_behind_arena() -> void:
	_restore_stage_behind_arena()
	if _arena_dress == null or ctx == null or ctx.terrain == null:
		return
	var stage_root: Node3D = ctx.terrain.geometry_root(ctx.terrain.stage)
	_arena_dress.take_distance(stage_root, ctx.terrain.environment)
	if stage_root != null and is_instance_valid(stage_root) and stage_root != pad:
		if stage_root.visible:
			_hidden_stage_nodes.append(stage_root)
			stage_root.visible = false
		_disable_stage_colliders(stage_root)
	if ctx.root != null and is_instance_valid(ctx.root):
		for child in ctx.root.get_children():
			var cname := String(child.name)
			if cname.begins_with("ParkRender"):
				if child is Node3D:
					if (child as Node3D).visible:
						_hidden_stage_nodes.append(child)
						(child as Node3D).visible = false
					_disable_stage_colliders(child)
				for sv: SubViewport in child.find_children("*", "SubViewport", true, false):
					_paused_viewports.append({"vp": sv, "mode": sv.render_target_update_mode})
					sv.render_target_update_mode = SubViewport.UPDATE_DISABLED
		for sv: SubViewport in ctx.root.find_children("*", "SubViewport", true, false):
			if sv.render_target_update_mode == SubViewport.UPDATE_DISABLED:
				continue
			var parent := sv.get_parent()
			if parent is CanvasItem and not (parent as CanvasItem).is_visible_in_tree():
				_paused_viewports.append({"vp": sv, "mode": sv.render_target_update_mode})
				sv.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _disable_stage_colliders(node: Node) -> void:
	if node is CollisionObject3D and node != pad and node != warden:
		var co := node as CollisionObject3D
		if co.collision_layer != 0:
			_disabled_colliders.append({"body": co, "layer": co.collision_layer})
			co.collision_layer = 0
	for child in node.find_children("*", "CollisionObject3D", true, false):
		if child == pad or child == warden:
			continue
		var co := child as CollisionObject3D
		if co.collision_layer != 0:
			_disabled_colliders.append({"body": co, "layer": co.collision_layer})
			co.collision_layer = 0


func _restore_stage_behind_arena() -> void:
	for entry in _disabled_colliders:
		var body = entry["body"]
		if is_instance_valid(body):
			(body as CollisionObject3D).collision_layer = int(entry["layer"])
	_disabled_colliders.clear()
	for node in _hidden_stage_nodes:
		if is_instance_valid(node):
			(node as Node3D).visible = true
	_hidden_stage_nodes.clear()
	for entry in _paused_viewports:
		var vp: SubViewport = entry["vp"]
		if is_instance_valid(vp):
			vp.render_target_update_mode = int(entry["mode"])
	_paused_viewports.clear()


func exit_arena() -> void:
	_unbook()
	if _sound() != null and _sound().weather_bed() in [WIND, ROLL]:
		_sound().clear_weather()
	_restore_stage_behind_arena()
	if is_instance_valid(_arena_dress):
		_arena_dress.release()
		_arena_dress.get_parent().remove_child(_arena_dress)
		_arena_dress.queue_free()
	_arena_dress = null
	if is_instance_valid(_dress):
		remove_child(_dress)
		_dress.queue_free()
	_dress = null
	if is_instance_valid(_takeover_husk):
		_takeover_husk.clear_takeover()
	_takeover_husk = null
	_clear_attacks()
	bells = MindBells.new()
	_phases = null
	beat.stop()
	if rest.on():
		ctx.lamps.sink(MindRest.NOTCH_SECONDS)
	_roll_heard = 0.0
	rest = MindRest.new()
	super()


func _physics_process(delta: float) -> void:
	super(delta)
	if is_instance_valid(room) and ctx.player != null:
		_step_room(delta)
		if rest.on() and is_instance_valid(pad):
			_step_rest(delta)
	if not active() or not is_instance_valid(warden):
		return
	if _phases != null:
		_phases.tick(clock)
	var blow_in := phase
	var next := clampi(1 + BossPosture.CHUNKS - warden.chunks_left(), 1, LAST_PHASE)
	if next > phase:
		_enter_phase(next)
	if _shut_due:
		_shut_due = false
		_shut()
		# A late blow belongs to the turn that is over.
		_struck = _struck and (phase == LAST_PHASE or beat.count() >= BANG)
		if blow_in >= CLAPS_FROM:
			_mark_clap()
	if not guard_open():
		warden.show_guard(guard.share())
	_step_plate(delta)
	_step_attacks()
	if not active() or not is_instance_valid(warden) or _opening.holding(ctx, warden, clock, Rules.INTRO_SECONDS) \
			or _in_transition():
		return
	_step_husk_takeover(delta)
	_step_foot(delta)
	_step_bend(delta)
	if phase == 3:
		room.hang_weights(true)
	if phase == LAST_PHASE:
		_step_loose(delta)
	else:
		_step_clock(delta)


func _step_room(delta: float) -> void:
	var ball: Vector3 = ctx.player.ball_position()
	room.burst_near(ball, ctx.player.state.velocity)
	var kit = ctx.player.kit
	room.step(delta, ball, kit.anchor_body if kit != null and kit.hooked else null)
	hand.step(delta, ball)
	room.stand_axle(phase == LAST_PHASE and _travel.length() > AXLE_CLEAR, ball)
	gloves.global_position = Vector3(warden.global_position.x, _top(), warden.global_position.z) if is_instance_valid(warden) else gloves.global_position
	var camera := get_viewport().get_camera_3d()
	var eye := camera.global_position if camera != null else ball - looking() * EYE_BACK
	gloves.clear_sight(eye, ball)
	if rest.offering():
		gloves.offer(delta, _offer_at(ball), ball, eye)
	for attack in attacks:
		if attack["family"] == "plate" and is_instance_valid(attack["hazards"][0]):
			gloves.reach_out(attack["hazards"][0], attack["out"])
	gloves.parry = _parry(ball)
	gloves.step(delta, guard.cover if state == FIGHT and _plate_left <= 0.0 else "", guard.gloves, state == FIGHT and phase == LAST_PHASE and _plate_left <= 0.0, guard_open() and not _struck)
	gloves.nudge(ball, ctx.player.state.velocity)
	if beat.running:
		room.show_beat(_rings_lit(), shows_open(), 1.0 - beat.within())
	else:
		room.show_beat([], false, 0.0)
	below.step(delta, ball, ctx.player.state.velocity)
	room.show_below(MindRoom.RINGS.map(below.glow_at))


func _parry(ball: Vector3) -> Vector3:
	if state != FIGHT or phase != LAST_PHASE or guard_open() or not is_instance_valid(warden):
		return Vector3.ZERO
	var to := Vector3(ball.x - warden.global_position.x, 0.0, ball.z - warden.global_position.z)
	return to.normalized() if to.length() > 0.5 and to.length() < PARRY_NEAR else Vector3.ZERO


# The machine stands still and hears what beats below it.
func listens() -> bool:
	return is_instance_valid(below) and below.heard()


func _on_blow_below(strong: bool) -> void:
	gloves.hop(MindBelow.HOP_LONG if strong else MindBelow.HOP_SHORT)
	if not strong and state == FIGHT:
		bells.shake()


# In front of the player's eyes, on the floor of the room, beside where the ball will be when the win is over.
func _offer_at(ball: Vector3) -> Vector3:
	var then: Vector3 = ball - _hub() + ctx.player.planar_velocity() * rest.offer_left()
	then.y = 0.0
	return _on_ground(_in_sight(_hub() + then.limit_length(REST_REACH), OFFER_AHEAD, OFFER_ASIDE))


func _on_ground(at: Vector3) -> Vector3:
	var out := _hub() + at
	return Vector3(out.x, room.surface(out.x, out.z), out.z)


# A place in the player's sight, from the hub: `far` ahead of the ball and `wide` of it. Where the room ends first it comes
# back towards the eye, and in towards the middle of the picture. From the wall only the bank is in sight, not the floor.
func _in_sight(ball: Vector3, far: float, wide: float) -> Vector3:
	var ahead := looking()
	var side := ahead.cross(Vector3.UP) * signf(wide)
	var from := ball - _hub()
	from.y = 0.0
	var at := Vector3.ZERO
	while far > SIGHT_NEAR - EYE_BACK:
		at = from + ahead * far + side * minf(absf(wide), SIGHT_SHARE * (far + EYE_BACK))
		if at.length() <= REST_REACH:
			break
		far -= 0.5
	return at.limit_length(REST_REACH)


# The win is played through: nothing holds the ball, and what falls stays out of its way.
func _step_rest(delta: float) -> void:
	hold_ball_in()
	var strength := rest.beat_due()
	if strength > 0.0:
		below.beat(strength)
	if _sound() != null:
		_sound().set_weather(WIND if rest.offering() else ROLL)
		if not rest.offering():
			_hear_roll()
	if rest.lamps_sink():
		ctx.lamps.sink(MindRest.NOTCH_SECONDS)
		if is_instance_valid(_arena_dress):
			_arena_dress.lights_down()
	for k in rest.step(delta):
		if k < MindRest.GLOVES - 1:
			gloves.drop(_rest_at(k), MindRest.FALL)
		else:
			gloves.let_go(MindRest.FALL)
	room.dim(rest.red())
	var ball: Vector3 = ctx.player.ball_position()
	hands.show_rest(delta, _in_sight(ball, HANDS_AHEAD, 0.0), ball - _hub(), ctx.player.planar_velocity(), rest.turning(), rest.sky())
	if is_instance_valid(_dress):
		_dress.show_rest(delta, rest.red(), rest.turning(), rest.looks_down())
	if is_instance_valid(_arena_dress):
		_arena_dress.show_rest(lerpf(MindRest.DARK, 1.0, rest.red()), rest.sky(), ctx.lamps.share())


func _hear_roll() -> void:
	var share := 0.0
	if ctx.player.state.grounded:
		share = clampf(ctx.player.planar_velocity().length() / ROLL_FULL, 0.0, 1.0)
	_roll_heard = move_toward(_roll_heard, share, get_physics_process_delta_time() / ROLL_EASE)
	_sound().shape_weather(_roll_heard, lerpf(ROLL_PITCH.x, ROLL_PITCH.y, _roll_heard))


func _rest_at(k: int) -> Vector3:
	var ball: Vector3 = ctx.player.ball_position() + ctx.player.planar_velocity() * MindRest.FALL
	var hub := _hub()
	var wide := REST_ASIDE if k % 2 == 0 else -REST_ASIDE
	var at := _in_sight(ball, REST_AHEAD + REST_APART * k, wide)
	for post: Vector3 in [Vector3.ZERO, room.wreck_at() - hub] + room.cabinets_at():
		var off := Vector3(at.x - post.x, 0.0, at.z - post.z)
		if off.length() < REST_CLEAR:
			at = post + (off.normalized() if off.length() > 0.1 else looking().cross(Vector3.UP)) * REST_CLEAR
	return _on_ground(at)


# Where the player looks, on the flat.
func looking() -> Vector3:
	var eye := get_viewport().get_camera_3d()
	var out := -eye.global_basis.z if eye != null else ctx.player.state.velocity as Vector3
	out.y = 0.0
	return out.normalized() if out.length() > 0.1 else Vector3.FORWARD


func rout_anchor() -> Node3D:
	return gloves.held_out() if is_instance_valid(gloves) else null


func door_quiet() -> bool:
	return active() and clock < QUIET_DOOR


# How bright each floor ring is: they fill outward as the hand winds, and empty inward while the guard is open.
func _rings_lit() -> Array:
	var lit := []
	var count := beat.count()
	for k in MindRoom.RINGS.size():
		if count < BANG:
			lit.append(1.0 if k <= count else 0.12)
		elif shows_open():
			lit.append(1.0 if k < MindRoom.RINGS.size() - (count - BANG) else 0.0)
		else:
			lit.append(0.0)
	return lit


func _step_foot(delta: float) -> void:
	var ball: Vector3 = ctx.player.ball_position()
	var out := Vector2(ball.x - warden.global_position.x, ball.z - warden.global_position.z).length()
	var slow: bool = ctx.player.speed_tier() < SpeedTier.CRUISE
	if out > FOOT_CLEAR or (_leaning < FOOT_SECONDS and not (slow and out < FOOT_R)):
		_leaning = 0.0
	elif slow:
		_leaning += delta


func guard_open() -> bool:
	return is_instance_valid(warden) and warden.staggered()


# To the eye it shuts on its count, also while a late ball may still land.
func shows_open() -> bool:
	return guard_open() and _late <= 0.0


func _sound() -> Variant:
	return ctx.root.audio() if ctx.root != null and ctx.root.has_method("audio") else null


func _step_clock(delta: float) -> void:
	var sound = _sound()
	beat.hear(sound.heard_bar() if sound != null else {}, delta)
	if _armed_phase != phase:
		_armed_phase = phase
		beat.arm()
	if _late > 0.0:
		_late -= delta
		if _late <= 0.0:
			_shut()
	for count in beat.step(delta):
		_on_count(count)
	bells.step(beat.position, beat.seconds, ctx.player.ball_position())
	if beat.running and beat.count() < _mark_at:
		hand.track(ctx.player.ball_position(), delta)
	elif beat.running and beat.count() < BANG:
		hand.cock(_aim, (beat.position - _mark_at) / (BANG - _mark_at))
	if beat.held() and guard_open():
		warden.open_guard((BANG + OPEN_COUNTS[phase - 1] - beat.position) * beat.seconds + GUARD_PAD)
	elif hand.lying() and not guard_open():
		_shut()


func _on_count(count: int) -> void:
	_book(count)
	if guard_open() and count == (BANG + OPEN_COUNTS[phase - 1]) % MindBeat.CYCLE:
		if not _struck and _on_the_way():
			_late = LATE_SECONDS
			warden.open_guard(LATE_SECONDS + GUARD_PAD)
			_lift()
		else:
			_shut()
	match count:
		0:
			if _cycle > 0:
				guard.end_cycle(_struck)
			_cycle += 1
			_struck = false
			_mark_at = BIG_MARK if big_blow.due() else MARK
			if phase == 3 and _mark_at == MARK and (_cycle % 2 == 0 or ball_slow()):
				beat.drop()
		_mark_at:
			_commit_hand()
			if _mark_at == MARK and _hand_marked():
				bells.mark(_aim, MARK, BANG, _ball())
		MARK:
			# The big one's lane has followed the ball until now. If it never lay, an ordinary one comes.
			if not _hand_marked():
				_mark_at = MARK
				_commit_hand()
			if _hand_marked():
				bells.mark(_aim, MARK, BANG, _ball())
		BANG:
			_open()
		BANG + 1:
			var extra := guard.open_counts(0)
			if extra > 0 and not _struck:
				beat.hold(extra)


# The next count's sound is booked on the music's own grid, one count ahead.
func _book(count: int) -> void:
	var next := (count + 1) % MindBeat.CYCLE
	if next == MindBeat.SKIPPED and beat.dropping():
		next += 1
	var sound = _sound()
	if sound != null and phase < LAST_PHASE:
		sound.book_on_beat(SOUNDS[next], beat.seconds * (1.0 - beat.within()), 0.0 if next == BANG else -5.0)


func ball_slow() -> bool:
	return ctx.player.planar_velocity().length() < SLOW_SHARE * float(ctx.tuning.f("cruise"))


# Where a ball that keeps its line will be when the mark strikes, inside the room. `bend` is how fast that line
# turns, in radians a second: a ball that circles the clock keeps its circle.
static func ahead_of(ball: Vector3, velocity: Vector3, seconds: float, hub: Vector3, bend := 0.0) -> Vector3:
	var way := Vector3(velocity.x, 0.0, velocity.z) * seconds
	var turned := bend * seconds
	if absf(turned) > 0.01:
		way = way * (sin(turned) / turned) + Vector3.UP.cross(way) * ((1.0 - cos(turned)) / turned)
	var out := Vector3(ball.x - hub.x, 0.0, ball.z - hub.z) + way
	return Vector3(hub.x, ball.y, hub.z) + out.limit_length(MindRoom.rim_r())


# The way from the machine to where the ball will be. The machine stands in the middle, so a ball that comes at it is
# still on its own side when the mark strikes.
static func way_ahead(from: Vector3, ball: Vector3, there: Vector3) -> Vector3:
	var here := Vector2(ball.x - from.x, ball.z - from.z)
	var out := Vector2(there.x - from.x, there.z - from.z)
	if Geometry2D.get_closest_point_to_segment(Vector2.ZERO, here, out).length() < BLOCKED_R:
		out = here
	return Vector3(out.x, 0.0, out.y).normalized()


func _way_ahead(from: Vector3, seconds: float) -> Vector3:
	var ball: Vector3 = ctx.player.ball_position()
	return way_ahead(from, ball, ahead_of(ball, ctx.player.planar_velocity(), seconds, _hub(), _bend))


# How fast the ball's line turns, evened out over a moment so a bump is not read as a turn.
func _step_bend(delta: float) -> void:
	var going: Vector3 = ctx.player.planar_velocity()
	var turn := 0.0
	if going.length() > BEND_SPEED and _went.length() > BEND_SPEED:
		turn = clampf(_went.signed_angle_to(going, Vector3.UP) / delta, -BEND_MOST, BEND_MOST)
	_went = going
	_bend = lerpf(_bend, turn, 1.0 - exp(-delta / BEND_SECONDS))


# The first phase marks where the ball is. From the second on the hand strikes where it is going, so a ball that only
# rolls on is never safe. Steer, brake or jump.
func _commit_hand() -> void:
	var ball := _ball()
	var center := _hub()
	var warn := (BANG - _mark_at) * beat.seconds
	var out := _hand_way(warn)
	_aim = out if out != Vector3.ZERO else hand.heading
	# A clap may have hit only just before. Then the hand comes down without a blow.
	if not _may_strike(warn + ON_TIME):
		return
	var lane := MindAttacks.hand_lane(center, _aim, MindRoom.rim_r(), warn)
	lane["half"] = float(lane["half"]) * BigBlow.wider(_mark_at == BIG_MARK)
	_lay(lane, ball, _mark_at, BANG, _swing_hand if _mark_at == BIG_MARK else Callable())


# Whether the blow of the hand that is on its way still lies marked: a hit takes it back.
func _hand_marked() -> bool:
	return attacks.any(func(attack: Dictionary) -> bool: return attack["to"] == BANG and not attack["landed"])


func _hand_way(warn: float) -> Vector3:
	return _way_ahead(_hub(), warn) if phase >= 2 else way_ahead(_hub(), _ball(), _ball())


func _swing_hand(h: Hazard) -> void:
	var out := _hand_way(h.seconds_until_live())
	if out != Vector3.ZERO:
		_aim = out
	h.heading = _aim


# Whether a strike that takes this long to land comes late enough after the last hit.
func _may_strike(warn: float) -> bool:
	return clock + warn >= hit_at + SPARES_FOR


# After a hit the strikes that are still on their way are taken back: their marks go out and the glove returns to its guard.
func _take_back() -> void:
	for attack in attacks.duplicate():
		if not attack["landed"]:
			_let_go(attack)


# The music may turn faster while a strike is on its way. If it would then land too soon after a hit, it is taken back too.
func _take_back_early() -> void:
	for attack: Dictionary in attacks.duplicate():
		if not attack["landed"] and is_instance_valid(attack["hazards"][0]) and attack["hazards"][0].state == Hazard.WARN and not _may_strike(_lands_in(attack) + WAITS):
			_let_go(attack)


func _let_go(attack: Dictionary) -> void:
	attack["hazards"][0].queue_free()
	attacks.erase(attack)
	if attack["to"] == BANG:
		bells.quiet()


# The seconds until a marked strike lands, by the clock as it runs now.
func _lands_in(attack: Dictionary) -> float:
	if attack["to"] >= 0 and beat.running:
		return maxf(0.0, attack["to"] - beat.position) * beat.seconds
	var h: Hazard = attack["hazards"][0]
	return h.seconds_until_live()


# Whether a strike that comes down now meets the ball while it is live. The glove aims in the moment the hand lands.
func _is_landing(ball: Vector3) -> bool:
	var on: Vector3 = ball + ctx.player.planar_velocity() * MindAttacks.HAND_LIVE
	return attacks.any(func(attack: Dictionary) -> bool:
		var h = attack["hazards"][0]
		return is_instance_valid(h) and not h.is_done() and (attack["landed"] or h.contains(ball) or h.contains(ball.lerp(on, 0.5)) or h.contains(on)))


func _ball() -> Vector3:
	return ctx.player.ball_position()


func _hub() -> Vector3:
	return Vector3(pad.global_position.x, _top(), pad.global_position.z)


# The glove strikes after the hand, unless the hand has just hit the ball, and never on the way in that is free. The first
# time it opens in the second phase the glove holds back too. A hand that burns on the free way goes out with the opening.
func _open() -> void:
	hand.slam()
	room.burst_under(hand)
	warden.open_guard(OPEN_COUNTS[phase - 1] * beat.seconds + GUARD_PAD)
	var holds := phase == 2 and _opened_in < phase
	_opened_in = phase
	var ball: Vector3 = ctx.player.ball_position()
	var warn := (SLAP_LANDS - BANG) * beat.seconds
	var center := _hub()
	var from := _flat(ball - center)
	var asked := WrongWay.ways_in(guard.cover, from, room.ramps())
	for attack: Dictionary in attacks:
		var h: Hazard = attack["hazards"][0]
		attack["brief"] = asked.any(func(line: PackedVector2Array) -> bool:
			return WrongWay.apart(line, _flat(h.heading * WrongWay.MEETS_R), _flat(h.heading * h.length)) < h.half_width + float(ctx.tuning.RADIUS))
		# If it has to wait, it still hits only who was under it now, and not who sets off on the free way.
		attack["spares"] = attack["brief"] and not _may_strike(ON_TIME) and not h.contains(ball)
	if phase >= 2 and guard.gloves > 0 and not holds and not _is_landing(ball) and _may_strike(warn + ON_TIME):
		var there := ahead_of(ball, ctx.player.planar_velocity(), warn, center, _bend)
		var strike := WrongWay.strike(guard.cover, from, _flat(there - center), room.ramps())
		if not strike.is_empty():
			var way := Vector3(strike["way"].x, 0.0, strike["way"].y)
			_lay(MindAttacks.glove_slap(center + way * strike["near"], way, warn, strike["far"] - strike["near"]), ball, BANG, SLAP_LANDS)


static func _flat(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)


# Whether the ball had already set off for the machine: rolling at it from near by, or in the air and there in time.
func _on_the_way() -> bool:
	var ball: Vector3 = ctx.player.ball_position()
	var to := Vector3(warden.global_position.x - ball.x, 0.0, warden.global_position.z - ball.z)
	var going: Vector3 = ctx.player.planar_velocity()
	var near := LATE_NEAR
	if not ctx.player.state.grounded:
		if to.length() < BLOCKED_R:
			return true
		near = maxf(near, going.length() * LATE_SECONDS + TOWER_R)
	return to.length() < near and going.length() > LATE_SPEED and going.normalized().dot(to.normalized()) > LATE_STRAIGHT


func _mark_clap() -> void:
	var warn := (ceilf(beat.position + CLAP_COUNTS) - beat.position) * beat.seconds
	if phase < LAST_PHASE and _may_strike(warn):
		_lay(MindAttacks.clap(_hub(), warn), _ball(), -1, -1)


func _shut() -> void:
	_late = 0.0
	if guard_open():
		warden.close_guard()
	warden.show_guard(guard.share())
	_lift()


func _lift() -> void:
	if hand.lying():
		hand.lift()
		ctx.events.world_fact.emit("mind_shut", _hub())


static func _counts(result: Dictionary) -> bool:
	return bool(result.get("shatter", false)) or bool(result.get("crack", false))


func _way(kind: String) -> String:
	return MindGuard.way_of(kind, ctx.player.ball_position().y - _top())


# Before a hit is shown: one that will not count bounces off, so it never looks like one that did. One that will count
# never bounces off, however light the ball is.
func machine_judge(result: Dictionary, kind: String) -> Dictionary:
	var fit: bool = guard_open() and not _struck and (_counts(result) or not kind in CONTACTS)
	var covered: bool = fit and kind in CONTACTS and _way(kind) == guard.cover
	if fit and not covered:
		return result.merged({"full": true, "glance": false}, true) if kind in CONTACTS else result
	var out := result.duplicate()
	out.merge({"full": false, "shatter": false, "crack": false, "dealt": 0.0, "covered": covered}, true)
	return out


# The Mind strikes with its hands alone. The pulse of an ordinary Warden would hurt at its foot and lift the ball.
func charge_allowed(_warden) -> bool:
	return false


# A hit on the open Mind. One blow counts to a cycle, and only by the way its gloves leave clear.
func machine_runs() -> bool:
	return state == FIGHT


func machine_blow(result: Dictionary, kind: String) -> Dictionary:
	var ball: Vector3 = ctx.player.ball_position()
	if bool(result.get("covered", false)):
		return result
	if not kind in CONTACTS or not _counts(result):
		return result
	var out := result.duplicate()
	out["shatter"] = false
	out["crack"] = false
	out["dealt"] = 0.0
	if _struck:
		return out
	var cover_before := guard.cover
	var answer := guard.strike(_way(kind), warden.monster_build())
	_struck = true
	_shut_due = true
	_blow_at = clock
	if is_instance_valid(_dress):
		_dress.jerk(warden.global_position - ball)
	beat.release()
	if cover_before != "":
		gloves.knock_off(warden.global_position - ball)
		_discover(CodexEntries.MIND_PLATE, ball)
		if guard.cover != cover_before:
			_show_habit()
	ctx.events.world_fact.emit("mind_struck", ball)
	if phase == LAST_PHASE:
		_whip = WHIP_SECONDS
		_discover(CodexEntries.MIND_RUSH, ball)
	if answer == "broken":
		out["shatter"] = true
		out["dealt"] = result["dealt"]
	return out


func just_struck() -> bool:
	return clock - _blow_at < STRUCK_SECONDS


# The dial is out of reach. The place to hit is on the tower, on the ball's side and as high as the ball: the hand
# is a ramp, and from up there a mark at the foot would lie across the ball.
func strike_point() -> Vector3:
	var hub := warden.global_position
	var ball: Vector3 = ctx.player.shown_position()
	var out := (ball - hub).slide(Vector3.UP)
	return Vector3(hub.x, _top() + clampf(ball.y - _top(), STRIKE_UP.x, STRIKE_UP.y), hub.z) + out.normalized() * TOWER_R


func guard_fields() -> Dictionary:
	return guard.fields()


# A blow that does not count rings and sparks where it met the machine, and a stop sign says this way is shut.
func _on_bounced(enemy: Node3D, kind: String, _punch: float, _plating: float) -> void:
	if enemy != warden or state != FIGHT or not kind in CONTACTS or just_struck() or clock - _clang_at < CLANG_APART:
		return
	_clang_at = clock
	var ball: Vector3 = ctx.player.ball_position()
	gloves.refuse(ball)
	var to := Vector3(warden.global_position.x - ball.x, 0.0, warden.global_position.z - ball.z)
	ctx.events.world_fact.emit("mind_blocked", ball + to.normalized() * float(ctx.tuning.RADIUS))


func _show_habit() -> void:
	if warden.fleet != null:
		var habit := "ram" if guard.cover == MindGuard.SIDES else "smash"
		warden.fleet.mind_adapt(habit, Habits.BRACES[habit]["icon"], warden.global_position + Vector3.UP * 5.0)


func _on_cabinet_burst(at: Vector3) -> void:
	ctx.events.world_fact.emit("mind_cards", at)
	if ctx.build != null:
		ctx.build.scrap.drop(drop_point(at.x, at.z, 0.6), MindRoom.CABINET_SCRAP, ctx.build.loot_rng)


# A weight on the floor jams the clock: whatever it had marked is let go, and the guard hangs open.
func _on_weight_fell(at: Vector3) -> void:
	ctx.events.world_fact.emit("mind_weight", at)
	if phase == 3:
		_discover(CodexEntries.MIND_SPLIT_LANE, at)
	if phase != 3 or state != FIGHT or _in_transition():
		return
	_clear_attacks()
	bells.quiet()
	_struck = false
	_late = 0.0
	beat.jam(BANG, JAM_COUNTS - OPEN_COUNTS[phase - 1])
	hand.slam()
	warden.open_guard(JAM_COUNTS * beat.seconds)


# No beat. The last glove turns after the ball and the way in is behind it.
func _step_loose(delta: float) -> void:
	var ball: Vector3 = ctx.player.ball_position()
	var to := Vector3(ball.x - warden.global_position.x, 0.0, ball.z - warden.global_position.z)
	_loose_since += delta
	bells.step_lost(delta, ball)
	_slap_rest = maxf(0.0, _slap_rest - delta)
	_slow_for = _slow_for + delta if ball_slow() else 0.0
	_comes = _slow_for >= COMES_AFTER and (_comes or to.length() > SLAP_RANGE)
	if to.length() < 0.5:
		return
	var turn: float = gloves.facing.signed_angle_to(to.normalized(), Vector3.UP)
	if attacks.is_empty() and not listens():
		var rate := WHIP_RATE if _struck else FACE_RATE_TIRED if _loose_since >= TIRED_SECONDS else FACE_RATE
		gloves.facing = gloves.facing.rotated(Vector3.UP, clampf(turn, -rate * delta, rate * delta))
	_behind = absf(turn) > (IN_FRONT if _behind else BEHIND)
	_whip = maxf(0.0, _whip - delta)
	_struck = _struck and _whip > 0.0 and absf(turn) > SLAP_AT
	if _behind and not _struck:
		warden.open_guard(GUARD_PAD)
	elif guard_open():
		warden.close_guard()
	var big := big_blow.due()
	var warn := LOOSE_WARN + BigBlow.longer(big)
	if attacks.is_empty() and not listens() and _slap_rest <= 0.0 and _may_strike(warn) and not _behind and to.length() < SLAP_RANGE:
		_slap_rest = SLAP_REST
		var from := Vector3(warden.global_position.x, _top(), warden.global_position.z)
		_lay(MindAttacks.glove_slap(from, _slap_way(_way_ahead(from, warn)), warn, MindAttacks.LOOSE_REACH), ball, -1, -1,
			_swing_slap if big else Callable())


func _swing_slap(h: Hazard) -> void:
	h.heading = _slap_way(_way_ahead(h.centre, h.seconds_until_live()))


# The last glove slaps where the ball is going, as far round as its arm goes. Behind the machine it cannot reach.
func _slap_way(to: Vector3) -> Vector3:
	var turn := gloves.facing.signed_angle_to(to, Vector3.UP)
	return gloves.facing.rotated(Vector3.UP, clampf(turn, -SLAP_ROUND, SLAP_ROUND))


# Puts one mark on the floor. The big one is given how it follows the ball.
# Between two counts it follows the clock, so it lands on the beat and not near it.
func _lay(d: Dictionary, ball: Vector3, from: int, to: int, follow := Callable()) -> void:
	var big := follow.is_valid()
	attack_count += 1
	big_blow.marked(big)
	var h: Hazard = MindAttacks.build(d)
	h.big = big
	h.struck_by = String(_row()["kind"])
	h.ground = Callable(self, "ground_height_at")
	h.tall = true  # The hand and the gloves come down from above, on the bank as on the floor.
	if big:
		h.take_aim(h.warn_seconds / float(to - from) if to >= 0 else BigBlow.LONGER_S, follow)
	ctx.root.add_child(h)
	if not big:
		_dress_mark(h, d["family"])
	attacks.append({"hazards": [h], "family": String(d["family"]), "landed": false, "bare": big, "aimed": h.contains(ball), "from": from, "to": to,
		"out": Vector2(ball.x - h.centre.x, ball.z - h.centre.z).length()})
	ctx.events.boss_attack_telegraphed.emit(String(d["id"]), h.warn_seconds)
	if big:
		BigBlow.sound(_sound(), h.centre)
	var ledger: Dictionary = ctx.run.get_meta("boss_attacks", {})
	ledger[d["family"]] = int(ledger.get(d["family"], 0)) + 1
	ctx.run.set_meta("boss_attacks", ledger)


func _dress_mark(h: Hazard, family: String) -> void:
	AttackRupture.attach(h, family)
	MindDress.attach_contact(h)


func _step_attacks() -> void:
	var delta := get_physics_process_delta_time()
	var ball: Vector3 = ctx.player.ball_position()
	_take_back_early()
	for attack: Dictionary in attacks.duplicate():
		var h = attack["hazards"][0]
		if not is_instance_valid(h):
			attacks.erase(attack)
			continue
		var mark: Hazard = h
		if attack.get("over", false):
			h.finish()
		var gone := delta
		# A clock that is held open does not hold up the slap: it still lands the same number of counts later.
		if attack["from"] == BANG and beat.held():
			attack["to"] = -1
		if attack["to"] >= 0 and h.state == h.WARN and beat.running:
			var share := clampf((beat.position - attack["from"]) / float(attack["to"] - attack["from"]), 0.0, 1.0)
			gone = h.warn_seconds * share - h.age
		if h.state == h.WARN and not _may_strike(0.0):
			gone = minf(gone, mark.seconds_until_live() - JUST_BEFORE)
		h.step(maxf(0.0, gone))
		if attack["bare"] and not mark.aiming():
			attack["bare"] = false
			attack["aimed"] = mark.contains(ball)
			_dress_mark(mark, attack["family"])
		if h.is_live() and not attack["landed"] and not attack.get("spares", false) and mark.contains(ball):
			attack["landed"] = true
			hit_at = clock
			landings.append({"id": h.attack_id, "frame": Engine.get_physics_frames()})
			ctx.run.big_hit("mind_%s" % attack["family"], ChallengeDials.damage("mind", 1.0, phase), BigBlow.cost("mind", h.big))
		attack["over"] = h.is_live() and attack.get("brief", false)
		if h.is_done():
			h.queue_free()
			attacks.erase(attack)
			if attack["aimed"] and not attack["landed"]:
				_discover("mind_" + String(attack["family"]), ball)
	if hit_at == clock:
		_take_back()


func _on_warden_died(at: Vector3, scrap: int) -> void:
	if state == FIGHT:
		_discover("mind_quiet_gun", at)
		if ctx.run.class_def != null and ctx.run.class_def.id == "remembered_cannon":
			_discover("cannon_old_tune", at)
	_clear_attacks()
	bells.quiet()
	_phases = null
	beat.stop()
	if state == FIGHT:
		_begin_rest()
	super(at, scrap)


func _begin_rest() -> void:
	var sound = _sound()
	var stops: Array[float] = []
	if sound != null:
		stops = sound.band_plays_off()
	rest.begin(stops)
	ctx.lamps.owe(MindRest.NOTCH)
	below.fall_silent()
	below.spill(warden.global_position, ctx.player.ball_position(), looking())
	gloves.hold_out()
	room.leave_wreck(warden.global_position)
	if is_instance_valid(_dress):
		_dress.lay_down()
	_book_rest()


# What of the rest is still to be heard, from the rest's own clock.
func _book_rest() -> void:
	var sound = _sound()
	if sound == null:
		return
	for k in MindRest.GLOVES:
		if rest.lands[k] > rest.clock:
			sound.book_on_beat(REST_SOUNDS[k], rest.lands[k] - rest.clock, 3.0)
	if MindRest.OFFER_AT + OFFER_TICK > rest.clock:
		sound.book_on_beat("lock_tick", MindRest.OFFER_AT + OFFER_TICK - rest.clock)


# The sound system plays on while the game is paused. What was booked ahead would be heard over the pause menu.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_unbook()
	elif what == NOTIFICATION_UNPAUSED and rest.on():
		_book_rest()


func _unbook() -> void:
	if (state == FIGHT or rest.on()) and _sound() != null:
		for sound: String in SOUNDS + REST_SOUNDS:
			_sound().unbook(sound)
		if _sound().weather_bed() == ROLL:
			_sound().shape_weather(0.0, 1.0)


func _publish_posture() -> void:
	if is_instance_valid(warden) and warden.fleet != null:
		return
	super()


func _clear_attacks() -> void:
	for attack in attacks:
		for h in attack["hazards"]:
			if is_instance_valid(h):
				h.queue_free()
	attacks.clear()


func _in_transition() -> bool:
	return _phases != null and _phases.in_transition()


func jump_to_phase(next: int) -> void:
	if not active() or not is_instance_valid(warden):
		return
	var target := clampi(next, 1, LAST_PHASE)
	warden.posture_model().chunks = BossPosture.CHUNKS - (target - 1)
	_enter_phase(target)


func _enter_phase(next: int) -> void:
	phase = clampi(next, 1, LAST_PHASE)
	_clear_attacks()
	bells.quiet()
	_shut()
	_struck = false
	guard.start_piece(MindGuard.LAST_BLOWS if phase == LAST_PHASE else MindGuard.BLOWS)
	guard.uncover()
	beat.stop()
	beat.tempo(phase)
	if _phases != null:
		_phases.enter(mini(phase, FightPhases.BOSS_MAX), clock)
	room.raise_kickers(false)
	_throw_plate()
	room.hang_weights(false)
	if phase == 2:
		guard.cover_habit(warden.fleet.habits if warden.fleet != null else null)
	elif phase >= 3:
		guard.gloves = 1
		gloves.keep_one()
	# A ball that lies still through the break is walked up to at once. One that rolls starts the count anew.
	_slow_for = COMES_AFTER
	_comes = false
	if phase == LAST_PHASE:
		_loose_since = 0.0
		if _sound() != null:
			_sound().prepare_weather(WIND)
			_sound().prepare_weather(ROLL)
		_slap_rest = SLAP_REST
		var away: Vector3 = ctx.player.ball_position() - _hub()
		away.y = 0.0
		_step_off = -away.normalized() if away.length() > 0.5 else hand.heading
		gloves.facing = -_step_off
		hand.go_limp()
		bells.lose_time()
		below.keep_beating(WALK_OUT_COUNTS * beat.seconds)
	ctx.events.emit_signal("boss_phase_changed", MindAttacks.anthem_phase(phase), "")


# The player first sees what broke, then what comes for it.
func _throw_plate() -> void:
	_plate_left = PLATE_SECONDS
	if not is_instance_valid(_dress):
		return
	var plate = _dress.throw_plate(phase - 1, ctx.player.ball_position(), looking(), 1.0 if phase % 2 == 0 else -1.0)
	if plate != null:
		plate.ground = room.surface
		plate.landed.connect(func(at: Vector3): ctx.events.world_fact.emit("mind_plate", at))


func _step_plate(delta: float) -> void:
	if _plate_left <= 0.0:
		return
	_plate_left -= delta
	if _plate_left <= 0.0 and phase == 2:
		room.raise_kickers(true)
		_show_habit()


func _step_husk_takeover(delta: float) -> void:
	_takeover_cd = maxf(0.0, _takeover_cd - delta)
	if is_instance_valid(_takeover_husk):
		if not _takeover_husk.takeover_active:
			_takeover_husk = null
		return
	if _takeover_cd > 0.0 or ctx == null or ctx.spawner == null:
		return
	var mgr = ctx.spawner.get("ally_husks")
	if mgr == null or not mgr.has_method("first_takeover_target"):
		return
	var origin: Vector3 = warden.global_position if is_instance_valid(warden) else Vector3.ZERO
	var husk: AllyHusk.HuskUnit = mgr.first_takeover_target(origin, TAKEOVER_RANGE)
	if husk != null:
		attempt_husk_takeover(husk)


func attempt_husk_takeover(husk: AllyHusk.HuskUnit) -> bool:
	if ctx == null or ctx.spawner == null or husk == null or not is_instance_valid(husk):
		return false
	var mgr = ctx.spawner.get("ally_husks")
	if mgr == null or not mgr.begin_takeover(husk, self, AllyHusk.TAKEOVER_WARN_SECONDS):
		return false
	_takeover_husk = husk
	takeovers_started += 1
	return true


func on_takeover_interrupted(_husk) -> void:
	_takeover_husk = null
	_takeover_cd = TAKEOVER_COOLDOWN
	takeovers_interrupted += 1
	beat.drop()


func on_takeover_completed(_husk) -> void:
	_takeover_husk = null
	_takeover_cd = TAKEOVER_COOLDOWN
	takeovers_completed += 1


func ground_height_at(point: Vector3) -> float:
	if not is_instance_valid(room):
		return super(point)
	return maxf(room.surface(point.x, point.z), hand.surface(point))


func music_state() -> Dictionary:
	var out := super()
	if not out.is_empty():
		out["id"] = String(_row().get("music", BOSS_ID))
		out["phase"] = MindAttacks.anthem_phase(phase)
		out["anthem_bpm_delta"] = MindAttacks.anthem_bpm_delta(phase)
		out["finale_lift_semitones"] = MindAttacks.finale_lift_semitones(phase)
	return out


# The one thing to do now.
func plate_reading(_warden = null) -> Dictionary:
	return {"phase": phase if active() else 0, "open": guard_open(), "job": job(), "quiet": door_quiet(), "stuck": _lost()}


# Some turns of the clock without a blow, or a long chase after the last glove: the player needs to be told again.
func _lost() -> bool:
	return _loose_since >= TIRED_SECONDS if phase == LAST_PHASE else guard.idle_cycles >= MindGuard.STUCK_CYCLES


func job() -> String:
	if not active() or not is_instance_valid(warden):
		return ""
	if shows_open() and not _struck and not just_struck() and _leaning >= FOOT_SECONDS:
		return "mind_run_up"
	if phase == LAST_PHASE:
		return "mind_strike" if guard_open() else "mind_behind"
	if shows_open() and not _struck:
		return {"": "mind_strike", MindGuard.SIDES: "mind_over", MindGuard.TOP: "mind_side"}[guard.cover]
	return "mind_weight" if phase == 3 and weight_ready() != null else "mind_dodge"


func weight_ready() -> Variant:
	var ball: Vector3 = ctx.player.ball_position()
	var lens := get_viewport().get_camera_3d()
	return room.weight_to_hook(ball, lens.global_position if lens != null else ball, warden.global_position)


func plate_targets(_warden = null) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	match job():
		"mind_weight":
			out.append({"at": weight_ready().global_position, "what": "latch", "show_tag": false})
		"mind_strike", "mind_side":
			out.append({"at": warden.global_position + Vector3.UP * 1.6, "what": "", "show_tag": false})
		"mind_over":
			out.append({"at": warden.global_position + Vector3.UP * 5.0, "what": "", "show_tag": false})
	return out


func objective_text() -> String:
	if state != FIGHT or not is_instance_valid(warden):
		return super()
	return {"mind_dodge": "Keep off the marked line, then hit the Mind while its hand is down.",
		"mind_strike": "The Mind is open. Hit it.",
		"mind_run_up": "You are too close to hit it. Back up, then roll into it.",
		"mind_over": "Its gloves cover the sides. Come in over the top.",
		"mind_side": "Its gloves cover the top. Hit it from the side.",
		"mind_weight": "Hook a hanging weight and hold on to jam the clock.",
		"mind_behind": "Its last glove faces you. Get behind it."}.get(job(), "")
