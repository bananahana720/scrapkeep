extends RefCounted
# The way of a machine that cannot see the ball round whatever hides it. It goes along a ring round the
# ball, to the side where it sees the ball first, and a step further out where the ring itself is blocked.
# With no way round it walks as it would have. It goes the whole way, past the first glimpse: a machine that turned
# back to its own walk at the edge would step behind it again, and never see long enough to strike.

const AttackBudget := preload("res://src/combat/attack_budget.gd")
const OnTheHook := preload("res://src/combat/on_the_hook.gd")
const WaitingPlaces := preload("res://src/combat/waiting_places.gd")

const TURN := TAU / 16.0
const TURNS := 8
const OUT_M := [0.0, 3.0, 6.0]
# A ring no nearer than this, so that a machine at the ball does not turn on the spot.
const NEAREST_M := 4.0
const THERE_M := 1.0
# A way is good this long: the ball rolls on. Without one it looks again after the same time.
const KEEP_S := 1.0
# One that sees the ball again lets the rest of the way be when the ball has rolled this far since.
const ROLLED_M := 3.0

var _way: Array[Vector3] = []
var _until := 0
var _ball_then := Vector3.ZERO


# `desired`, or the way round at `pace` metres a second while the ball is hidden. A machine takes itself for
# blind when the attack gate has refused it for that, or when it pushes against something on its way.
func steer(unit: Node3D, ball: Vector3, desired: Vector3, pace: float) -> Vector3:
	var stuck: bool = unit.is_on_wall() and desired != Vector3.ZERO
	if _way.is_empty() and not stuck and not AttackBudget.blind(unit):
		return desired
	var sees := AttackBudget.has_view(unit)
	if OnTheHook.holds(unit) or (sees and _flat(ball - _ball_then).length() > ROLLED_M):
		_way.clear()
		return desired
	var frame := Engine.get_physics_frames()
	if not sees and frame >= _until:
		_until = frame + ceili(KEEP_S * Engine.physics_ticks_per_second)
		_way = _find(unit, ball)
		_ball_then = ball
	while not _way.is_empty() and _flat(_way[0] - unit.global_position).length() <= THERE_M:
		_way.pop_front()
	if _way.is_empty():
		return desired
	return _flat(_way[0] - unit.global_position).normalized() * pace


static func _find(unit: Node3D, ball: Vector3) -> Array[Vector3]:
	var off := _flat(unit.global_position - ball)
	var own := atan2(off.x, off.z)
	# Two that are hidden by the same thing part to either side when both ways are as long.
	var number: int = unit.lod_slot_id() if unit.has_method("lod_slot_id") else unit.get_index()
	var first := 1.0 if number % 2 == 0 else -1.0
	for out: float in OUT_M:
		var best: Array[Vector3] = []
		for side: float in [first, -first]:
			var way := _along(unit, ball, own, maxf(off.length(), NEAREST_M) + out, side)
			if not way.is_empty() and (best.is_empty() or way.size() < best.size()):
				best = way
		if not best.is_empty():
			return best
	return []


# The points along the ring up to the first that sees the ball; empty when something blocks the way there.
static func _along(unit: Node3D, ball: Vector3, own: float, far: float, side: float) -> Array[Vector3]:
	var way: Array[Vector3] = []
	var at := unit.global_position
	for step in range(1, TURNS + 1):
		var yaw := own + side * step * TURN
		var next := Vector3(ball.x + sin(yaw) * far, at.y, ball.z + cos(yaw) * far)
		next.y = WaitingPlaces.walked(unit, at, next)
		if next.y == INF:
			return []
		way.append(next)
		if _open_from(unit, next, ball):
			return way
		at = next
	return []


# Seen from both shoulders, so that the machine can also go for the ball from there.
static func _open_from(unit: Node3D, at: Vector3, ball: Vector3) -> bool:
	var across := _flat(ball - at).normalized().cross(Vector3.UP) * float(unit.radius)
	return AttackBudget.sees_from(unit, at + across) and AttackBudget.sees_from(unit, at - across)


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
