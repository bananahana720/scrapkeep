extends RefCounted
# The way of a machine that cannot see the ball round whatever hides it, or round a loose thing it only pushes
# against. It goes along a ring round the ball, to the side where it sees the ball first, and closes in on the way
# where its whole body fits through. Where the ring is blocked it takes one further out. With no way round it walks as it would have.
# It goes the whole way, past the first glimpse, and then straight in: a machine that turned back to its own walk at the
# edge would step behind it again, and never see long enough to strike.

const AttackBudget := preload("res://src/combat/attack_budget.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const OnTheHook := preload("res://src/combat/on_the_hook.gd")
const WaitingPlaces := preload("res://src/combat/waiting_places.gd")

const TURN := TAU / 16.0
const TURNS := 8
# How much further out than now a way runs.
const OUT_M := [0.0, 3.0, 6.0]
# How far it closes in with each turn, down to this far from the ball or to where the machine likes to stand.
const CLOSES_M := 2.4
const CLOSE_M := 6.0
# So high over the ground the body is tried for room, or every bump would stop it.
const LIFT_M := 0.4
# A ring no nearer than this, so that a machine at the ball does not turn on the spot.
const NEAREST_M := 4.0
const THERE_M := 1.0
# A way is good this long: the ball rolls on. Without one it looks again after the same time.
const KEEP_S := 1.0
# One that sees the ball again lets the rest of the way be when the ball has rolled this far since.
const ROLLED_M := 3.0
# Pushing against a loose thing this long, it goes round it. On a way it then stops closing in.
const PUSHES_S := 0.5
# For this long after it was blind it does not wander back out of sight of a slow ball, and looks this far ahead.
const WARY_S := 4.0
const AHEAD_M := 1.5
# At the end of its way it goes straight for the ball for this long at most.
const IN_S := 2.0

var _way: Array[Vector3] = []
var _until := 0
var _ball_then := Vector3.ZERO
var _pushes_since := -1
var _wary_until := 0
var _in_until := 0


# `desired`, or the way round at `pace` metres a second while the ball is hidden. A machine takes itself for
# blind when the attack gate has refused it for that, or when it pushes against something on its way.
func steer(unit: Node3D, ball: Vector3, desired: Vector3, pace: float) -> Vector3:
	var frame := Engine.get_physics_frames()
	var pushes := _pushes(unit, desired)
	if not pushes:
		_pushes_since = -1
	elif _pushes_since < 0:
		_pushes_since = frame
	if AttackBudget.blind(unit):
		_wary_until = frame + _ticks(WARY_S)
	elif _way.is_empty() and _goes_in(ball) and not pushes:
		return _straight_in(unit, ball, desired, pace)
	elif _way.is_empty() and not pushes:
		return _in_sight(unit, ball, desired) if frame < _wary_until else desired
	var sees := AttackBudget.has_view(unit)
	if OnTheHook.holds(unit) or (sees and _flat(ball - _ball_then).length() > ROLLED_M and not _way.is_empty()):
		_way.clear()
		_in_until = 0
		return desired
	var held_up := pushes and frame - _pushes_since >= _ticks(PUSHES_S)
	if frame >= _until and (not sees or held_up):
		_until = frame + _ticks(KEEP_S)
		_way = _find(unit, ball, sees, not held_up)
		_ball_then = ball
	while not _way.is_empty() and _flat(_way[0] - unit.global_position).length() <= THERE_M:
		_way.pop_front()
		_in_until = frame + _ticks(IN_S) if _way.is_empty() else 0
	if _way.is_empty():
		return _straight_in(unit, ball, desired, pace) if _goes_in(ball) else desired
	return _flat(_way[0] - unit.global_position).normalized() * pace


func _goes_in(ball: Vector3) -> bool:
	return Engine.get_physics_frames() < _in_until and _flat(ball - _ball_then).length() <= ROLLED_M


static func _straight_in(unit: Node3D, ball: Vector3, desired: Vector3, pace: float) -> Vector3:
	var to_ball := _flat(ball - unit.global_position)
	return to_ball.normalized() * pace if to_ball.length() > _close_to(unit) else desired


# Against a wall or a loose thing, not against another machine or the ball.
static func _pushes(unit: Node3D, desired: Vector3) -> bool:
	if desired == Vector3.ZERO or not unit.is_on_wall():
		return false
	var heading := desired.normalized()
	for i in unit.get_slide_collision_count():
		var touch: KinematicCollision3D = unit.get_slide_collision(i)
		var thing := touch.get_collider()
		if thing is CharacterBody3D or thing == unit.get("target"):
			continue
		if touch.get_normal().y < 0.5 and touch.get_normal().dot(heading) < -0.3:
			return true
	return false


# `desired`, or only its part towards a slow ball where the rest would lead out of sight of it.
func _in_sight(unit: Node3D, ball: Vector3, desired: Vector3) -> Vector3:
	if desired == Vector3.ZERO or not LandingBook.slow():
		return desired
	var at := unit.global_position
	if AttackBudget.sees_from(unit, at + desired.normalized() * AHEAD_M) or not AttackBudget.sees_from(unit, at):
		return desired
	_wary_until = Engine.get_physics_frames() + _ticks(WARY_S)
	var toward := _flat(ball - at).normalized()
	return toward * maxf(0.0, desired.dot(toward))


# One that `sees` the ball and is only held up needs a spot with a free walk to the ball.
static func _find(unit: Node3D, ball: Vector3, sees: bool, closes: bool) -> Array[Vector3]:
	# Two that are hidden by the same thing part to either side when both ways are as long.
	var number: int = unit.lod_slot_id() if unit.has_method("lod_slot_id") else unit.get_index()
	var first := 1.0 if number % 2 == 0 else -1.0
	for out: float in OUT_M:
		var best: Array[Vector3] = []
		for side: float in [first, -first]:
			var way := _along(unit, ball, out, side, sees, closes)
			if not way.is_empty() and (best.is_empty() or way.size() < best.size()):
				best = way
		if not best.is_empty():
			return best
	return []


# The points on the way round up to the first that will do; empty when something blocks the way there.
static func _along(unit: Node3D, ball: Vector3, out: float, side: float, sees: bool, closes: bool) -> Array[Vector3]:
	var way: Array[Vector3] = []
	var at := unit.global_position
	var off := _flat(at - ball)
	var own := atan2(off.x, off.z)
	var far := maxf(off.length(), NEAREST_M) + out
	var close := _close_to(unit)
	for step in range(1, TURNS + 1):
		var nearer := maxf(close, far - CLOSES_M)
		if closes and out == 0.0 and nearer < far and _fits(unit, at, _spot(ball, own + side * step * TURN, nearer, at.y)):
			far = nearer
		var next := _spot(ball, own + side * step * TURN, far, at.y)
		next.y = WaitingPlaces.walked(unit, at, next)
		if next.y == INF:
			return []
		if _will_do(unit, next, ball, sees):
			var sooner := _spot(ball, own + side * (step - 0.5) * TURN, far, next.y)
			way.append(sooner if _will_do(unit, sooner, ball, sees) and _fits(unit, at, sooner) else next)
			return way
		way.append(next)
		at = next
	return []


static func _close_to(unit: Node3D) -> float:
	var likes = unit.get("keep_near")
	return maxf(CLOSE_M, float(likes) if likes != null else 0.0)


static func _spot(ball: Vector3, yaw: float, far: float, high: float) -> Vector3:
	return Vector3(ball.x + sin(yaw) * far, high, ball.z + cos(yaw) * far)


static func _fits(unit: Node3D, from: Vector3, to: Vector3) -> bool:
	return not unit.test_move(Transform3D(unit.global_basis, from + Vector3.UP * LIFT_M), to - from)


# Seen from both shoulders, so that the machine can also go for the ball from there.
static func _will_do(unit: Node3D, at: Vector3, ball: Vector3, sees: bool) -> bool:
	var to_ball := _flat(ball - at)
	var across := to_ball.normalized().cross(Vector3.UP) * float(unit.radius)
	if not AttackBudget.sees_from(unit, at + across) or not AttackBudget.sees_from(unit, at - across):
		return false
	var walk := to_ball.normalized() * maxf(0.0, to_ball.length() - CLOSE_M)
	return not sees or [Vector3.ZERO, across, -across].all(func(beside: Vector3) -> bool:
		return WaitingPlaces.walked(unit, at + beside, at + beside + walk) != INF)


static func _ticks(seconds: float) -> int:
	return ceili(seconds * Engine.physics_ticks_per_second)


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
