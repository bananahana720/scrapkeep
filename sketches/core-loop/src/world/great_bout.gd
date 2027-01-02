extends Node3D
# A stone ball as big as a house, loose in a bowl. It cannot stop and it aims at nobody: it goes where the ground lets it.
#   GROOVE  it rolls its worn ring. Every push moves it further off, and past the edge the ring lets it go.
#   FREE    it rolls down, over the middle and up the other wall. Pushed at a shut mouth in the wall, it breaks it open.
#   HOT     it has taken fire and is quicker. Pushed through water, its own steam throws it up.
#   THROWN  it hangs in the air, and comes down at the foot of the way out.
# There is no health anywhere. Where it rolls says how far it is.
#
# It moves in steps of its own, the same ones at 60, 90 and 120 ticks a second.

const GreatBall := preload("res://src/world/great_ball.gd")
const GreatBody := GreatBall.GreatBody
const BallGlow := preload("res://src/movement/ball_glow.gd")
const Tuning := preload("res://src/movement/tuning.gd")

signal knocked(kind: String, at: Vector3)
# The ball was in its way and `lands` let the blow count. Whoever owns the ball applies the throw.
signal struck(velocity: Vector3)
# `velocity` is what the pusher goes on with, as fast as they came.
signal pushed(strength: float, on_beat: bool, steamed: bool, velocity: Vector3)
# It ran into the posts of a way.
signal barred(at: Vector3)
signal opened(mouth: int, at: Vector3)
signal kindled(at: Vector3)
signal thrown(at: Vector3)
signal landed(at: Vector3)
# A phase is over, 1 to 3, and one of its bands goes.
signal band_burst(phase: int, at: Vector3)

enum { GROOVE, FREE, HOT, THROWN, DONE }

const RADIUS := GreatBall.RADIUS
const STEP_S := 1.0 / 360.0
# A ball that rolls gives five sevenths of the slope to its way.
const ROLLS := 5.0 / 7.0
const SLOPE_M := 3.0

# Slow enough to catch from inside the ring at an ordinary roll.
const RING_SPEED := 18.0
# Off its ring by this much, and the ring no longer holds it. A push moves it up to PUSH_OFF, and it works its way
# back slowly.
const RING_EDGE := 14.0
const PUSH_OFF := 8.5
const OFF_SPEED := 9.0
const OFF_BACK := 0.12

# Loose, it keeps this speed at the bottom of the bowl, too little to reach a mouth by itself. Slower it gathers,
# faster it loses it. A player who only rolls has to get out of its way in time, and a run catches it up.
const FREE_SPEED := 19.0
const HOT_SPEED := 26.0
const GATHER := 7.0
# What a push gave it lasts this long. Then it falls back fast, so that whoever pushed can catch it up again.
const PUSHED_S := 3.5
const LOSE := 2.0
const LOSE_AFTER := 9.0
# Only the slope takes it below this, or it would lie down on a wall.
const LOSE_TO := 9.0
const MOST := 46.0
# Loose, it goes where it is pushed: how much of its way a light and a full push turn, and how fast it then is.
const PUSH_TURN := Vector2(0.45, 1.0)
const PUSH_SPEED := Vector2(20.0, 40.0)
# A push that points this near to where the ball belongs next goes there, and one up to twice as far off goes nearer:
# the gullies lead. A push from LED_FROM on is led all the way. On the beat an ordinary roll is enough for that, off the
# beat it takes a run. It then turns this fast, in
# radians a second, never gets slower than LED_LEAST and is let go after LED_S at the latest.
const LEAD := deg_to_rad(35.0)
const LED_FROM := 0.6
const LED_TURN := 0.9
const LED_LEAST := 22.0
const LED_S := 12.0

# A push counts from this speed, and in full from PUSH_FULL. Slower is a tap and does nothing.
const PUSH_FROM := 3.0
const PUSH_FULL := 36.0
const PUSH_LEAST := 0.2
# Rolling along beside it and leaning over is a push too: this much of the whole speed counts.
const PUSH_ALONG := 0.4
const REACH_M := 0.9
# Whoever meets it further round to the front than this is in its way and pushes nothing.
const AHEAD_MOST := 0.6
const REST_S := 0.7
const RUN_KEPT_S := 0.35
# It weighs least while it comes over its flat side.
const BEAT_S := 0.5
const BEAT_MORE := 1.6
const STEAM_MORE := 1.6

# Two posts stand in each way in or out, too near each other for it. This wide the way counts as theirs, and this much of
# its run comes back.
const GATE_M := 34.0
const GATE_BACK := 0.6
const MOUTH_M := 18.0
const MOUTH_BACK := 24.0
const FLIGHT_S := 3.4
const FLIGHT_UP := 30.0
# Its wake looks this far back along the way it came.
const TRAIL_M := 60.0
# Pushed aside it comes round this fast at most, in radians a second. All at once, its skin would fling whoever touches it.
const COME_ROUND := 4.0

var state := GROOVE
# The same for everything that rolls here. Whoever sets this up gives the ball's own.
var gravity: float = Tuning.new().f("gravity")
# Asked before it throws anybody. A blow that does not count throws nobody.
var lands := func() -> bool: return true
var at := Vector3.ZERO
var speed := Vector3.ZERO
var gone := 0.0
# How far off its ring, out is plus.
var off := 0.0
var hot := false
var shut: Array[bool] = []
var ball
var glow: BallGlow
var _plan := {}
var _ground: Callable
var _body: GreatBody
var _owed := 0.0
var _turn := 0.0
var _facing := Vector3.ZERO
var _off_to := 0.0
var _rest := 0.0
var _mouth_rest := 0.0
var _pushed := 0.0
# Where a good push sends it, flat round this node, or INF.
var _led_to := Vector3.INF
var _led_for := 0.0
var _beat := 0.0
var _short_in := -1.0
var _air := 0.0
var _from := Vector3.ZERO
var _run := Vector3.ZERO
var _run_age := 0.0
var _trail: Array[Vector3] = []


# `plan`: "ring" its radius in metres round this node, "start_deg" where on it, "mouths" [[x, z]..], "fire" and "water"
# [x, z, radius], "gates" [[x, z]..] between the posts of each way, "foot" [x, z] of the way out, "open" the mouths open from the start. `ground` gives the height at (x, z).
func setup(ball_ref, plan: Dictionary, ground: Callable) -> void:
	ball = ball_ref
	_plan = plan
	_ground = ground
	_body = GreatBody.new()
	add_child(_body)
	add_to_group("world_telegraphs")
	begin(GROOVE)


# The start of a phase, for a fight that begins and for one that is tried again.
func begin(phase: int) -> void:
	state = phase
	off = 0.0
	_off_to = 0.0
	_turn = deg_to_rad(_plan.get("start_deg", 0.0))
	_rest = 0.0
	_mouth_rest = 0.0
	_pushed = 0.0
	_led_to = Vector3.INF
	_beat = 0.0
	_short_in = -1.0
	_owed = 0.0
	_run = Vector3.ZERO
	_trail.clear()
	hot = false
	shut.clear()
	for i in _plan.mouths.size():
		shut.append(phase < HOT and i not in _plan.get("open", []))
	_on_ring()
	_facing = way()
	_place()


func body() -> GreatBody:
	return _body


func centre() -> Vector3:
	return to_local(_body.global_position)


func way() -> Vector3:
	return speed.normalized()


# How near this phase is to its end, 0 to 1. For the music and the light, never for a gauge.
func share() -> float:
	match state:
		GROOVE:
			return clampf(absf(off) / RING_EDGE, 0.0, 1.0)
		FREE:
			return 1.0 - float(shut.count(true)) / maxf(1.0, shut.size())
		HOT:
			return 0.5 if hot else 0.0
	return 1.0


# Where it belongs next, flat round this node: the mouths still shut, then the fire, then the water.
func goals() -> Array[Vector3]:
	var out: Array[Vector3] = []
	if state == FREE:
		for i in shut.size():
			if shut[i]:
				out.append(Vector3(_plan.mouths[i][0], 0.0, _plan.mouths[i][1]))
	elif state == HOT:
		var place: Array = _plan.water if hot else _plan.fire
		out.append(Vector3(place[0], 0.0, place[1]))
	return out


# Where it will be at `count` even steps up to `seconds` from now, if nobody pushes it, and where a shut mouth or the posts
# of a way will send it back. Empty while it does not roll here.
func soon(seconds: float, count: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not visible or state == THROWN or state == DONE:
		return out
	var part := seconds / count
	var there := at
	var on := speed
	var mouths := state == FREE and _mouth_rest <= 0.0
	for i in count:
		if state == GROOVE:
			var ring := float(_plan.ring) + off
			var turn := _turn + RING_SPEED / ring * part * (i + 1.0)
			var way_out := Vector3(sin(turn), 0.0, cos(turn))
			there = _on_ground(way_out * ring)
			on = Vector3.UP.cross(way_out) * RING_SPEED
		else:
			on = _off_gates(there, on - _falls(there) * part)
			there = _on_ground(there + on * part)
			var mouth := _shut_mouth(there) if mouths else -1
			if mouth >= 0:
				on = _out_of_mouth(mouth)
				mouths = false
		out.append({"at": there, "way": on.normalized(), "speed": on.length()})
	return out


# The same warning as a stone on its round gives.
func telegraphs(spot: Vector3) -> Array:
	return GreatBall.warns(self, to_local(spot), soon(GreatBall.SHADOW_S, GreatBall.SHADOW_PATCHES))


func _physics_process(delta: float) -> void:
	step(delta)


func step(delta: float) -> void:
	if state == DONE:
		return
	_owed += delta
	while _owed > STEP_S * 0.5:
		_owed -= STEP_S
		_move()
		if state == DONE:
			_place()
			return
	_face(delta)
	_place()
	_step_ball(delta)
	_body.step_line(ball)


func _move() -> void:
	var before := gone
	match state:
		GROOVE:
			_roll_ring()
		FREE, HOT:
			_roll_free()
		THROWN:
			_fly()
			return
	gone += speed.length() * STEP_S
	_beat = maxf(0.0, _beat - STEP_S)
	_mouth_rest = maxf(0.0, _mouth_rest - STEP_S)
	_pushed = maxf(0.0, _pushed - STEP_S)
	if _trail.is_empty() or _trail[-1].distance_to(at) > 2.0:
		_trail.append(at)
		if _trail.size() > int(TRAIL_M / 2.0):
			_trail.pop_front()
	if floorf(gone / GreatBall.TURN_M) > floorf(before / GreatBall.TURN_M):
		_beat = BEAT_S
		_short_in = maxf(GreatBall.KNOCK_GAP_S, GreatBall.FLAT_HALF * RADIUS / maxf(speed.length(), 1.0))
		knocked.emit("long", centre())
	if _short_in > 0.0:
		_short_in -= STEP_S
		if _short_in <= 0.0:
			knocked.emit("short", centre())


func _on_ring() -> void:
	var out := Vector3(sin(_turn), 0.0, cos(_turn))
	at = _on_ground(out * (float(_plan.ring) + off))
	speed = Vector3.UP.cross(out) * RING_SPEED


func _roll_ring() -> void:
	_off_to = move_toward(_off_to, 0.0, OFF_BACK * STEP_S)
	off = move_toward(off, _off_to, OFF_SPEED * STEP_S)
	_turn += RING_SPEED / (float(_plan.ring) + off) * STEP_S
	_on_ring()
	if absf(off) < RING_EDGE:
		return
	speed += Vector3(at.x, 0.0, at.z).normalized() * signf(off) * OFF_SPEED
	_end(1, FREE)


func _roll_free() -> void:
	speed -= _falls(at) * STEP_S
	var full := HOT_SPEED if hot else FREE_SPEED
	var want := sqrt(maxf(0.0, full * full - 2.0 * gravity * ROLLS * (at.y - _height(0.0, float(_plan.ring)))))
	var now := speed.length()
	if now > 0.01:
		if now < want:
			speed *= move_toward(now, want, GATHER * STEP_S) / now
		elif now > LOSE_TO:
			speed *= move_toward(now, maxf(want, LOSE_TO), (LOSE if _pushed > 0.0 else LOSE_AFTER) * STEP_S) / now
	_follow_lead()
	speed = speed.limit_length(MOST)
	_at_gates()
	at = _on_ground(at + speed * STEP_S)
	if state == FREE:
		_at_mouths()
	elif not hot and _in_round(_plan.fire):
		hot = true
		kindled.emit(at)
	elif hot and _in_round(_plan.water):
		state = THROWN
		hot = false
		_air = 0.0
		_from = at
		thrown.emit(at)


# What the slope at `p` takes from its speed in a second.
func _falls(p: Vector3) -> Vector3:
	var slope := Vector3(_height(p.x + SLOPE_M, p.z) - _height(p.x - SLOPE_M, p.z), 0.0, _height(p.x, p.z + SLOPE_M) - _height(p.x, p.z - SLOPE_M)) / (2.0 * SLOPE_M)
	return slope * gravity * ROLLS / (1.0 + slope.length_squared())


func _follow_lead() -> void:
	_led_for -= STEP_S
	if _led_for <= 0.0 or _led_to not in goals():
		_led_to = Vector3.INF
		return
	_pushed = PUSHED_S
	var to := (_led_to - Vector3(at.x, 0.0, at.z)).normalized()
	var turn := way().signed_angle_to(to, Vector3.UP)
	speed = way().rotated(Vector3.UP, clampf(turn, -LED_TURN * STEP_S, LED_TURN * STEP_S)) * maxf(speed.length(), LED_LEAST)


func _in_round(place: Array) -> bool:
	return Vector2(at.x - place[0], at.z - place[1]).length() < place[2]


func _at_gates() -> void:
	var was := speed
	speed = _off_gates(at, speed)
	if (was - speed).length() > 3.0 * (1.0 + GATE_BACK):
		barred.emit(at)


# What is left of a way `on` at `there` once the posts of every way have sent it back.
func _off_gates(there: Vector3, on: Vector3) -> Vector3:
	for gate: Array in _plan.get("gates", []):
		var way_out := Vector3(gate[0], 0.0, gate[1])
		var far := way_out.length()
		way_out /= far
		var into := on.dot(way_out)
		if into > 0.0 and there.dot(way_out) >= far - RADIUS and absf(there.dot(way_out.cross(Vector3.UP))) <= GATE_M:
			on -= way_out * into * (1.0 + GATE_BACK)
	return on


func _at_mouths() -> void:
	var i := _shut_mouth(at) if _mouth_rest <= 0.0 else -1
	if i < 0:
		return
	shut[i] = false
	_mouth_rest = 1.0
	speed = _out_of_mouth(i)
	opened.emit(i, at)
	if true not in shut:
		_end(2, HOT)


# The shut mouth it has run into at `there`, or -1.
func _shut_mouth(there: Vector3) -> int:
	for i in shut.size():
		if shut[i] and Vector2(there.x - float(_plan.mouths[i][0]), there.z - float(_plan.mouths[i][1])).length() <= MOUTH_M:
			return i
	return -1


# It comes back down into the bowl as if it had thrown itself.
func _out_of_mouth(i: int) -> Vector3:
	return -Vector3(_plan.mouths[i][0], 0.0, _plan.mouths[i][1]).normalized() * MOUTH_BACK


func _fly() -> void:
	_air += STEP_S
	var t := minf(1.0, _air / FLIGHT_S)
	var foot := _on_ground(Vector3(_plan.foot[0], 0.0, _plan.foot[1]))
	var before := at
	at = _from.lerp(foot, t) + Vector3.UP * FLIGHT_UP * 4.0 * t * (1.0 - t)
	speed = (at - before) / STEP_S
	if t < 1.0:
		return
	speed = Vector3.ZERO
	state = DONE
	landed.emit(at)
	band_burst.emit(3, at)


func _end(phase: int, next: int) -> void:
	state = next
	band_burst.emit(phase, at)


func _height(x: float, z: float) -> float:
	return _ground.call(x, z)


func _on_ground(p: Vector3) -> Vector3:
	return Vector3(p.x, _height(p.x, p.z), p.z)


func _face(delta: float) -> void:
	var flat := Vector3(speed.x, 0.0, speed.z)
	if flat.length() > 0.5:
		_facing = _facing.rotated(Vector3.UP, clampf(_facing.signed_angle_to(flat, Vector3.UP), -COME_ROUND * delta, COME_ROUND * delta)).normalized()


func _place() -> void:
	var turn := GreatBall.turned(gone)
	var flat := Vector3(speed.x, 0.0, speed.z)
	var up := Vector3(_height(at.x - SLOPE_M, at.z) - _height(at.x + SLOPE_M, at.z), 2.0 * SLOPE_M, _height(at.x, at.z - SLOPE_M) - _height(at.x, at.z + SLOPE_M)).normalized()
	var lift := (Vector3.UP if state == THROWN else up) * GreatBall.height(turn)
	_body.carry(to_global(at + lift), global_basis * _facing, flat.length(), turn)


func _step_ball(delta: float) -> void:
	_rest = maxf(0.0, _rest - delta)
	var here: Vector3 = to_local(ball.ball_position())
	var velocity: Vector3 = global_basis.inverse() * ball.state.velocity
	# The stone stops whoever runs into it, so a push is as strong as the best run just before.
	_run_age += delta
	if velocity.length() >= _run.length() or _run_age > RUN_KEPT_S:
		_run = velocity
		_run_age = 0.0
	if state == THROWN:
		return
	var out := here - centre()
	var into := out.normalized()
	var run := maxf(0.0, -_run.dot(into))
	var closing := maxf(0.0, (speed - velocity).dot(into))
	if out.length() < RADIUS + Tuning.RADIUS + REACH_M + closing * GreatBall.THROW_AHEAD_S and _rest <= 0.0 and not _body.holds(ball):
		if run >= PUSH_FROM and into.dot(way()) < AHEAD_MOST:
			_rest = REST_S
			_push(into, run)
			return
		if speed.dot(into) > GreatBall.THROW_FROM and lands.call():
			_rest = REST_S
			struck.emit(global_basis * (velocity + GreatBall.throw_push(way(), speed.length(), out, velocity)))
			return
	_wake(here, velocity)


func _push(into: Vector3, run: float) -> void:
	var on_beat := _beat > 0.0
	var steamed := glow != null and glow.hot()
	var strength := clampf((run + _run.length() * PUSH_ALONG) / PUSH_FULL, PUSH_LEAST, 1.0) * (BEAT_MORE if on_beat else 1.0) * (STEAM_MORE if steamed else 1.0)
	strength = minf(strength, 1.6)
	var to := -Vector3(into.x, 0.0, into.z).normalized()
	if state == GROOVE:
		var outward := Vector3(at.x, 0.0, at.z).normalized().dot(to)
		# From whichever side, every push leaves the ring looser: it swings over further than it was.
		_off_to = signf(outward) * minf(absf(_off_to) + maxf(absf(outward), 0.35) * PUSH_OFF * strength, RING_EDGE + 1.0)
	else:
		var share := minf(strength, 1.0)
		var fast := maxf(speed.length(), lerpf(PUSH_SPEED.x, PUSH_SPEED.y, share))
		var on := way().lerp(to, lerpf(PUSH_TURN.x, PUSH_TURN.y, share))
		_pushed = PUSHED_S
		_led_to = Vector3.INF
		speed = _led((on if on.length() > 0.05 else to).normalized(), share >= LED_FROM) * fast
	if steamed:
		glow.reset()
	# Off the stone like off a wall, no slower than they came.
	var back := _run - 2.0 * _run.dot(into) * into
	back.y = maxf(back.y, 5.0)
	back = back.normalized() * maxf(_run.length(), 12.0)
	_run = Vector3.ZERO
	pushed.emit(strength, on_beat, steamed, global_basis * back)


func _led(on: Vector3, all_the_way: bool) -> Vector3:
	var flat := Vector3(on.x, 0.0, on.z).normalized()
	var turn := INF
	var best := Vector3.INF
	for goal: Vector3 in goals():
		var off_by := flat.signed_angle_to(goal - Vector3(at.x, 0.0, at.z), Vector3.UP)
		if absf(off_by) < absf(turn):
			turn = off_by
			best = goal
	if absf(turn) >= LEAD * 2.0:
		return on
	if all_the_way:
		_led_to = best
		_led_for = LED_S
	return on.rotated(Vector3.UP, turn if absf(turn) <= LEAD else signf(turn) * (LEAD * 2.0 - absf(turn)))


func _wake(here: Vector3, velocity: Vector3) -> void:
	if _trail.is_empty():
		return
	var near := 0
	for i in _trail.size():
		if _trail[i].distance_squared_to(here) < _trail[near].distance_squared_to(here):
			near = i
	var behind := maxf(-(here - centre()).dot(way()), (_trail.size() - 1 - near) * 2.0)
	var along := way() if near >= _trail.size() - 1 else _trail[near].direction_to(_trail[near + 1])
	var pull := GreatBall.wake(along, speed.length(), velocity, behind, here - _trail[near])
	if pull.is_finite():
		ball.add_external_accel(global_basis * pull)
