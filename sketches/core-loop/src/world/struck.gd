extends RefCounted
# The one question every thing that opens to a hit asks each physics tick: did the ball reach
# me, where, from where and how hard? A thing keeps one of these, hands it its boxes and does
# its own answering. The ball is looked at one tick ahead, so a solid thing that gives way
# can drop its collider before the physics step meets it: the ball loses no speed to it.

const Tuning := preload("res://src/movement/tuning.gd")

# Into a face at this speed or more is a hit; slower is a touch.
const HARD_SPEED := 6.0
const TOUCH_SPEED := 0.6
# Looked ahead past one tick, for the speed the ball gains inside it.
const AHEAD := 1.25
const SKIN_M := 0.05
# A thing answers again only after the ball has stood this far off it.
const LEAVE_M := 0.6
const SAMPLES := 4

var _touched := false
var _hit := false


# `boxes` rows are {"frame": Transform3D, "half": Vector3}, in the world's axes. The answer is
# empty, or {"hard": bool, "at": point on the box, "dir": the way the ball travels,
# "face": the struck face's outward normal, "speed": m/s into it, "box": its row}. Each
# contact is told once: a touch, and then at most one hit on top of it.
func ask(boxes: Array, ball: Vector3, velocity: Vector3, delta: float, hard_speed := HARD_SPEED) -> Dictionary:
	var reach := Tuning.RADIUS + SKIN_M
	var near := INF
	var best := {}
	var steps := 1 if velocity.is_zero_approx() else SAMPLES
	for i in boxes.size():
		var box: Dictionary = boxes[i]
		var frame: Transform3D = box["frame"]
		var half: Vector3 = box["half"]
		var to_local := frame.affine_inverse()
		var start := to_local * ball
		var travel := to_local.basis * velocity * delta * AHEAD
		near = minf(near, start.distance_to(start.clamp(-half, half)))
		for s in range(1, steps + 1):
			var here := start + travel * (float(s) / steps)
			var on := here.clamp(-half, half)
			var gap := here - on
			if gap.length() > reach:
				continue
			var normal := gap.normalized() if gap.length() > 0.001 else _way_out(here, half)
			var face := (frame.basis * normal).normalized()
			var into := -velocity.dot(face)
			if into > float(best.get("speed", TOUCH_SPEED)):
				best = {"at": frame * on, "dir": velocity.normalized(), "face": face, "speed": into, "box": i}
			break
	if near > reach + LEAVE_M and best.is_empty():
		_touched = false
		_hit = false
	if best.is_empty():
		return {}
	var is_hit := float(best["speed"]) >= hard_speed
	if _hit or (_touched and not is_hit):
		return {}
	_touched = true
	_hit = is_hit
	best["hard"] = is_hit
	return best


# The nearest face of a box, for a ball whose centre is already inside it.
static func _way_out(at: Vector3, half: Vector3) -> Vector3:
	var room := half - at.abs()
	var axis := room.min_axis_index()
	var out := Vector3.ZERO
	out[axis] = signf(at[axis]) if at[axis] != 0.0 else 1.0
	return out
