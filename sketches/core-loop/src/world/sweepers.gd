extends Node3D
# Three who push a round brush along the groove of the great ball and sweep everything off it, the player's ball too. They
# never look round. From the front the brush throws the ball off sideways, from behind it goes up over their heads and
# comes down on the brush, which carries it. Nothing here is solid and nothing takes speed: every push stands at right
# angles to the way the ball rolls, or along it. Rows: crew_defs.gd. When they step off: groove_walk.gd.

const CrewDefs := preload("res://src/world/crew_defs.gd")
const GrooveWalk := preload("res://src/world/groove_walk.gd")
const BallSense := preload("res://src/combat/ball_sense.gd")
const Tuning := preload("res://src/movement/tuning.gd")

# All of them at the same moment, on the tick they leave the groove, and when they stand on its rim.
signal stepped_off
signal stood
signal stepped_back
signal swept(side: int, closing: float)
signal bounced(who: int, closing: float)
signal broke(who: int, velocity: Vector3)
signal tossed

var walk := GrooveWalk.new()
var row := {}
var ball
var clock := 0.0
# The ground's height at x, z.
var ground: Callable
var standing: Array[bool] = []
# Which way the brush turns, and so where a ball goes that meets it in the middle.
var spin := 1
# 0 to 1: how close it is to sweeping the ball, and to which side of theirs it will go.
var warning := 0.0
var warning_side := 0
var riding := false
var _pushes: Array[Dictionary] = []
var _rest := 0.0
var _skirt_rest := 0.0


func setup(ball_ref, path, defs: Dictionary, height: Callable, from: float, to: float, seed_value: int) -> void:
	ball = ball_ref
	row = defs
	ground = height
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	walk.setup(path, defs.walk, from, to, rng.randf_range(from, to), 1 if rng.randf() < 0.5 else -1, 1 if rng.randf() < 0.5 else -1)
	spin = 1 if rng.randf() < 0.5 else -1
	reset()


func reset() -> void:
	standing.clear()
	for spot in row.spots:
		standing.append(true)
	_pushes.clear()
	_rest = 0.0
	_skirt_rest = 0.0
	riding = false
	warning = 0.0


# How far the brush is tipped up, 0 flat on the ground.
func upright() -> float:
	return walk.out


func brush_at() -> Vector3:
	return _on_ground(walk.spot(0.0, row.brush.ahead))


func body_at(i: int) -> Vector3:
	return _on_ground(walk.spot(row.spots[i], 0.0))


func _on_ground(at: Vector3) -> Vector3:
	return Vector3(at.x, float(ground.call(at.x, at.z)) + walk.hop(), at.z)


# `at` is the clock of the heavy thing, so both keep the same time.
func step(delta: float, at: float) -> void:
	clock = at
	var before := walk.state
	var was_out := walk.out
	walk.step(delta, clock)
	if walk.state != before:
		if walk.state == GrooveWalk.OFF:
			stepped_off.emit()
			_toss()
		elif walk.state == GrooveWalk.BACK:
			stepped_back.emit()
			# A new one is there for everyone who broke.
			for i in standing.size():
				standing[i] = true
	if walk.out >= 1.0 and was_out < 1.0:
		stood.emit()
	_rest = maxf(0.0, _rest - delta)
	_skirt_rest = maxf(0.0, _skirt_rest - delta)
	var here := to_local(ball.ball_position())
	var velocity: Vector3 = global_basis.inverse() * ball.state.velocity
	_warn(here, velocity)
	_meet_skirts(here, velocity)
	_meet_brush(here, velocity)
	_ride(here, velocity)
	_pay_out(delta)


# --- the brush ---

func _low(here: Vector3, tall: float) -> bool:
	return here.y - Tuning.RADIUS - float(ground.call(here.x, here.z)) < tall


func _warn(here: Vector3, velocity: Vector3) -> void:
	warning = 0.0
	if not walk.on_the_groove() or riding:
		return
	var brush := brush_at()
	var coming := BallSense.sense(here, velocity - walk.velocity(), 0.0, brush, row.brush.radius)
	if not coming.hits() or coming.touch > row.warn_s or (here - brush).dot(walk.heading()) < 0.0:
		return
	warning = 1.0 - coming.touch / float(row.warn_s)
	warning_side = _side_of(here - brush)


# 1 to their right, -1 to their left. Dead ahead the brush's own turning decides.
func _side_of(off: Vector3) -> int:
	var beside := off.dot(walk.heading().cross(Vector3.UP))
	return spin if absf(beside) < 0.5 else int(signf(beside))


func _meet_brush(here: Vector3, velocity: Vector3) -> void:
	if _rest > 0.0 or riding or not walk.on_the_groove() or not _low(here, row.brush.tall):
		return
	var off := _flat(here - brush_at())
	var closing := -(velocity - walk.velocity()).dot(off.normalized())
	if off.dot(walk.heading()) < 0.0 or closing <= 0.0 or off.length() > row.brush.radius + Tuning.RADIUS + closing * row.shove.early_s:
		return
	var side := _side_of(off)
	var out := walk.heading().cross(Vector3.UP) * side
	_rest = row.shove.rest_s
	_push(turned_off(velocity, out) * (row.shove.side + row.shove.side_per_speed * closing) + Vector3.UP * row.shove.up, row.shove.over_s)
	swept.emit(side, closing)


# The way out that costs a rolling ball nothing: `out` without the part that goes against its roll.
static func turned_off(velocity: Vector3, out: Vector3) -> Vector3:
	var roll := _flat(velocity)
	if roll.length() < 1.0:
		return out
	var way := roll.normalized()
	var free := out - way * minf(0.0, out.dot(way))
	if free.length() < 0.2:
		free = way.cross(Vector3.UP)
	return free.normalized()


# --- the three ---

func _meet_skirts(here: Vector3, velocity: Vector3) -> void:
	if _skirt_rest > 0.0 or walk.hop() > 0.3 or not _low(here, row.tall):
		return
	for i in standing.size():
		if not standing[i]:
			continue
		var off := _flat(here - body_at(i))
		var closing := -(velocity - walk.velocity()).dot(off.normalized())
		if closing <= 0.0 or off.length() > row.wide * 0.5 + Tuning.RADIUS + closing * row.skirt.early_s:
			continue
		if closing >= row.breaks_at or (ball.kit != null and ball.kit.slamming):
			standing[i] = false
			broke.emit(i, velocity)
			continue
		_skirt_rest = row.skirt.rest_s
		# Fast enough over them to come down in front, on the brush.
		var on := maxf(0.0, row.skirt.on - closing)
		var way := _flat(velocity).normalized() if _flat(velocity).length() > 1.0 else -off.normalized()
		# As high as it takes to come down on the brush at the pace they close: a fast one skims the heads.
		var up := clampf(ball.tuning.f("gravity") * 0.5 * (row.brush.ahead + off.length()) / maxf(closing + on, 1.0), row.skirt.least_up, row.skirt.up)
		_push(Vector3.UP * maxf(0.0, up - velocity.y) + way * on, row.skirt.over_s)
		riding = way.dot(walk.heading()) > 0.3 and walk.on_the_groove()
		bounced.emit(i, closing)
		return


# --- on the brush ---

func _ride(here: Vector3, velocity: Vector3) -> void:
	if not riding:
		return
	var brush := brush_at()
	var off := _flat(here - brush)
	# Off its front edge, or too far to one side: from here on it is a ball on the groove again.
	if off.dot(walk.heading()) > row.brush.radius + 0.5 or off.length() > row.brush.ahead + row.wide + 6.0 or not walk.on_the_groove():
		riding = false
		_rest = row.shove.rest_s
		return
	if off.length() > row.brush.radius + 0.4:
		return
	var deep: float = brush.y + row.brush.tall + Tuning.RADIUS - here.y
	if deep <= 0.0:
		return
	var up := clampf(deep * row.ride.stiff - velocity.y * row.ride.damp + ball.tuning.f("gravity"), 0.0, row.ride.most)
	var on := clampf((row.walk.speed - velocity.dot(walk.heading())) * row.ride.on, 0.0, row.ride.on_most)
	ball.add_external_accel(global_basis * (Vector3.UP * up + walk.heading() * on))


func on_brush(here: Vector3) -> bool:
	var off := here - brush_at()
	return _flat(off).length() < row.brush.radius + 0.4 and off.y < row.brush.tall + Tuning.RADIUS + 0.8


# They step off with the brush, and whoever is on it goes along.
func _toss() -> void:
	var here := to_local(ball.ball_position())
	if not on_brush(here):
		return
	riding = false
	_push(walk.aside() * row.toss.side + Vector3.UP * row.toss.up + walk.heading() * row.toss.on, row.shove.over_s)
	tossed.emit()


# --- pushes ---

static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


# A change of speed paid out over a moment, so that it is felt as a shove. The whole of it is the same at any tick rate.
func _push(change: Vector3, over_s: float) -> void:
	_pushes.append({"change": change, "over": over_s, "left": over_s})


func _pay_out(delta: float) -> void:
	for push in _pushes:
		var part := minf(delta, push.left)
		push.left -= part
		ball.add_external_accel(global_basis * (push.change * (part / (push.over * delta))))
	_pushes = _pushes.filter(func(push): return push.left > 0.00001)
