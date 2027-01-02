extends RefCounted

# Runaway wheels as plain numbers: no node and no body for any of them. A wheel runs along a path that is known before it
# starts, so the line on the ground, the robot and the picture all tell the truth. Its edge hurts, its side is the
# player's to hit. An unclear contact counts as the side.
# Nothing here touches the ball. It is only read.

const BALL_M := 1.0
# The points of a path lie this far apart.
const PITCH := 2.0
const LIMIT := 320
# A ball whose middle is at least this far off the plane of the wheel, past its half thickness, has met the side.
const SIDE_M := 0.35
# Farther off than this from the ball no wheel is looked at closely.
const NEAR_M := 9.0
# No ball and wheel come together faster than this.
const CLOSING_MPS := 110.0
const BRUSH_M := 1.6
# Wider than a ball can leave a wheel aside and still have stood in its way.
const LANE_M := 8.0
const HUB_M := 0.6
const FALL_S := 0.45
const LIES_S := 1.4

enum { RISES, ROLLS, MINE, FALLS }


class Wheel:
	var id := 0
	var state := RISES
	var path: PackedVector3Array
	var r := 1.5
	var half := 0.4
	var speed := 10.0
	# When it starts to rise, when it starts to roll, when it has run out, all on the field's clock.
	var born := 0.0
	var go := 0.0
	var ends := 0.0
	var fell := 0.0
	# Where on its path it lies once it has fallen.
	var lies := 0.0
	var owner: Node3D
	# The machine, or the boss, whose end lets it run out.
	var owned := false
	var figure := 0
	# The player's own: how long it still rings, whether it goes through what it meets, and what it has met.
	var ring := 0.0
	var thrown := false
	var on_beat := false
	var met := {}
	var passed := false
	# Whether the ball has stood before it.
	var faced := false
	# When it has to be looked at again: as it comes to the next point of its path, or sooner near the ball.
	var due := 0.0
	# Whether the picture has to draw it anew.
	var fresh := true
	var at_leg := -1

	func run(now: float) -> float:
		if state == FALLS:
			return lies
		return clampf((now - go) * speed, 0.0, length())

	func length() -> float:
		return PITCH * (path.size() - 1)

	func leg(now: float) -> int:
		return clampi(int(run(now) / PITCH), 0, path.size() - 2)

	func foot(now: float) -> Vector3:
		var i := leg(now)
		return path[i].lerp(path[i + 1], run(now) / PITCH - i)

	func hub(now: float) -> Vector3:
		return foot(now) + Vector3.UP * r

	func way(now: float) -> Vector3:
		var i := leg(now)
		return (path[i + 1] - path[i]).normalized()


# What the ball met in this step.
class Touch:
	var wheel: Wheel
	var edge := false
	var at := Vector3.ZERO


var wheels: Array[Wheel] = []
var clock := 0.0
# The wheels whose edge went close by the ball in this step.
var brushes: Array[Wheel] = []
var _next := 1
# Before this no wheel has to be looked at.
var _soonest := 0.0


func clear() -> void:
	wheels.clear()


func add(path: PackedVector3Array, r: float, half: float, speed: float, wait_s: float) -> Wheel:
	if path.size() < 2 or wheels.size() >= LIMIT:
		return null
	var wheel := Wheel.new()
	wheel.id = _next
	_next += 1
	wheel.path = path
	wheel.r = r
	wheel.half = half
	wheel.speed = speed
	wheel.born = clock
	wheel.go = clock + wait_s
	wheel.ends = wheel.go + wheel.length() / speed
	wheels.append(wheel)
	_look_at(wheel)
	return wheel


func _look_at(wheel: Wheel) -> void:
	wheel.fresh = true
	wheel.due = 0.0
	_soonest = 0.0


# One step of time. `before` and `ball` are where the ball was and is. The nearest touch comes first.
# Most wheels are far off and only roll: nothing is worked out for one before its time has come.
func step(delta: float, before: Vector3, ball: Vector3) -> Array[Touch]:
	clock += delta
	brushes.clear()
	var out: Array[Touch] = []
	if clock < _soonest:
		return out
	_soonest = INF
	var gone := false
	for wheel in wheels:
		if wheel.due <= clock:
			gone = _look(wheel, delta, before, ball, out) or gone
		if wheel.due < _soonest:
			_soonest = wheel.due
	if gone:
		wheels = wheels.filter(func(wheel: Wheel) -> bool: return wheel.state != FALLS or clock - wheel.fell <= LIES_S)
	if out.size() > 1:
		out.sort_custom(func(a: Touch, b: Touch) -> bool: return a.at.distance_squared_to(before) < b.at.distance_squared_to(before))
	return out


# One wheel whose time has come, and when it is to be looked at again. True when it has lain long enough.
func _look(wheel: Wheel, delta: float, before: Vector3, ball: Vector3, out: Array[Touch]) -> bool:
	if wheel.state == FALLS:
		wheel.due = wheel.fell + LIES_S + 0.001
		return clock - wheel.fell > LIES_S
	if wheel.state == RISES:
		if clock < wheel.go:
			wheel.due = wheel.go
			return false
		wheel.state = ROLLS
		wheel.fresh = true
	if clock >= wheel.ends:
		fall(wheel)
		return false
	var run := (clock - wheel.go) * wheel.speed / PITCH
	var leg := int(run)
	if leg != wheel.at_leg:
		wheel.at_leg = leg
		wheel.fresh = true
	wheel.due = minf(wheel.ends, wheel.go + (leg + 1) * PITCH / wheel.speed)
	if wheel.state != ROLLS:
		return false
	var foot := wheel.path[leg].lerp(wheel.path[mini(leg + 1, wheel.path.size() - 1)], run - leg)
	var off := maxf(absf(foot.x - ball.x), absf(foot.z - ball.z)) - NEAR_M
	if off > 0.0:
		wheel.due = minf(wheel.due, clock + off / CLOSING_MPS)
		return false
	wheel.due = 0.0
	var touch := _meets(wheel, delta, before, ball)
	if touch != null:
		out.append(touch)
	elif _brushed(wheel, ball):
		brushes.append(wheel)
	return false


# The ball and the wheel both move in a step, so they are looked at a few times within it.
func _meets(wheel: Wheel, delta: float, before: Vector3, ball: Vector3) -> Touch:
	var parts := clampi(ceili(before.distance_to(ball) / 0.2), 1, 6)
	for i in range(1, parts + 1):
		var share := float(i) / parts
		var at := before.lerp(ball, share)
		var now := clock - delta * (1.0 - share)
		var how := contact(at, wheel.hub(now), wheel.way(now), wheel.r, wheel.half)
		if how != 0:
			var touch := Touch.new()
			touch.wheel = wheel
			touch.edge = how == 1
			touch.at = at
			return touch
	return null


# 0 no contact, 1 the edge, 2 the side.
static func contact(ball: Vector3, hub: Vector3, way: Vector3, r: float, half: float) -> int:
	var off := ball - hub
	var axle := way.cross(Vector3.UP).normalized()
	var aside := absf(off.dot(axle))
	var flat := (off - axle * off.dot(axle)).length()
	var past := maxf(aside - half, 0.0)
	var out := maxf(flat - r, 0.0)
	if past * past + out * out > BALL_M * BALL_M:
		return 0
	return 2 if past >= SIDE_M else 1


# Whether the edge has just gone by so close that it was a clean dodge. Once for each wheel.
func _brushed(wheel: Wheel, ball: Vector3) -> bool:
	if wheel.passed:
		return false
	var way := wheel.way(clock)
	var off := ball - wheel.hub(clock)
	var aside := absf(off.dot(way.cross(Vector3.UP).normalized()))
	# It has to have come at the ball: to cross behind it or to follow it is no dodge.
	if off.dot(way) > 0.0 and aside < LANE_M:
		wheel.faced = true
	if wheel.faced and off.dot(way) < -wheel.r and aside < wheel.half + BALL_M + BRUSH_M:
		wheel.passed = true
		return true
	return false


func fall(wheel: Wheel) -> void:
	if wheel.state == FALLS:
		return
	wheel.lies = wheel.run(clock)
	wheel.state = FALLS
	wheel.fell = clock
	_look_at(wheel)


# From now on it is the player's and rolls along `path`.
func take(wheel: Wheel, path: PackedVector3Array, speed: float) -> void:
	wheel.state = MINE
	wheel.path = path
	wheel.speed = speed
	wheel.go = clock
	wheel.ends = clock + wheel.length() / speed
	wheel.owner = null
	wheel.owned = false
	wheel.at_leg = -1
	_look_at(wheel)


# It runs out by then, if not before.
func ends_by(wheel: Wheel, when: float) -> void:
	wheel.ends = minf(wheel.ends, when)
	wheel.due = minf(wheel.due, when)
	_soonest = minf(_soonest, when)


# The first wheel whose hub a shot goes through.
func shot(from: Vector3, to: Vector3, wide: float) -> Wheel:
	var first: Wheel = null
	var least := INF
	for wheel in wheels:
		if wheel.state > ROLLS:
			continue
		var hub := wheel.hub(clock)
		if Geometry3D.get_closest_point_to_segment(hub, from, to).distance_to(hub) <= HUB_M + wide and from.distance_to(hub) < least:
			first = wheel
			least = from.distance_to(hub)
	return first
