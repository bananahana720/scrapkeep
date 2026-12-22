extends RefCounted

# A mark's ground shape as plain numbers, for the run recorder and the aim check.
# The keys are those of Telegraph.descriptor() and Hazard.descriptor():
#   round: {"form": "radial", "centre", "r_in", "r_out", "a0", "a1"}
#   lane:  {"form": "lane", "centre", "dir", "back", "length", "half_width"}

const Tuning := preload("res://src/movement/tuning.gd")

const SPEEDS := [14.0, 24.0, 30.0]
const CRUISE := 14.0
const HEADINGS := 8
# What flat ground takes off a ball that steers nothing, in m/s².
const ROLL_LOSS := 0.3


static func disc(at: Vector3, radius: float) -> Dictionary:
	return {"form": "radial", "centre": at, "r_in": 0.0, "r_out": radius, "a0": 0.0, "a1": TAU}


static func lane(from: Vector3, dir: Vector3, behind: float, ahead: float, half: float) -> Dictionary:
	return {"form": "lane", "centre": from, "dir": Vector3(dir.x, 0.0, dir.z).normalized(), "back": behind, "length": ahead,
		"half_width": half}


# Flat metres from `point` to the mark's nearest edge; below zero inside it.
static func edge(mark: Dictionary, point: Vector3) -> float:
	var away := _flat(point - (mark["centre"] as Vector3))
	if String(mark["form"]) == "lane":
		var dir: Vector3 = mark["dir"]
		var along := away.dot(dir)
		var across := absf(away.dot(Vector3.UP.cross(dir).normalized()))
		var over_end := maxf(-float(mark.get("back", 0.0)) - along, along - float(mark["length"]))
		return _box(over_end, across - float(mark["half_width"]))
	var r := away.length()
	var ring := maxf(float(mark["r_in"]) - r, r - float(mark["r_out"]))
	var span := float(mark["a1"]) - float(mark["a0"])
	if absf(span) >= TAU - 0.001:
		return ring
	var turn := wrapf((atan2(away.z, away.x) - float(mark["a0"])) * signf(span), -PI, PI)
	var past := maxf(-turn, turn - absf(span))
	return _box(ring, past * r)


# The point of the mark nearest to `point`, which is `point` itself inside it.
static func nearest(mark: Dictionary, point: Vector3) -> Vector3:
	var out := edge(mark, point)
	if out <= 0.0:
		return point
	# Step down the slope of the distance: one step is exact for discs, rings and lanes.
	var at := point
	for _i in 4:
		var d := edge(mark, at)
		if d <= 0.001:
			break
		var grad := Vector3(edge(mark, at + Vector3(0.01, 0, 0)) - d, 0.0, edge(mark, at + Vector3(0, 0, 0.01)) - d) / 0.01
		if grad.length_squared() < 0.000001:
			break
		at -= grad.normalized() * d
	return at


# Where a player would call the middle of the mark.
static func middle(mark: Dictionary) -> Vector3:
	var centre: Vector3 = mark["centre"]
	if String(mark["form"]) == "lane":
		return centre + (mark["dir"] as Vector3) * (float(mark["length"]) - float(mark.get("back", 0.0))) * 0.5
	if float(mark["r_in"]) <= 0.0 and absf(float(mark["a1"]) - float(mark["a0"])) >= TAU - 0.001:
		return centre
	var angle := (float(mark["a0"]) + float(mark["a1"])) * 0.5
	return centre + Vector3(cos(angle), 0.0, sin(angle)) * (float(mark["r_in"]) + float(mark["r_out"])) * 0.5


# Where a ball that does nothing is, `seconds` on.
static func straight(ball: Vector3, velocity: Vector3, seconds: float) -> Vector3:
	var speed := _flat(velocity).length()
	if speed <= 0.0:
		return ball
	var t := minf(seconds, speed / ROLL_LOSS)
	return ball + _flat(velocity) / speed * (speed * t - 0.5 * ROLL_LOSS * t * t)


# For an attack whose row says it aims. `lay` is the fight's own aim:
# lay.call(ball, velocity) -> {"marks": [mark, ...], "warn": seconds}.
# A ball that rolls straight and does nothing must be inside a mark at the strike.
# Returns one line for each speed and heading that gets away; empty is a pass.
static func misses(lay: Callable, speeds: Array = SPEEDS, ball := Vector3.ZERO) -> Array[String]:
	var out: Array[String] = []
	for speed in speeds:
		for i in HEADINGS:
			var heading := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / HEADINGS)
			var laid: Dictionary = lay.call(ball, heading * float(speed))
			var there := straight(ball, heading * float(speed), float(laid["warn"]))
			var best := INF
			for mark: Dictionary in laid["marks"]:
				best = minf(best, edge(mark, there) - Tuning.RADIUS)
			if best > 0.0:
				out.append("%.0f m/s heading %d: %.1f m clear of the mark" % [speed, i * 360 / HEADINGS, best])
	return out


# The older rule, for every mark: from its middle, at cruise, the moment it
# appears, a ball that rolls straight on is out when it strikes.
static func holds_cruise(lay: Callable, ball := Vector3.ZERO) -> Array[String]:
	var out: Array[String] = []
	for i in HEADINGS:
		var heading := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / HEADINGS)
		var laid: Dictionary = lay.call(ball, heading * CRUISE)
		for mark: Dictionary in laid["marks"]:
			var left := edge(mark, straight(middle(mark), heading * CRUISE, float(laid["warn"])))
			if left <= 0.0:
				out.append("heading %d: still %.1f m inside at the strike" % [i * 360 / HEADINGS, -left])
	return out


static func _box(a: float, b: float) -> float:
	if a <= 0.0 and b <= 0.0:
		return maxf(a, b)
	return Vector2(maxf(a, 0.0), maxf(b, 0.0)).length()


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
