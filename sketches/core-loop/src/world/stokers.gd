extends Node3D
# Four who push a cart of coals to and fro and throw burning pots in front of a ball that comes near. A pot leaves a patch
# of fire (heat_works.gd), and a ball that rolls through it glows. When the ball comes at them they get behind the cart and
# push it at the ball. Where the ground falls it gets away from them, ahead of a ball that comes down slowly, and they run
# after it until it tips. Hit, the
# cart tips and its coals make one long hearth the way the ball went. From the side they go over like skittles, get up and
# go on. While machines fight near by, the cart stands and all four watch from behind it. Nothing here is solid and nothing
# takes speed. Rows: crew_defs.gd.

const BallSense := preload("res://src/combat/ball_sense.gd")
const Sweepers := preload("res://src/world/sweepers.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const CrewDefs := preload("res://src/world/crew_defs.gd")
const HeatWorks := preload("res://src/world/heat_works.gd")

signal wound_up(who: int, to: Vector3)
signal thrown(who: int, from: Vector3, to: Vector3, seconds: float)
signal landed(at: Vector3)
signal braced
# Machines fight near by: the cart stops.
signal startled
signal tipped(at: Vector3, way: Vector3, closing: float)
signal righted
signal ran_away
signal shoved(side: int)
signal knocked_over(who: int, velocity: Vector3)

enum { WORK, BRACE, TIPPED, RUNAWAY, WATCH }

const HERE_M := 0.5
# Each of those who are hit comes down so much farther off than the one before, so that they do not lie in each other.
const APART_M := 1.7
# A fire burns no nearer to a spot that stays cold, and so far ahead a cart that has got away tips before it.
const COLD_M := 3.5
const TIPS_BEFORE_M := 9.0
# The corners of a bed of coals reach so much farther than its sides, and the strip before a door is square.
const CORNER_M := 0.5
# How finely they look along the ball's way for a spot to throw at, and how far.
const LOOK_S := 0.1
const LOOKS := 30

var row := {}
var ball: Variant
var works: HeatWorks
var ground: Callable
var state := WORK
var clock := 0.0
var cart_at := Vector3.ZERO
# Where the cart points, flat.
var cart_way := Vector3.FORWARD
# 0 upright, 1 on its side.
var tip := 0.0
# To its right or to its left.
var tip_side := 1
var folk: Array[Dictionary] = []
var fires: Array[Dictionary] = []
var pots: Array[Dictionary] = []
# Where machines fight near by, INF when none do, and when they stop minding it.
var fight_at := Vector3.INF
var _minds_until := 0.0
var _ends: Array[Vector3] = []
var _to := 0
var _until := 0.0
var _run := 0.0
# Which side of the ball the one who comes by it runs on, 0 for nobody.
var _passes := 0
var _cart_flung := {}
var _pot_in := 0.0
# The curve the ball is rolling, radians a second, and which way it rolled a tick ago.
var _bend := 0.0
var _rolled := Vector3.ZERO
var _rest := 0.0
var _pushes: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()


# They work between two places. `heat` is the heat_works.gd their fires burn in.
func setup(ball_ref: Variant, heat: Variant, defs: Dictionary, height: Callable, from: Vector3, to: Vector3, seed_value: int) -> void:
	ball = ball_ref
	works = heat
	row = defs
	ground = height
	_ends = [from, to]
	_rng.seed = seed_value
	reset()


func reset() -> void:
	for fire in fires:
		works.remove(fire.built)
	fires.clear()
	pots.clear()
	_pushes.clear()
	folk.clear()
	state = WORK
	fight_at = Vector3.INF
	tip = 0.0
	_passes = 0
	_cart_flung = {}
	_rest = 0.0
	_bend = 0.0
	_rolled = Vector3.ZERO
	_to = _rng.randi_range(0, 1)
	cart_at = _ends[0].lerp(_ends[1], _rng.randf_range(0.25, 0.75))
	cart_way = cart_at.direction_to(_ends[_to])
	_pot_in = _rng.randf_range(0.6, row.pots.every_s)
	for i in int(row.count):
		folk.append({"at": _spot(row.spots[i]), "way": cart_way, "speed": 0.0, "down": 0.0, "winds": 0.0, "to": Vector3.INF, "flung": {},
			# Nobody is quite as quick as the next one.
			"quick": _rng.randf_range(0.85, 1.1), "late": _rng.randf_range(0.0, 0.18)})


# Where the cart goes to and fro.
func line() -> Array[Vector3]:
	return _ends


# Machines fight round `at`. They mind it until "stay_s" after they were last told.
func mind(at: Vector3) -> void:
	fight_at = at
	_minds_until = clock + row.watch.stay_s


func _spot(place: Array) -> Vector3:
	return _on_ground(cart_at + cart_way.cross(Vector3.UP) * float(place[0]) + cart_way * float(place[1]))


func _on_ground(at: Vector3) -> Vector3:
	return Vector3(at.x, float(ground.call(at.x, at.z)), at.z)


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func step(delta: float) -> void:
	clock += delta
	_rest = maxf(0.0, _rest - delta)
	var body: Object = ball
	var here: Vector3 = to_local(body.call("ball_position"))
	var velocity: Vector3 = global_basis.inverse() * ball.state.velocity
	_look(here, velocity)
	_feel_the_curve(delta, _flat(velocity))
	_step_cart(delta, here, velocity)
	_step_folk(delta, here, velocity)
	_step_pots(delta, here, velocity)
	for fire in fires:
		fire.left -= delta
		if fire.left <= 0.0:
			works.remove(fire.built)
	fires = fires.filter(func(fire: Dictionary) -> bool: return fire.left > 0.0)
	_pay_out(delta)


# --- the cart ---

func _look(here: Vector3, velocity: Vector3) -> void:
	if clock >= _minds_until:
		fight_at = Vector3.INF
	if state == TIPPED or state == RUNAWAY:
		return
	if _flat(velocity).length() < row.runaway.slower_than and _comes_down(here, velocity):
		_let_go()
		return
	var coming := BallSense.sense(here, velocity, 0.0, cart_at, row.sees_wide)
	if coming.hits() and coming.touch < row.sees_s and _flat(velocity).length() > 4.0:
		if state != BRACE:
			state = BRACE
			for i in folk.size():
				folk[i].winds = 0.0
			braced.emit()
		_until = clock + row.stay_s
	elif state == BRACE:
		if clock >= _until:
			state = WATCH if fight_at.is_finite() else WORK
	elif fight_at.is_finite():
		if state == WORK:
			state = WATCH
			startled.emit()
	else:
		state = WORK


# Whether the ground falls enough here for the cart to run, and the ball comes down it.
func _from_above(here: Vector3, velocity: Vector3) -> bool:
	var down := _slope()
	return down.length() >= row.runaway.falls and _flat(velocity).normalized().dot(down.normalized()) > 0.6 and _flat(cart_at - here).dot(down) > 0.0


# A ball from above that is soon beside them, near enough to see it.
func _comes_down(here: Vector3, velocity: Vector3) -> bool:
	var roll := _flat(velocity)
	if roll.length() < 4.0 or _strays(cart_at) > row.cart.strays or not _from_above(here, velocity):
		return false
	var off := _flat(cart_at - here)
	var ahead := off.dot(roll.normalized())
	return ahead < roll.length() * row.runaway.above_s + row.sees_wide + Tuning.RADIUS and (off - roll.normalized() * ahead).length() < row.runaway.wide_m + Tuning.RADIUS


# The way the ground falls at the cart, metres a metre.
func _slope() -> Vector3:
	return Vector3(_on_ground(cart_at + Vector3.LEFT).y - _on_ground(cart_at + Vector3.RIGHT).y, 0.0,
		_on_ground(cart_at + Vector3.FORWARD).y - _on_ground(cart_at + Vector3.BACK).y) * 0.5


# It slips out of their hands downhill. A cart that was on its way up rolls back.
func _let_go() -> void:
	if cart_way.dot(_slope()) < 0.0:
		cart_way = -cart_way
	_get_away(row.runaway.starts, row.runaway.ahead_for_s)


func _get_away(speed: float, seconds: float) -> void:
	state = RUNAWAY
	_run = speed
	_until = clock + seconds
	for one in folk:
		one.winds = 0.0
	ran_away.emit()


func pushers() -> int:
	var n := 0
	for i in folk.size():
		if folk[i].down <= 0.0 and _flat(folk[i].at - _spot(row.braced[i] if _behind_it() else row.spots[i])).length() < 1.6:
			n += 1
	return n


# Whether all four are behind the cart.
func _behind_it() -> bool:
	return state == BRACE or state == WATCH


func _step_cart(delta: float, here: Vector3, velocity: Vector3) -> void:
	if state == TIPPED:
		if not _cart_flung.is_empty():
			cart_at = _on_ground(_fly(_cart_flung, delta))
		tip = move_toward(tip, 1.0 if clock < _until else 0.0, delta / (0.35 if clock < _until else row.cart.right_s))
		if clock >= _until and tip <= 0.0:
			state = WORK
			righted.emit()
		return
	if state == RUNAWAY:
		_run_on(delta, here, velocity)
		return
	if state == WATCH:
		# It stands between them and the fight, and does not turn for every step a machine takes.
		var off := _flat(fight_at - cart_at)
		if off.length() > HERE_M and cart_way.angle_to(off) > deg_to_rad(row.watch.turn_from_deg):
			cart_way = _turned(cart_way, off.normalized(), deg_to_rad(row.watch.turn_dps) * delta)
		_meet_cart(here, velocity, 0.0)
		return
	var goal := _flat(here - cart_at) if state == BRACE else _flat(_ends[_to] - cart_at)
	if state == WORK and goal.length() < 2.0:
		_to = 1 - _to
	if goal.length() > HERE_M:
		cart_way = _turned(cart_way, goal.normalized(), deg_to_rad(row.cart.turn_dps) * delta)
	var facing := maxf(0.0, cart_way.dot(goal.normalized()))
	var speed: float = pace() * facing * (1.0 if pushers() > 0 else 0.0)
	var next := _on_ground(cart_at + cart_way * speed * delta)
	if state == BRACE and _strays(next) > maxf(row.cart.strays, _strays(cart_at)):
		speed = 0.0
	else:
		cart_at = next
	_meet_cart(here, velocity, speed)


# How far a place is from the line they work, flat.
func _strays(at: Vector3) -> float:
	return _flat(at).distance_to(Geometry3D.get_closest_point_to_segment(_flat(at), _flat(_ends[0]), _flat(_ends[1])))


# Down a slope the cart runs away with them, up it they have to work.
func pace() -> float:
	return clampf(row.cart.speed + _falls() * row.cart.down_gain, row.cart.least, row.cart.most)


# How much the ground falls in front of the cart, metres a metre.
func _falls() -> float:
	return (cart_at.y - _on_ground(cart_at + cart_way * 2.0).y) / 2.0


# Nobody pushes it: down the steepest way, faster and faster and weaving, until it tips over by itself.
func _run_on(delta: float, here: Vector3, velocity: Vector3) -> void:
	_run = minf(_run + row.runaway.gains * delta, row.runaway.most)
	var slope := _slope()
	if slope.length() > 0.005:
		var weave: float = row.runaway.weaves * sin(TAU * clock / row.runaway.weave_s)
		cart_way = _turned(cart_way, slope.normalized().rotated(Vector3.UP, weave), deg_to_rad(row.runaway.turn_dps) * delta)
	cart_at = _on_ground(cart_at + cart_way * _run * delta)
	_meet_cart(here, velocity, _run)
	# Across the slope it only turns: what counts is whether the ground falls, not whether it falls ahead.
	var runaway: Dictionary = row.runaway
	var far: bool = _flat(cart_at - _ends[0]).length() >= runaway.get("as_far_m", INF)
	if state == RUNAWAY and (clock >= _until or far or slope.length() < row.runaway.falls * 0.5 or _cold(cart_at, TIPS_BEFORE_M)):
		_tip(cart_way * _run, 0.0, here)


static func _turned(from: Vector3, to: Vector3, most: float) -> Vector3:
	return from.rotated(Vector3.UP, clampf(from.signed_angle_to(to, Vector3.UP), -most, most))


# How far the ball's middle is from the cart's box, flat, seen along the way they close.
func _cart_gap(here: Vector3) -> Vector3:
	var off := here - cart_at
	var right := cart_way.cross(Vector3.UP)
	var x := off.dot(right)
	var z := off.dot(cart_way)
	return right * (x - clampf(x, -row.cart.size[0] * 0.5, row.cart.size[0] * 0.5)) + cart_way * (z - clampf(z, -row.cart.size[2] * 0.5, row.cart.size[2] * 0.5))


func _meet_cart(here: Vector3, velocity: Vector3, speed: float) -> void:
	if here.y - Tuning.RADIUS - cart_at.y > row.cart.size[1]:
		return
	var gap := _cart_gap(here)
	var off := gap if gap.length() > 0.01 else _flat(here - cart_at)
	var closing := -(_flat(velocity) - cart_way * speed).dot(off.normalized())
	if closing <= 0.0 or gap.length() > Tuning.RADIUS + 0.15 + closing * 0.03:
		return
	# The ball's own run tips it. Whoever stands in its way is only pushed aside.
	if -_flat(velocity).dot(off.normalized()) >= row.tips_at:
		_tip(velocity, closing, here)
	elif _rest <= 0.0:
		_rest = row.shove.rest_s
		var right := cart_way.cross(Vector3.UP)
		var side := 1 if off.dot(right) >= 0.0 else -1
		_pushes.append({"change": Sweepers.turned_off(velocity, right * side) * row.shove.side + Vector3.UP * row.shove.up, "over": row.shove.over_s, "left": row.shove.over_s})
		shoved.emit(side)
		if state != RUNAWAY and _falls() >= row.runaway.falls:
			_passes = -side
			_get_away(speed, row.runaway.for_s)


# Out of the line of a ball that is `here`, to the side it is on already or else to `or_side`, far enough and before the camera is there.
func _off_the_line(at: Vector3, here: Vector3, velocity: Vector3, metres: float, or_side: int) -> Dictionary:
	var way := _flat(velocity).normalized()
	var right := way.cross(Vector3.UP)
	var off := _flat(at - here).dot(right)
	var side := signf(off) if absf(off) > row.flung.split_m else float(or_side)
	return {"from": at, "to": at + right * side * maxf(0.0, metres - off * side), "gone": 0.0,
		"whole": minf(row.flung.most_s, row.flung.behind_m / maxf(_flat(velocity).length(), 1.0))}


static func _fly(flung: Dictionary, delta: float) -> Vector3:
	flung.gone = minf(flung.gone + delta, flung.whole)
	var from: Vector3 = flung.from
	return from.lerp(flung.to, ease(flung.gone / flung.whole, 0.5))


# Tipped by a ball that is `here`, or by itself, then nothing closes in on it.
func _tip(velocity: Vector3, closing: float, here: Vector3) -> void:
	_passes = 0
	_cart_flung = {}
	if closing > 0.0:
		_cart_flung = _off_the_line(cart_at, here, velocity, row.flung.cart_m, 1 if _flat(cart_at - here).dot(_flat(velocity).cross(Vector3.UP)) >= 0.0 else -1)
		var flung_to: Vector3 = _cart_flung.to
		var flung_from: Vector3 = _cart_flung.from
		tip_side = 1 if (flung_to - flung_from).dot(cart_way.cross(Vector3.UP)) >= 0.0 else -1
		if _cold(_cart_flung.to, row.cart.size[2] * 0.5):
			_cart_flung.to = cart_at
	state = TIPPED
	_until = clock + row.cart.lie_s
	var hearth: Dictionary = row.hearth
	var way := _spills(_flat(velocity).normalized() if _flat(velocity).length() > 1.0 else -cart_way, here)
	for i in int(hearth.pieces):
		_burn(_piece(way, i), way, Vector3(hearth.across, hearth.tall, hearth.long / hearth.pieces), hearth.burns_s)
	tipped.emit(cart_at, way, closing)


# Where each piece of its coals comes to lie.
func _piece(way: Vector3, i: int) -> Vector3:
	return cart_at + way * (row.hearth.from_m + row.hearth.long / row.hearth.pieces * (i + 0.5))


# The coals go `way`. Where some of them would lie on ground that stays cold they go to the side, as little as it takes, and
# rather to the side the ball is on: a cart that tips always leaves its hearth.
func _spills(way: Vector3, here: Vector3) -> Vector3:
	var toward := 1.0 if way.signed_angle_to(_flat(here - cart_at), Vector3.UP) >= 0.0 else -1.0
	for turn in 6:
		for side: float in [toward, -toward]:
			var to := way.rotated(Vector3.UP, turn * PI / 6.0 * side)
			if range(int(row.hearth.pieces)).all(func(i: int) -> bool: return not _cold(_piece(to, i))):
				return to
	return way


# --- fire ---

# Whether nothing of theirs may burn here.
func _cold(at: Vector3, margin := COLD_M) -> bool:
	var there := Vector2(at.x, at.z)
	var cold: Array = row.get("cold", [])
	var doors: Array = row.get("doors", [])
	return cold.any(func(spot: Dictionary) -> bool: return there.distance_to(spot.at) < spot["radius_m"] + margin) \
		or doors.any(func(door: Dictionary) -> bool: return CrewDefs.off_the_door(door, there) < margin + CORNER_M)


# HeatWorks speaks world metres.
func _burn(at: Vector3, way: Vector3, size: Vector3, burns_s: float) -> void:
	if _cold(at):
		return
	var place := _on_ground(at)
	var up := to_global(place + Vector3.UP * size.y * 0.4)
	fires.append({"at": place, "way": way, "size": size, "left": burns_s, "whole": burns_s, "built": works.add({"kind": "fire",
		"at": [up.x, up.y, up.z], "size": [size.x, size.y, size.z], "yaw_deg": rad_to_deg(atan2(way.x, way.z))})})


func _step_pots(delta: float, here: Vector3, velocity: Vector3) -> void:
	for pot in pots:
		pot.left -= delta
		if pot.left <= 0.0:
			_burn(pot.to, Vector3.BACK, Vector3(row.fire.across, row.fire.tall, row.fire.across), row.fire.burns_s)
			landed.emit(pot.to)
	pots = pots.filter(func(pot: Dictionary) -> bool: return pot.left > 0.0)
	for i in folk.size():
		if folk[i].winds <= 0.0:
			continue
		folk[i].winds -= delta
		if folk[i].winds <= 0.0:
			var toward := aim(here, velocity, folk[i].at)
			# It turned away or is past: the pot stays in the hand.
			if not toward.is_finite():
				_pot_in = minf(_pot_in, row.pots.again_s)
				continue
			pots.append({"from": folk[i].at + Vector3.UP * row.tall, "to": toward, "left": row.pots.fly_s})
			thrown.emit(i, pots[-1].from, toward, row.pots.fly_s)
	_pot_in -= delta
	if _pot_in > 0.0 or not _reached(here, velocity):
		return
	var free := range(folk.size()).filter(may_throw)
	if free.is_empty():
		return
	var who: int = free[_rng.randi_range(0, free.size() - 1)]
	# Where the ball is when the arm is up.
	var to := aim(here + _rolls(_flat(velocity), row.pots.wind_s), velocity.rotated(Vector3.UP, _bend * row.pots.wind_s), folk[who].at)
	if not to.is_finite():
		_pot_in = row.pots.again_s
		return
	_pot_in = row.pots.every_s
	folk[who].winds = row.pots.wind_s
	wound_up.emit(who, to)


func _reached(here: Vector3, velocity: Vector3) -> bool:
	return state != BRACE and state != RUNAWAY and _flat(here - cart_at).length() <= maxf(row.pots.sees_m, _flat(velocity).length() * row.pots.sees_s)


# Who has a hand free for a pot, now that the cart stands or lies as it does.
func may_throw(i: int) -> bool:
	return folk[i].down <= 0.0 and (i > 1 or state == TIPPED)


# Seconds until somebody throws at the ball where it is, if it can be reached from here. INF while nobody means to.
func throws_in() -> float:
	var body: Object = ball
	if not _reached(to_local(body.call("ball_position")), global_basis.inverse() * ball.state.velocity):
		return INF
	return maxf(_pot_in, 0.0) + row.pots.wind_s


func _feel_the_curve(delta: float, roll: Vector3) -> void:
	var now := 0.0
	if minf(roll.length(), _rolled.length()) > 2.0:
		now = clampf(_rolled.signed_angle_to(roll, Vector3.UP) / delta, -row.pots.bend_most, row.pots.bend_most)
	_bend = lerpf(_bend, now, 1.0 - exp(-delta / float(row.pots.bend_s)))
	_rolled = roll


# How far the ball is from here after so many seconds, if it goes on in the curve it is in.
func _rolls(roll: Vector3, seconds: float) -> Vector3:
	var half := _bend * seconds * 0.5
	var chord := 1.0 if absf(half) < 0.001 else sin(half) / half
	return roll.rotated(Vector3.UP, half) * seconds * chord


# The first spot on the ball's way that they can reach and where the pot is down before the ball is there: rolled into if
# you go on, passed if you turn. INF when there is none. A ball that stands gets it in front of it, on their side.
func aim(here: Vector3, velocity: Vector3, from: Vector3) -> Vector3:
	var roll := _flat(velocity)
	if roll.length() < 1.0:
		var to: Vector3 = here + _flat(from - here).normalized() * row.pots.ahead_least_m
		return _on_ground(to) if _flat(to - from).length() <= row.pots.reach_m and not _cold(to) else Vector3.INF
	var soonest: float = row.pots.fly_s + maxf(row.pots.ahead_s, row.pots.ahead_least_m / roll.length())
	for i in LOOKS:
		var to := here + _rolls(roll, soonest + i * LOOK_S)
		if _flat(to - from).length() <= row.pots.reach_m and not _cold(to):
			return _on_ground(to)
	return Vector3.INF


# Where a pot is on its way, 0 to 1.
static func on_the_way(pot: Dictionary, whole: float) -> Vector3:
	var t: float = 1.0 - pot.left / whole
	var from: Vector3 = pot.from
	return from.lerp(pot.to, t) + Vector3.UP * 5.0 * sin(PI * t)


# --- the four ---

func _step_folk(delta: float, here: Vector3, velocity: Vector3) -> void:
	for i in folk.size():
		var one := folk[i]
		if one.down > 0.0:
			one.down -= delta
			var flung: Dictionary = one.flung
			if not flung.is_empty():
				one.at = _on_ground(_fly(one.flung, delta))
			continue
		var place := _spot(row.braced[i] if _behind_it() else (row.chase[i] if state == RUNAWAY else row.spots[i]))
		if state == TIPPED:
			# Round the cart, looking at it.
			place = _on_ground(cart_at + Vector3.BACK.rotated(Vector3.UP, TAU * i / folk.size() + 0.4) * 3.4)
		if state == RUNAWAY:
			place = _after_it(i, place, here)
		var off := _flat(place - one.at)
		if state == BRACE and clock < _until - row.stay_s - row.sees_s + one.late:
			off = Vector3.ZERO
		var going := minf(off.length() / maxf(delta, 0.001), (row.chase_run if state == RUNAWAY else row.run * (1.25 if state == BRACE else 1.0)) * one.quick) if one.winds <= 0.0 else 0.0
		one.speed = going
		one.at = _on_ground(one.at + off.normalized() * going * delta)
		var look := _flat(here - one.at) if one.winds > 0.0 else (_flat(cart_at - one.at) if state == TIPPED else cart_way)
		one.way = _turned(one.way, look.normalized(), TAU * delta)
		_bowl(i, here, velocity)


# Whoever stands in the way of a cart that has got away gets out of it first. The one who comes by the ball keeps beside it
# until he is past.
func _after_it(i: int, place: Vector3, here: Vector3) -> Vector3:
	var at: Vector3 = folk[i].at
	var right := cart_way.cross(Vector3.UP)
	var off := _flat(at - cart_at)
	var across := off.dot(right)
	if off.dot(cart_way) > -row.cart.size[2] * 0.5 - 0.5 and absf(across) < row.cart.size[0] * 0.5 + row.wide * 0.5:
		return at + right * (3.0 if across >= 0.0 else -3.0)
	if _passes == 0 or i != row.passer.who:
		return place
	if clock < _until - row.runaway.for_s + row.passer.late_s:
		return at
	var past := _flat(at - here).dot(cart_way)
	if past > row.passer.past_m:
		_passes = 0
		return place
	var beside: Vector3 = right * _passes * row.passer.aside_m
	return _on_ground(here + beside + cart_way * (row.passer.past_m + 3.0 if past > -2.0 or absf(_flat(at - here).dot(right) - _passes * row.passer.aside_m) < 1.0 else 0.0))


# The cart in front of them takes the ball first. From anywhere else they go over, and the ball feels nothing.
func _bowl(i: int, here: Vector3, velocity: Vector3) -> void:
	var one := folk[i]
	var stands: Vector3 = one.at
	var off := here - stands
	var speed := _flat(velocity).length()
	if speed < 3.0 or off.y - Tuning.RADIUS > row.tall or _flat(off).length() > row.wide * 0.5 + Tuning.RADIUS + speed * 0.02:
		return
	if _flat(velocity).dot(_flat(off)) > 0.0 and _flat(off).length() > row.wide * 0.5:
		return
	one.down = row.down_s + row.up_s
	one.winds = 0.0
	one.flung = _off_the_line(one.at, here, velocity, row.flung.body_m + i * APART_M, 1 if i % 2 == 0 else -1)
	knocked_over.emit(i, velocity)
	if state != TIPPED and state != RUNAWAY and _from_above(here, velocity):
		_let_go()


func _pay_out(delta: float) -> void:
	for push in _pushes:
		var part := minf(delta, push.left)
		push.left -= part
		var body: Object = ball
		body.call("add_external_accel", global_basis * (push.change * (part / (push.over * delta))))
	_pushes = _pushes.filter(func(push: Dictionary) -> bool: return push.left > 0.00001)
