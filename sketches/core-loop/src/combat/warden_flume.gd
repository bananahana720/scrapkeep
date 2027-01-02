extends RefCounted

const Swing := preload("res://src/combat/flume_swing.gd")
const Booms := preload("res://src/combat/flume_booms.gd")
const Gate := preload("res://src/combat/flume_gate.gd")
const ReliefValve := preload("res://src/combat/relief_valve.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Wreck := preload("res://src/combat/flume_wreck.gd")
# The models are drawn at two thirds of the size they stand in the drum.
const SIZE := 1.5
const REST_REACH := 9.2
const OFFER_REACH := 11.5
# Low enough for the hook to take it with a level view, high enough for a ball to roll underneath.
const REST_HEIGHT := 5.0
const OFFER_DIP := 1.5
# A blow counts from a speed that takes a run-up. A slower one gets a dull answer and winds nothing.
const RAM_SPEED := 20.0
const NUDGE_SPEED := 6.0
# Slower than this round the pump, the ball turns nothing. Fast enough to wind a cap open is fast enough to fly in.
const TURN_SPEED := 8.0
const SLEW := 4.0
# With a ball on the line the wheel has weight: it goes round with the ball, makes up what is missing this fast, and never
# gains or loses more than this in a second, nor turns faster than this. A wheel that jumps to its place flings the ball.
const FOLLOWS := 8.0
const WEIGHT := 12.0
const DRAWS := 2.6
# How far ahead of a hooked ball the wheel runs, and up to which speed. Below STARTS the ball has no way round yet.
const LEAD := 0.9
const CARRY := 22.0
# Once a ball on the line has turned round, the wheel comes to its other side this fast, in radians a second. Any faster,
# a short tight line would snatch the ball off the floor.
const PULLS := 1.5
const STARTS := 4.0
# A wheel that has chosen its way round keeps it until the ball goes this fast the other way.
const TURNED := 8.0
# From this share of a full push sideways on, the held way decides which way round the wheel runs.
const STEERS := 0.35
# Swung the wrong way the wheel jams: every so often it knocks, jerks a little the right way and falls back.
const KNOCK_EVERY := 0.7
const KNOCK := 0.16
const JERK := 0.11
# Its red plate and ring on the floor say the same as the water's mark, and it throws the ball off the line.
const UNWANTED := "ramp_flipper"
# The pump's skirt is solid: straight up to where it narrows to the neck. The ball slides along it.
const SKIRT := 8.0
# The drawn housing with everything on its rim, for the picture's lens alone: radius and height, no hollows in it.
const HOUSING_RINGS: Array[Vector2] = [Vector2(8.3, -1.0), Vector2(8.3, 2.2), Vector2(7.9, 3.6), Vector2(7.0, 5.2),
	Vector2(6.0, 6.6), Vector2(4.5, 8.6), Vector2(4.5, 9.2)]
const SKIRT_RINGS: Array[Vector2] = [Vector2(8.0, -1.0), Vector2(8.0, 3.0), Vector2(4.2, 7.5), Vector2(4.2, 9.0)]
const THUD_SPEED := 6.0
const Pressure := preload("res://src/combat/flume_pressure.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const Augments := preload("res://src/movement/augments.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")

# One volley cracks a chunk. A later volley or a ball through the open mouth
# finishes it. Reuse the posture crack so the plate shows the half hit.
class PumpPosture extends "res://src/combat/boss_posture.gd":
	var mounted_warden: WeakRef
	var passing := false
	var fired_on := -1

	func judge(hit: Dictionary) -> Dictionary:
		var result := super.judge(hit)
		result.merge({"gain": 0.0, "shatter": false, "crack": false, "dealt": 0.0, "take": 1}, true)
		if not staggered or chunks <= 0 or hit.circuit:
			_changes_nothing(result)
			return result
		var shot: bool = not result.contact and hit.punch > 0 and fired_on != staggers
		if passing or (shot and cracked):
			result.merge({"shatter": true, "part": hit.point, "full": true, "glance": false,
					"dealt": maxf(0.0, float(hit.hp) - float(hit.max_hp) * (chunks - 1) / 3.0)}, true)
		elif shot:
			result.merge({"crack": true, "part": hit.point, "full": true, "glance": false,
					"dealt": float(hit.max_hp) / 6.0}, true)
		else:
			_changes_nothing(result)
		return result

	# No ring, no light and no number for a blow that costs the pump nothing: it answers dull.
	func _changes_nothing(result: Dictionary) -> void:
		result.merge({"absorbed": true, "futile": true}, true)

	func apply(result: Dictionary, frame: int) -> void:
		if not staggered and not result.get("lift", false):
			return
		if result.get("crack", false):
			fired_on = staggers
		super.apply(result, frame)


var swing := Swing.new()
var pressure := Pressure.new()
var booms := Booms.new()
var gate: Gate
var clock := 0.0
var _view
# How long the relief valve has turned.
var _valve_s := 0.0
var valve_shuts := 0
const VALVE_SHUTS := "relief_valve_shut"
var _released := false
# Caps this fight's held pulls have opened.
var pulls_done := 0
# While the ring of a lost pull runs empty beside the wheel, the wheel's own ring waits.
const RING_WAITS := 0.5
var _ring_waits := 0.0
var arm_yaw := PI
var _arm_time := 0.0
var _bank_reach := true
# In the last round the wheel goes dark as soon as the ball rolls in under it. Whoever aimed at the light presses a moment
# later, so the hook still takes the wheel for this long, and it lights up again.
const KEEPS_S := 0.4
var _keeps := 0.0
var _takes_line := true
# The ball on the line goes round the way that winds nothing. It counts after this long, from the speed on that a pull needs,
# and is over after so long below the lower speed or the right way round.
const WRONG_SHOWS := 0.3
const WRONG_GOES := 0.2
const WRONG_STAYS := 5.0
const TURNS_IN := 0.6
var _wrong := false
var _wrong_for := 0.0
var _turning := false
var _wound_from := 0.0
var _on_line := false
var _in_cap := false
var _landed := false
# The ball was let go at the open mouth and has not come past it yet.
var _thrown := false
var _knock := 0.0
var _at_skirt := false
var _inward := 0.0
var _side := 0.0
var _lead := 0.0
# A ball is on the line, also while a mouth stands open and nothing winds.
var _hangs := false
var _turned_round := false
var _turns := 0.0
var _hub := Vector3.INF
var _hub_moves := Vector3.ZERO
var _skirt: StaticBody3D
var _trace := OS.has_environment("PUMP_TRACE")
var _source := ""
var _after: Array[Dictionary] = []


func install(w) -> void:
	pressure.origin = w.terrain.drop_point(w.home.x, w.home.z, 0.0)
	w.replace_posture(PumpPosture.new())
	w.posture_model().chunks = w.chunk_count()
	w.set_meta("warden_hint", "")
	w.set_meta("hides_beacon", true)
	w.hide_placeholder_body()
	for child in w.get_children():
		if child is CollisionShape3D:
			child.disabled = true
	w.fit_camera_shell()
	if w.fleet != null and is_instance_valid(w.fleet.ctx.camera):
		w.fleet.ctx.camera.frame_above_ball(w)
	if w.fleet != null:
		w.fleet.ctx.flow.beacon.retire_ring()
	_stand(w)
	_offer(w)


# While there is something to hold, whoever looks at any part of the pump hooks the wheel, however steeply it hangs over the
# ball. At other times the pump keeps an empty list of handles, so no hook marks it or takes it.
func _offer(w) -> void:
	w.set_harpoon_anchor(_holds())
	_takes_line = _takes()
	if _takes_line:
		w.remove_meta(Augments.HANDLES)
		w.set_meta(Augments.BODY_FROM, grip_foot())
	else:
		w.set_meta(Augments.HANDLES, [])
		w.remove_meta(Augments.BODY_FROM)


# The wheel is lit in exactly the places and moments in which a line on it would hold.
func _holds() -> bool:
	return swing.return_left <= 0.0 and (swing.phase < 3 or _bank_reach)


# It takes the hook that much longer than it is lit.
func _takes() -> bool:
	return _holds() or (swing.return_left <= 0.0 and _keeps > 0.0001)


func _stand(w) -> void:
	var hull := ConvexPolygonShape3D.new()
	hull.points = _turned(SKIRT_RINGS)
	var shape := CollisionShape3D.new()
	shape.shape = hull
	_skirt = StaticBody3D.new()
	_skirt.name = "PumpSkirt"
	_skirt.top_level = true
	_skirt.collision_layer = Augments.WORLD_MASK
	_skirt.collision_mask = 0
	_skirt.physics_material_override = PhysicsMaterial.new()
	_skirt.physics_material_override.friction = 0.0
	_skirt.add_child(shape)
	w.add_child(_skirt)
	_skirt.global_position = pressure.origin
	_skirt.add_child(ChaseCamera.lens_hull(_turned(HOUSING_RINGS)))


static func _turned(rings: Array[Vector2]) -> PackedVector3Array:
	var points := PackedVector3Array()
	for ring in rings:
		for i in 24:
			points.append(Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 24.0) * ring.x + Vector3.UP * ring.y)
	return points


# Whether a place, measured from the middle of the pump on the floor, is inside the drawn housing.
static func houses(at: Vector3) -> bool:
	var out := Vector2(at.x, at.z).length()
	for i in HOUSING_RINGS.size() - 1:
		var low := HOUSING_RINGS[i]
		var high := HOUSING_RINGS[i + 1]
		if at.y >= low.y and at.y <= high.y:
			return out < remap(at.y, low.y, high.y, low.x, high.x)
	return false


func bind_pump(view) -> void:
	_view = view


func figure() -> Array:
	return _view.figure() if is_instance_valid(_view) else []


func line_fuse() -> Swing:
	return swing


# How far the player has wound the live cap open, from 0 to 1. Without a line on the wheel it is 0.
func build_share() -> float:
	return clampf(swing.lift, 0.0, 1.0) if swing.hooked else 0.0


func arm_extension() -> float:
	return (OFFER_REACH - REST_REACH) * sin(PI * swing.help_left / 2.0)


# How far the pump jerks the right way while it is swung the wrong way, as a yaw.
func jerk() -> float:
	if _knock <= 0.0 or _knock >= KNOCK:
		return 0.0
	return -swing.turn * JERK * sin(PI * _knock / KNOCK)


func grip_point() -> Vector3:
	return _grip_at(arm_yaw + jerk())


func _grip_at(yaw: float) -> Vector3:
	var height := REST_HEIGHT + swing.height() - sin(PI * swing.help_left / 2.0) * OFFER_DIP
	var reach := Vector3.RIGHT.rotated(Vector3.UP, yaw) * (REST_REACH + arm_extension())
	return pressure.origin + reach + Vector3.UP * height


# On the ball's side of the pump, in the open, and just clear of the floor so the floor cannot hide it.
func grip_foot() -> Vector3:
	var grip := grip_point()
	return Vector3(grip.x, pressure.origin.y + 0.2, grip.z)


# The middle of the mouth that opens next, or stands open.
func core_point() -> Vector3:
	return pressure.origin + booms.mouth()


# Hooked, the wheel runs ahead of a slow ball, so a line thrown straight at the pump pulls it round and not to a stop.
# A ball that goes round fast enough by itself has the wheel at its side. Whoever steers one way round never gets pulled
# the other way. Going the wrong way, nobody helps, and against a ball that still rolls fast the wheel does not pull: the
# player's own steering brings it to a turn first.
func _ahead(to: Vector3, motion: Vector3, held: Vector3) -> float:
	if not _hangs:
		_side = 0.0
		_turned_round = false
		return 0.0
	var before := _side
	var going := to.normalized().cross(motion).y
	var right := -swing.turn
	var steer := to.normalized().cross(held).y
	if absf(steer) >= STEERS and going * steer > -STARTS * absf(steer):
		_side = signf(steer)
	elif absf(going) >= (STARTS if going * _side >= 0.0 else TURNED):
		_side = signf(going)
	elif _side == 0.0:
		_side = right if right != 0.0 else (1.0 if going >= 0.0 else -1.0)
	_turned_round = _turned_round or before * _side < 0.0
	if (right != 0.0 and _side != right) or steer * _side <= -STEERS:
		return 0.0
	return _side * LEAD * clampf(1.0 - going * _side / CARRY, 0.0, 1.0)


func mount_offset(w, time: float) -> Vector3:
	# Slew the real pin around the rack. Neither the renderer nor the
	# camera decides where a line attaches, even on a headless run.
	var dt := maxf(0.0, time - _arm_time)
	_arm_time = time
	if is_instance_valid(w.target):
		_hangs = _line_on(w)
		var to: Vector3 = w.target.shown_position() - pressure.origin
		if Vector2(to.x, to.z).length() > 3.0:
			var motion: Vector3 = w.target.planar_velocity()
			var want := _ahead(to, motion, w.target.held_heading())
			var goes_round := clampf(to.cross(motion).y / Vector2(to.x, to.z).length_squared(), -DRAWS, DRAWS)
			_lead = move_toward(_lead, want, (PULLS if _turned_round else SLEW) * dt) if _hangs else want
			var place := atan2(-to.z, to.x) + _lead
			if _hangs:
				var push := FOLLOWS * FOLLOWS * angle_difference(arm_yaw, place) + 2.0 * FOLLOWS * (goes_round - _turns)
				_turns = clampf(_turns + clampf(push, -WEIGHT, WEIGHT) * dt, -DRAWS, DRAWS)
				arm_yaw = wrapf(arm_yaw + _turns * dt, -PI, PI)
			else:
				_turns = goes_round
				arm_yaw = rotate_toward(arm_yaw, place, SLEW * dt)
	var hub := _grip_at(arm_yaw)
	_hub_moves = (hub - _hub) / dt if dt > 0.0 and _hub.is_finite() else Vector3.ZERO
	_hub = hub
	return (core_point() if w.staggered() else grip_point()) - w.home


# The body jumps between the wheel and the open mouth, and the wheel jerks when it is swung the wrong way. The line hangs on
# the wheel all the while and must not feel either.
func grip_velocity() -> Vector3:
	return _hub_moves


# Only in the second round, from the air, does the way into the open mouth take a smash.
func rolls_in() -> bool:
	return swing.phase != 2


# Nobody joins the fight while the line holds, while a mouth stands open, or in the last round. In the first two rounds
# nobody comes before the first catch either, so nothing stands in the way of it. Whoever puts it off has Swing.HELP seconds.
func _hold_helpers(w, held: bool) -> void:
	w.fleet.ctx.root.world.director.hold_crews("fight", held)


func _line_state(state: String, target, _at: Vector3, _cause: String, w) -> void:
	if state == "let_go" and target == w:
		_released = true


func step(w, dt: float) -> void:
	var ctx = w.fleet.ctx
	if _takes_line:
		w.set_meta(Augments.BODY_FROM, grip_foot())
	var body: Node3D = w
	var stunned: bool = body.call(&"staggered")
	_catch(w.fleet.ctx.player, stunned and not _line_on(w), dt)
	if is_instance_valid(_view):
		_view.pose(w, self)
	if gate != null:
		gate.step(dt, ctx.player.shown_position() - pressure.origin, ctx.player.state.velocity,
				ctx.flow.engaged() and ctx.run.hp > 0.0 and w.hp > 0.0)
	if not ctx.flow.engaged() or w.hp <= 0.0:
		return
	if clock == 0.0:
		pressure.approach(ctx.player.shown_position(), ctx.player.planar_velocity())
		ctx.events.line_state_changed.connect(_line_state.bind(w))
		var events: GameEvents = ctx.events
		var _heard := events.shot_fired.connect(_shot.bind(w))
		# The fight stands still from here on, so what was called never comes.
		var _ends := events.player_died.connect(_cue.bind(w, "silence"))
		if _trace:
			ctx.events.player_hit.connect(_record_hit.bind(w))
		_log(w, "start")
		ctx.root.world.director.keep_out(UNWANTED, true)
		booms.yaw = arm_yaw + PI
		gate = Gate.new()
		w.world_root.add_child(gate)
		gate.global_position = pressure.origin
		gate.foams.connect(_gate_cue.bind("sill"))
		gate.stands.connect(_gate_cue.bind("flap"))
		gate.falls.connect(_gate_cue.bind("knock"))
		if is_instance_valid(_view):
			_view.dress_gate(gate)
	clock += dt
	_ring_waits = maxf(0.0, _ring_waits - dt)
	var pilot = ctx.player
	var ball: Vector3 = pilot.shown_position()
	var v: Vector3 = pilot.planar_velocity()
	var rel := ball - pressure.origin
	var offset := Vector2(rel.x, rel.z)
	if _trace:
		if Engine.get_physics_frames() % 30 == 0:
			_log(w, "roll")
		while not _after.is_empty() and clock >= _after[0].at:
			_log(w, _after.pop_front().event)
	_watch_way(dt, offset, v)
	_hold_helpers(w, swing.hooked or swing.unproven() or swing.phase == 3 or w.staggered())
	var boss: Object = w
	var lies_open: bool = boss.call("staggered")
	if lies_open:
		if pressure.warning > 0.0:
			_cue(w, "hush")
		pressure.open_up()
	_water(w, dt, ball, v)
	_touch_skirt(w, offset, v)
	var attached := _line_on(w)
	if swing.phase == 3 and not attached:
		_bank_reach = offset.length() >= Swing.TROUGH + (0.5 if _bank_reach else 1.5)
		_keeps = KEEPS_S if _holds() else maxf(0.0, _keeps - dt)
	if w.staggered():
		if booms.within(booms.live, rel) and v.length() >= TURN_SPEED:
			_tear(w, v)
		_landed = _landed or pilot.state.grounded
		if _landed:
			# Missed from the air, the ball can still roll in: the mouth comes down to the floor for it.
			_tip(maxf(0.0, swing.rise - dt / Swing.CLIMB_TIME))
			if not _thrown:
				booms.settle(dt, false)
		if not attached and _offer_changed(w):
			_offer(w)
		return
	_landed = false
	_thrown = false
	booms.settle(dt)
	if attached and not swing.hooked and not _takes():
		# A line that went on while the mouth stood open, and then the horn was torn off.
		pilot.cut_line("out_of_reach")
		attached = false
	if attached and not swing.hooked:
		_bank_reach = true
		_offer(w)
		_log(w, "hook")
	var gap: float = pilot.kit.rope - ball.distance_to(grip_point())
	_wind(w, dt, rel, v, attached)
	var cap := -1 if attached else booms.struck(rel, v, RAM_SPEED)
	var rammed := cap >= 0 and not _in_cap
	var nudged := -1 if attached else booms.struck(rel, v, NUDGE_SPEED)
	if nudged >= 0 and cap < 0 and not _in_cap:
		_cue(w, "nudge")
	_in_cap = nudged >= 0
	if rammed:
		booms.live = cap
	var returning := swing.return_left > 0.0
	var letting_go := _released
	var beat := swing.step(dt, offset, Vector2(v.x, v.z), attached, gap, _released, _turning and booms.in_place(), rammed)
	_tip(swing.rise)
	booms.close = move_toward(booms.close, 1.0 if swing.phase == 3 else 0.0, dt)
	_released = false
	_jam(w, dt)
	if returning and swing.return_left <= 0.0:
		_cue(w, "offer")
	match beat:
		Swing.Beat.HELPING:
			_cue(w, "offer")
		Swing.Beat.RAM:
			_cue(w, "ram")
			w.fleet.events().enemy_struck.emit(w, "ram", v.length() * pilot.heft())
		Swing.Beat.OPEN:
			_cue(w, "release" if letting_go else "ram")
			pulls_done += int(letting_go)
			_thrown = letting_go
			w.posture_model().stagger_seconds = swing.open_seconds() if letting_go else 3.0
			w.apply_posture_hit({"gain": 100.0, "lift": true})
			if not w.staggered():
				swing.lift = 0.0
			elif not letting_go:
				# The blow that opens the cap has the ball in the mouth already.
				_tear(w, v)
		Swing.Beat.EARLY:
			_cue(w, "early")
			_ring_waits = RING_WAITS
		Swing.Beat.VENT:
			pilot.cut_line("vent")
			_cue(w, "vent")
			_hurt(w, "vent", rel.normalized())
		Swing.Beat.NONE:
			pass
	if not swing.hooked and _offer_changed(w):
		_offer(w)


# Before the picture is posed, so the horn is solid where it is drawn, however fast it leans.
func _catch(pilot: PlayerBall, free: bool, dt: float) -> void:
	var tuning: Tuning = pilot.tuning
	_thrown = _thrown and free and booms.catch(dt, pilot.shown_position() - pressure.origin,
			pilot.state.velocity, tuning.f("gravity"))


func _watch_way(dt: float, offset: Vector2, v: Vector3) -> void:
	var spin := offset.normalized().cross(Vector2(v.x, v.z))
	var against := swing.hooked and not swing.ready() and not swing.winds(spin) and absf(spin) >= (WRONG_STAYS if _wrong else Swing.MIN_ACROSS)
	_wrong_for = _wrong_for + dt if against != _wrong else 0.0
	if not swing.hooked:
		_wrong = false
	elif _wrong_for >= (WRONG_GOES if _wrong else WRONG_SHOWS) - 0.0001:
		_wrong = not _wrong
		_wrong_for = 0.0


func _offer_changed(w) -> bool:
	return w.harpoon_anchor != _holds() or _takes_line != _takes()


# The ball goes through the open mouth and takes the horn with it.
func _tear(w, v: Vector3) -> void:
	var posture: PumpPosture = w.posture_model()
	posture.passing = true
	w.fleet.combat.strike(w, "ram", v.length() * w.fleet.ctx.player.heft(), w.family_point())
	posture.passing = false


func _tip(rise: float) -> void:
	swing.rise = rise
	booms.tip = smoothstep(0.0, 1.0, rise)


func _jam(w, dt: float) -> void:
	if _knock > 0.0:
		_knock += dt
		if _knock < (KNOCK_EVERY if swing.jammed else KNOCK):
			return
		_knock = 0.0
	if swing.jammed:
		_knock = dt
		_cue(w, "jam")


# A blow against the skirt winds nothing. It says so, and the nearest cap shakes: that is where a ram counts.
func _touch_skirt(w, offset: Vector2, v: Vector3) -> void:
	var touching := offset.length() < SKIRT + Tuning.RADIUS + 0.15
	if touching and not _at_skirt and _inward >= THUD_SPEED:
		_cue(w, "thud")
	_at_skirt = touching
	_inward = -offset.normalized().dot(Vector2(v.x, v.z))


# The line turns the booms. The horn on the ball's way out comes to meet it and is passed.
func _wind(w, dt: float, rel: Vector3, v: Vector3, attached: bool) -> void:
	var out := Vector2(rel.x, rel.z)
	var spin := out.normalized().cross(Vector2(v.x, v.z))
	if not attached or not swing.taut or absf(spin) < TURN_SPEED or not swing.winds(spin):
		_turning = _turning and attached
	elif not _turning or signf(-spin) != booms.side:
		_turning = true
		_wound_from = minf(swing.lift, 0.9)
		booms.engage(rel, v)
	if _turning:
		booms.turn(dt, rel, v, inverse_lerp(_wound_from, 1.0, swing.lift))
		var on_line := swing.ready() and absf(booms.ahead()) <= Booms.ON_LINE
		if on_line and not _on_line:
			_log(w, "on_line")
		_on_line = on_line


func _water(w, dt: float, ball: Vector3, v: Vector3) -> void:
	var before := pressure.warning
	var spray := pressure.spray
	# Whoever still hangs on the wrong way round, and looks for the right one, gets the mark of the first round: it lies
	# where the ball is and not where it is going.
	var rel := ball - pressure.origin
	var circling := swing.hooked and swing.winds(Vector2(rel.x, rel.z).cross(Vector2(v.x, v.z)))
	pressure.shows = _shows.bind(w)
	pressure.caps.assign(range(booms.COUNT).filter(_draws).map(foot))
	if pressure.step_strike(dt, 1 if swing.jammed else swing.phase, ball, v, swing.hooked, _in_view(w, ball), circling,
			swing.ready()):
		_hurt(w, "burst", Vector3.ZERO)
	if before == 0.0 and pressure.warning > 0.0:
		pressure.strike = w.terrain.drop_point(pressure.strike.x, pressure.strike.z, 0.0)
		_cue(w, "warn")
	if spray <= 0.0 and pressure.spray > 0.0:
		_cue(w, "burst")
	_valve_s = _valve_s + dt if valve_turns() else 0.0
	var warning: bool = pressure.surge != null and pressure.surge.elapsed == 0.0
	var wash := pressure.step_surge(dt, ball, v)
	if warning:
		if swing.return_left < Swing.CREST:
			swing.catch_crest()
		# The burst above may have ended the run on this tick, and then nothing rises any more.
		if float(w.fleet.ctx.run.hp) > 0.0:
			_cue(w, "rise")
	match wash:
		Pressure.Wash.LOW:
			var out := ball - pressure.origin
			out.y = 0.0
			_hurt(w, "flood", out.normalized())
		Pressure.Wash.HIGH:
			swing.catch_crest()
			_cue(w, "ride")
			if w.fleet != null:
				w.fleet.discover("flood_ride", ball)
		Pressure.Wash.CLEAR:
			pass


# A torn cap is no goal any more and draws no mark.
func _draws(i: int) -> bool:
	return booms.standing[i]


func foot(i: int) -> Vector3:
	return pressure.origin + booms.horn_point(i).slide(Vector3.UP)


# The relief valve beside the pump's neck turns while the three marks come, but not while he lies open.
func valve_turns() -> bool:
	return pressure.calls(1 if swing.jammed else swing.phase) and _view != null


# The turning valve and how long it has turned, or an empty dictionary.
func hanging() -> Dictionary:
	if _valve_s <= 0.0 or _view == null:
		return {}
	var valve: ReliefValve = _view.valve
	return {"at": valve.at(), "age": _valve_s}


# A shot at the turning valve ends the three, and the quiet after them is longer.
func _shot(weapon: String, from: Vector3, to: Vector3, w: Variant) -> void:
	if not is_instance_valid(w) or not valve_turns():
		return
	var boss: Object = w
	var health: float = boss.get("hp")
	var valve: ReliefValve = _view.valve
	if health <= 0.0 or not valve.struck(from, to, weapon):
		return
	valve_shuts += 1
	pressure.call_off()
	var picture: Object = _view
	picture.call("shut_valve")
	var crew: Object = boss.get("fleet")
	var events: GameEvents = crew.call("events")
	events.world_fact.emit(VALVE_SHUTS, valve.at())
	_log(boss, "valve")


# Whether a place on the floor is in the picture. Whoever backs away from the pump looks at the pump: the way ahead of that
# ball lies behind the lens.
func _shows(place: Vector3, w: Enemy) -> bool:
	var view: Camera3D = w.get_viewport().get_camera_3d()
	var ground: RefCounted = w.terrain
	var mark: Vector3 = ground.call(&"drop_point", place.x, place.z, 0.5)
	return view == null or (view.is_position_in_frustum(mark) and _in_view(w, mark))


# Whether the player sees the ball: nothing solid between, and no leaf of the gate on the move in the picture.
# This asks the camera that draws the picture. The steadier sight line slides in front of whatever hides the ball.
func _in_view(w, at: Vector3) -> bool:
	var view: Camera3D = w.get_viewport().get_camera_3d()
	if view == null:
		return true
	if gate != null and gate.crosses(view):
		return false
	var ray := PhysicsRayQueryParameters3D.create(view.global_position, at,
			ChaseCamera.WORLD_BIT | ChaseCamera.CAMERA_BODY_BIT)
	return w.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


static func strike_push(kind: String, dir: Vector3) -> Vector3:
	match kind:
		"burst":
			return Vector3.UP * 7.0
		"flood":
			return dir * 8.0 + Vector3.UP * 4.0
	return dir * 9.0 + Vector3.UP * 3.0


# His own signs, for the recorder of the runs: what is announced just now, and whether it would fall on this ball.
func telegraphs(_w: Variant, ball: Vector3) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if pressure.warning > 0.0:
		out.append({"id": hash(pressure.strike), "covers": pressure.bursts_on(ball)})
	if pressure.rises():
		out.append({"id": hash("flood"), "covers": pressure.wets(ball)})
	if swing.parting() > 0.0:
		out.append({"id": hash("vent"), "covers": true})
	return out


func _hurt(w, kind: String, dir: Vector3) -> void:
	_source = kind
	w.deal_big_hit(strike_push(kind, dir))
	_source = ""


func on_stagger(w, opened: bool) -> void:
	if opened:
		_cue(w, "open")
		if _trace:
			print("OPEN %.3f %d %.3f" % [clock, swing.phase, w.stagger_left()])
	else:
		swing.lift = 0.45


func on_chunk_lost(w, left: int) -> void:
	if w.posture_model().passing:
		_cue(w, "pass")
	if left == 0 and _trace:
		var tick: SceneTreeTimer = w.get_tree().create_timer(0.12, false, true)
		tick.timeout.connect(_exit_speed.bind(w.fleet.ctx.player), CONNECT_ONE_SHOT)
	_cue(w, "win" if left == 0 else "chunk")
	var wreck: Wreck = null
	if left == 0:
		_skirt.queue_free()
		wreck = _wreck(w)
	_turning = false
	var activities = w.fleet.ctx.root.world.activities
	activities.drop_next_span()
	if _view != null:
		_view.break_span(swing.phase, w.world_root, booms.live, wreck)
	if left == 0 and gate != null:
		gate.tear()
		if _view != null:
			# The torn gate goes when the wreck goes.
			_view.tear_gate(gate)
	booms.lose()
	if left > 0:
		swing.advance()
		_offer(w)
		pressure.change(activities.pump_loop(pressure.origin) if swing.phase == 3 else null)


# The pump comes down and stays while the player rides out, solid where it lies.
func _wreck(w) -> Wreck:
	var pilot = w.fleet.ctx.player
	var wreck := Wreck.new()
	wreck.name = "FlumeWreck"
	w.world_root.add_child(wreck)
	wreck.global_position = pressure.origin
	wreck.plan(pilot.shown_position() - pressure.origin, pilot.planar_velocity(), func(at: Vector3) -> float:
		return w.terrain.height(pressure.origin.x + at.x, pressure.origin.z + at.z) - pressure.origin.y)
	wreck.stand(pilot, w.fleet.events(), w.fleet.ctx.destructibles)
	return wreck


static func _exit_speed(pilot) -> void:
	if is_instance_valid(pilot) and pilot.is_inside_tree():
		print("EXIT_SPEED %.2f" % pilot.planar_velocity().length())


func on_exit(w) -> void:
	if is_instance_valid(gate) and (_view == null or gate.get_parent() != _view):
		gate.queue_free()
	if clock > 0.0 and is_instance_valid(w.fleet):
		_hold_helpers(w, false)
		w.fleet.ctx.root.world.director.keep_out(UNWANTED, false)
		var events = w.fleet.events()
		events.line_state_changed.disconnect(_line_state.bind(w))
		var bus: GameEvents = events
		bus.shot_fired.disconnect(_shot.bind(w))
		bus.player_died.disconnect(_cue.bind(w, "silence"))
		if _trace:
			events.player_hit.disconnect(_record_hit.bind(w))


func _gate_cue(at: Vector3, event: String) -> void:
	if is_instance_valid(_view):
		_view.gate_cue(event, at)


func _cue(w, event: String) -> void:
	_log(w, event)
	if _trace and event in ["ride", "ram", "release", "early", "vent", "chunk", "pass"]:
		_after.append({"event": "after_" + event, "at": clock + 0.12})
	if _view != null:
		_view.cue(event, self)


func _record_hit(amount: float, source: String, w) -> void:
	var event := "hit_%s_%.2f" % [_source if _source else source.replace(" ", "-"), amount]
	_log(w, event)
	_after.append({"event": "after_" + event, "at": clock + 0.12})


func _log(w, event: String) -> void:
	if not _trace:
		return
	var ball: Vector3 = w.fleet.ctx.player.shown_position()
	var v: Vector3 = w.fleet.ctx.player.body().linear_velocity
	var run = w.fleet.ctx.run
	print("PUMP %d %.3f %d %s %.2f %.2f %.2f %.2f %.2f %.2f %.2f %.2f %d %.3f %.2f" % [
		Engine.get_process_frames(), clock, swing.phase, event, run.hp, Vector2(v.x, v.z).length(),
		ball.x, ball.y, ball.z, v.x, v.y, v.z, int(swing.taut), swing.heat, run.max_hp])


static func _is_flume(warden) -> bool:
	return warden.spec.get("park_landmark", false) and warden.family == "reactor" and warden.mounting == "flume"


func plate_reading(warden) -> Dictionary:
	if _is_flume(warden):
		return {"mount": "flume"}
	return {}


# The mark is on the wheel while there is something to hook, on the mouth once its cap opens, and nowhere else.
func plate_targets(warden) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _is_flume(warden):
		if warden.staggered() or swing.ready():
			out.append({"at": core_point(), "what": "core"})
		elif warden.harpoon_anchor and not _line_on(warden) and _ring_waits <= 0.0:
			out.append({"at": warden.global_position, "what": "latch"})
	return out


# See Warden.held_pull(). Every round goes another way than the one before, so the words stay with all three: the second
# swing turns round, and in the last one the wheel comes down. In each the player's own release opens the cap.
func held_pull(w) -> Dictionary:
	var there: bool = swing.hooked or (w.hp > 0.0 and not w.staggered())
	var dark: bool = there and (_wrong if swing.hooked else not w.harpoon_anchor)
	return {"on": swing.hooked, "there": there, "share": swing.pull_share(), "let_go": swing.counts(),
			"times": pulls_done, "asks": true, "dark": dark, "comes_back": dark and swing.comes_down(), "turn": _way_back(w.fleet.ctx.player) if swing.hooked and _wrong else Vector3.ZERO,
			"round": _way_round(w.fleet.ctx.player) if swing.hooked else Vector3.ZERO}


# The way the line lets the ball go: round the pump as it winds, or as the ball goes while both ways wind.
func _way_round(pilot: PlayerBall) -> Vector3:
	if swing.turn != 0.0:
		return _way_back(pilot)
	var out: Vector3 = (pilot.shown_position() - pressure.origin).slide(Vector3.UP).normalized()
	var across: Vector3 = pilot.planar_velocity().slide(out)
	return (across.normalized() - out * TURNS_IN).normalized() if across.length() > TURN_SPEED else Vector3.ZERO


# From where the ball is, the right way round the pump. The line lets it turn only inwards, so the way leans in.
func _way_back(pilot: PlayerBall) -> Vector3:
	var out: Vector3 = ((pilot.shown_position() - pressure.origin) * Vector3(1.0, 0.0, 1.0)).normalized()
	return (Vector3(-out.z, 0.0, out.x) * swing.turn - out * TURNS_IN).normalized()


# The wheel, or the mouth while it stands open: wherever plate_targets() has its mark and a line would hold.
func marks_hook(w) -> bool:
	return _takes_line and w.hp > 0.0 and not _line_on(w)


func _line_on(warden) -> bool:
	var target = warden.target
	var kit = target.get("kit") if target != null else null
	return kit != null and kit.hooked and kit.on_body and kit.anchor_body == warden
