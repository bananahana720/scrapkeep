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
const BRUSH_M := 1.6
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
	# The last part of the path that the picture has drawn.
	var drawn := -2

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

	func hurts() -> bool:
		return state == ROLLS


# What the ball met in this step.
class Touch:
	var wheel: Wheel
	var edge := false
	var at := Vector3.ZERO


var wheels: Array[Wheel] = []
var clock := 0.0
var _next := 1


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
	return wheel


# One step of time. `before` and `ball` are where the ball was and is. The nearest touch comes first.
func step(delta: float, before: Vector3, ball: Vector3) -> Array[Touch]:
	clock += delta
	var out: Array[Touch] = []
	var gone := false
	for wheel in wheels:
		var state := wheel.state
		if state == RISES:
			if clock >= wheel.go:
				wheel.state = ROLLS
			continue
		if state == FALLS:
			gone = gone or clock - wheel.fell > LIES_S
			continue
		if clock >= wheel.ends:
			fall(wheel)
			continue
		if state != ROLLS:
			continue
		# Two rows of sums for each wheel far from the ball: this is the hot path.
		var run := (clock - wheel.go) * wheel.speed / PITCH
		var leg := int(run)
		var from := wheel.path[leg]
		var to := wheel.path[mini(leg + 1, wheel.path.size() - 1)]
		var foot := from.lerp(to, run - leg)
		if absf(foot.x - ball.x) > NEAR_M or absf(foot.z - ball.z) > NEAR_M:
			continue
		var touch := _meets(wheel, delta, before, ball)
		if touch != null:
			out.append(touch)
	if gone:
		wheels = wheels.filter(func(wheel: Wheel) -> bool: return wheel.state != FALLS or clock - wheel.fell <= LIES_S)
	out.sort_custom(func(a: Touch, b: Touch) -> bool: return a.at.distance_squared_to(before) < b.at.distance_squared_to(before))
	return out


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
func brushed(wheel: Wheel, ball: Vector3) -> bool:
	if wheel.passed or not wheel.hurts():
		return false
	var way := wheel.way(clock)
	var off := ball - wheel.hub(clock)
	var aside := absf(off.dot(way.cross(Vector3.UP).normalized()))
	if off.dot(way) < -wheel.r and aside < wheel.half + BALL_M + BRUSH_M:
		wheel.passed = true
		return true
	return false


func fall(wheel: Wheel) -> void:
	if wheel.state == FALLS:
		return
	wheel.lies = wheel.run(clock)
	wheel.state = FALLS
	wheel.fell = clock
	wheel.drawn = -2


# Its crew is gone: what still rises falls back, what rolls runs out within `left_s`.
func let_go(owner: Node3D, left_s: float) -> void:
	for wheel in wheels:
		if wheel.owner != owner:
			continue
		if wheel.state == RISES:
			fall(wheel)
		elif wheel.state == ROLLS:
			wheel.ends = minf(wheel.ends, clock + left_s)


# From now on it is the player's and rolls along `path`.
func take(wheel: Wheel, path: PackedVector3Array, speed: float) -> void:
	wheel.state = MINE
	wheel.path = path
	wheel.speed = speed
	wheel.go = clock
	wheel.ends = clock + wheel.length() / speed
	wheel.owner = null
	wheel.owned = false
	wheel.drawn = -2


# A shot that goes through the hub, INF when it meets none.
func shot(from: Vector3, to: Vector3, wide: float) -> Wheel:
	for wheel in wheels:
		if wheel.state > ROLLS:
			continue
		var hub := wheel.hub(clock)
		if Geometry3D.get_closest_point_to_segment(hub, from, to).distance_to(hub) <= HUB_M + wide:
			return wheel
	return null


# What can hurt within so many seconds: for each wheel the two ends of its edge on the ground plan.
func dangers(within_s: float) -> Array:
	var out := []
	for wheel in wheels:
		if wheel.state > ROLLS or wheel.go - clock > within_s:
			continue
		var way := wheel.way(clock)
		var hub := wheel.hub(clock)
		out.append({
			"id": wheel.id, "a": hub - way * wheel.r, "b": hub + way * wheel.r, "radius": wheel.half,
			"height": wheel.r * 2.0, "velocity": way * wheel.speed,
			"live_from": maxf(0.0, wheel.go - clock), "live_until": wheel.ends - clock,
			"owner": wheel.owner if is_instance_valid(wheel.owner) else null,
			# Only the two ends hurt. What lies between them is the side.
			"ends_only": true,
		})
	return out
