extends Node3D
# Three who push a round brush along the groove of the great ball and sweep everything off it, the player's ball too. They
# never look round. From the front the brush throws the ball off sideways, from behind it goes up over their heads, they
# hurry to get the brush under it, and its speed takes the brush and the three along until it drives off. Nothing here is
# solid and nothing takes speed: every push stands at right angles to the way the ball rolls, or along it. Rows: crew_defs.gd. When they step off: groove_walk.gd.

const CrewDefs := preload("res://src/world/crew_defs.gd")
const GrooveWalk := preload("res://src/world/groove_walk.gd")
const GreatPath := preload("res://src/world/great_path.gd")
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
signal hushed
# Down on the brush, so many metres from its middle.
signal landed(off: float)

var walk := GrooveWalk.new()
var row := {}
var ball: Variant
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
# The ball is in the air over their heads and they run to get the brush under it.
var catching := false
# Seconds left in which a tossed ball is turned along the rim.
var carried := 0.0
var manner := ""
var _pushes: Array[Dictionary] = []
var _rest := 0.0
var _skirt_rest := 0.0


# `roads` across the stretch, metres from and to: groove_walk.gd.
func setup(ball_ref: Variant, path: GreatPath, defs: Dictionary, height: Callable, from: float, to: float, seed_value: int, roads: Array = []) -> void:
	ball = ball_ref
	row = defs
	ground = height
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var manners: Array = defs.manners
	var way_of_working: Dictionary = manners[rng.randi_range(0, manners.size() - 1)]
	manner = way_of_working.manner
	walk.hand = 1 if rng.randf() < 0.5 else -1
	var walk_rows: Dictionary = defs.walk
	walk.setup(path, walk_rows.merged(way_of_working), from, to, rng.randf_range(from, to), 1 if rng.randf() < 0.5 else -1, 1 if rng.randf() < 0.5 else -1, roads)
	spin = 1 if rng.randf() < 0.5 else -1
	reset()


func reset() -> void:
	standing.clear()
	for spot: float in row.spots:
		standing.append(true)
	_pushes.clear()
	_rest = 0.0
	_skirt_rest = 0.0
	carried = 0.0
	riding = false
	catching = false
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
	var was_hushed := walk.hushed
	walk.step(delta, clock)
	if walk.hushed and not was_hushed:
		hushed.emit()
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
	carried = maxf(0.0, carried - delta)
	var here := to_local(_ball_at())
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
	_skirt_rest = row.shove.free_s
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

# In front of the brush it is the brush that meets the ball, never a body.
func _behind_the_brush(here: Vector3) -> bool:
	var off := _flat(here - body_at(1))
	var beside := absf(off.dot(walk.heading().cross(Vector3.UP)))
	return not walk.on_the_groove() or off.dot(walk.heading()) < 0.5 or beside > row.brush.radius + Tuning.RADIUS


func _meet_skirts(here: Vector3, velocity: Vector3) -> void:
	if _skirt_rest > 0.0 or carried > 0.0 or walk.hop() > 0.3 or not _low(here, row.tall) or not _behind_the_brush(here):
		return
	var who := -1
	var off := Vector3.INF
	for i in standing.size():
		var to_ball := _flat(here - body_at(i))
		if standing[i] and to_ball.length() < off.length():
			who = i
			off = to_ball
	if who < 0:
		return
	var closing := -(velocity - walk.velocity()).dot(off.normalized())
	var reach: float = row.wide * 0.5 + Tuning.RADIUS
	if closing <= 0.0 or off.length() > reach + closing * row.skirt.early_s:
		return
	if closing >= row.breaks_at or (ball.kit != null and ball.kit.slamming):
		# This one has to be hit, not only come near.
		if off.length() > reach + closing * row.break_early_s:
			return
		_skirt_rest = row.skirt.rest_s
		_rest = row.shove.rest_s
		standing[who] = false
		walk.stand(row.look_s, clock)
		broke.emit(who, velocity)
		return
	_skirt_rest = row.skirt.rest_s
	_hop(here, velocity, off, closing)
	bounced.emit(who, closing)


# Up over the heads. From behind as high as it takes to come down on the brush at the pace they close, and as much to the
# side as it takes to come down in its middle.
func _hop(here: Vector3, velocity: Vector3, off: Vector3, closing: float) -> void:
	var look := walk.heading()
	var roll := _flat(velocity)
	var way := roll.normalized() if roll.length() > 1.0 else -off.normalized()
	riding = way.dot(look) > 0.3 and walk.on_the_groove()
	catching = riding
	var on := maxf(0.0, row.skirt.on - closing)
	var to_brush := _flat(brush_at() - here)
	var takes := maxf(to_brush.dot(look) - row.skirt.short_m, 1.0) / maxf(closing + on, 1.0)
	var falls := _gravity()
	var up := clampf(falls * 0.5 * takes, row.skirt.onto_up if riding else row.skirt.least_up, row.skirt.up)
	var change := way * on
	if riding:
		var right := look.cross(Vector3.UP)
		# It is in the air this long, until it is down to the brush's height.
		var flies := (up + sqrt(maxf(0.0, up * up - 2.0 * falls * row.brush.tall))) / falls
		var side := clampf(to_brush.dot(right) / flies - velocity.dot(right), -row.skirt.side, row.skirt.side)
		change += _costs_nothing(velocity, right * side)
	_push(Vector3.UP * maxf(0.0, up - velocity.y) + change, row.skirt.over_s)


# `change` without the part that goes against the ball's roll.
static func _costs_nothing(velocity: Vector3, change: Vector3) -> Vector3:
	var way := _flat(velocity).normalized()
	return change - way * minf(0.0, change.dot(way))


# --- on the brush ---

func _ball_at() -> Vector3:
	var body: Object = ball
	return body.call("ball_position")


func _gravity() -> float:
	var tuning: Object = ball.tuning
	return tuning.call("f", "gravity")


func _accel(accel: Vector3) -> void:
	var body: Object = ball
	body.call("add_external_accel", accel)


# Which way the ball is driven, zero when nobody drives it.
func _driven() -> Vector3:
	var body: Object = ball
	var heading: Vector3 = body.call("drive_heading")
	return global_basis.inverse() * heading


func _ride(here: Vector3, velocity: Vector3) -> void:
	walk.rush = 0.0
	if carried > 0.0:
		_guide(here, velocity, walk.path.along(walk.gone).at + walk.aside() * walk.row.step_m, row.toss.side_most, row.toss.turn_most, true)
	if not riding:
		catching = false
		return
	var look := walk.heading()
	var brush := brush_at()
	var off := _flat(here - brush)
	if catching and walk.on_the_groove():
		if not _pushes.is_empty() or velocity.y > 0.0 or not _low(here, row.brush.tall):
			_catch(here, velocity)
			return
		catching = false
		if off.length() < row.brush.radius + 0.4:
			landed.emit(off.length())
	# Off its front edge, or too far to one side: from here on it is a ball on the groove again.
	if off.dot(look) > row.brush.radius + 0.5 or off.length() > row.brush.ahead + row.wide + 6.0 or not walk.on_the_groove():
		riding = false
		_rest = row.shove.rest_s
		return
	if off.length() > row.brush.radius + 0.4:
		return
	# Nothing holds the ball. The brush runs along under it, unless it is driven off the front.
	if _driven().dot(look) < 0.3:
		walk.rush = maxf(0.1, velocity.dot(look) + off.dot(look) * row.ride.under)
	var deep: float = brush.y + row.brush.tall + Tuning.RADIUS - here.y
	if deep <= 0.0:
		return
	var up := clampf(deep * row.ride.stiff - velocity.y * row.ride.damp + _gravity(), 0.0, row.ride.most)
	var on := clampf((row.walk.speed - velocity.dot(look)) * row.ride.on, 0.0, row.ride.on_most)
	_accel(global_basis * (Vector3.UP * up + look * on))
	_guide(here, velocity, brush, row.ride.side, row.ride.turn_most)


# Where it comes down, asked anew on every tick, and there they hurry.
func _catch(here: Vector3, velocity: Vector3) -> void:
	for push in _pushes:
		velocity += push.change * (push.left / push.over)
	var falls := _gravity()
	var at := here
	var left := 0.0
	for i in 3:
		var foot: float = here.y - Tuning.RADIUS - float(ground.call(at.x, at.z))
		# Too low to come down on top of the brush, it comes down in front of it.
		var above: float = foot - row.brush.tall
		if velocity.y * velocity.y + 2.0 * falls * above < 0.0:
			above = maxf(foot, 0.0)
		left = maxf(0.0, (velocity.y + sqrt(velocity.y * velocity.y + 2.0 * falls * above)) / falls)
		at = here + _flat(velocity) * left
	walk.get_under(at, row.brush.ahead, left)


# Turns the roll of a ball that nobody drives to a side towards the line along the groove through `to`. A turn, at right angles to
# the roll: it takes no speed.
func _guide(here: Vector3, velocity: Vector3, to: Vector3, side_most: float, turn_most: float, tossed_now := false) -> void:
	var roll := _flat(velocity)
	var right := walk.heading().cross(Vector3.UP)
	# In the air after a toss only driving to a side counts as driving.
	if roll.length() < 2.0 or absf(_driven().dot(right)) > 0.3 or (not tossed_now and _driven().length() > 0.3):
		return
	var want := clampf((to - here).dot(right) * 3.5, -side_most, side_most) - velocity.dot(right)
	var turn := roll.normalized().cross(Vector3.UP)
	var bite := turn.dot(right)
	if absf(bite) < 0.1:
		return
	_accel(global_basis * (turn * clampf(want / bite / 0.12, -turn_most, turn_most)))


func on_brush(here: Vector3) -> bool:
	var off := here - brush_at()
	return _flat(off).length() < row.brush.radius + 0.4 and off.y < row.brush.tall + Tuning.RADIUS + 0.8


# They step off with the brush, and whoever is on it goes along.
func _toss() -> void:
	var here := to_local(_ball_at())
	if not on_brush(here):
		return
	riding = false
	_rest = row.shove.rest_s
	carried = row.toss.over_s
	_push(walk.aside() * row.toss.side + Vector3.UP * row.toss.up, row.shove.over_s)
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
		_accel(global_basis * (push.change * (part / (push.over * delta))))
	_pushes = _pushes.filter(func(push: Dictionary) -> bool: return push.left > 0.00001)
