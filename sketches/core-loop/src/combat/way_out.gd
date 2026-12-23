extends RefCounted
# The way out of one warning. It reckons with where the ball will be when the blow lands, and once
# it has named a side it stays with it until another is clearly shorter from there. A side that
# `open` refuses is passed over, and stays shut for SHUT_S so a gap in a wall cannot make it blink.
# Shapes are the descriptors of threat_grammar.gd. It only advises: nothing here moves the ball.

const Tuning := preload("res://src/movement/tuning.gd")

# Another side takes over when its way is under this share of the held one, this much shorter,
# and stays so for SURE_S: one bounce does not turn the arrow.
const CLEARLY := 0.5
const CLEARLY_M := 0.5
const SURE_S := 0.2
# On a round edge the held spot may lie this much further than the nearest before it follows the ball.
const TRAIL := 0.15
const TRAIL_M := 0.25
const SHUT_S := 0.4
# A way that turns the ball back costs the metres it still rolls on for this long. Above cruise it
# is the last resort. Up to BACK of its speed may lie against the roll before it counts as back.
const TURN_S := 1.0
const BACK := 0.3
const LAST_RESORT_M := 10000.0
const TURNS := [PI * 0.25, -PI * 0.25, PI * 0.5, -PI * 0.5, PI * 0.75, -PI * 0.75, PI]
const NONE := {"dir": Vector3.ZERO, "metres": 0.0}

const WORLD_LAYER := 1
const STRIDE_M := 1.0
# More than this up or down in one stride is a wall or a drop.
const STEP_M := 1.2
const SHIN_M := 0.7
const AIR_M := 12.0

var _held := {}
var _shut := {}
var _shorter_since := INF


# The shortest way out for a ball that stands still.
static func nearest(d: Dictionary, at: Vector3) -> Dictionary:
	var best := _shortest(_sides(d, _local(d, at)))
	return NONE if best.is_empty() else _way(d, at, best)


# `seconds` until the blow lands. `open` takes the spot just past the edge where the ball would come
# out, reckoned from where the blow meets it: that spot stays put while the ball rolls towards it.
func pick(d: Dictionary, at: Vector3, velocity: Vector3, seconds: float, clock: float, open := Callable(), cruise := INF) -> Dictionary:
	var meets := _local(d, meeting(d, at, velocity, seconds))
	var sides := _sides(d, meets, _held.get("bearing", Vector3.ZERO))
	_add_turns(d, meets, sides)
	var held := _follow(d, meets, sides, clock)
	for side: Dictionary in sides + [held]:
		if not side.is_empty():
			side["turn"] = _turn(_way_dir(d, at, side), velocity, cruise)
	while true:
		sides = sides.filter(func(side: Dictionary) -> bool: return not _is_shut(side, clock))
		var choice := _shortest(sides)
		if not held.is_empty() and not _is_shut(held, clock) and not _gives_way(held, choice, clock):
			choice = held
		if choice.is_empty():
			_held = {}
			return NONE
		if not open.is_valid() or open.call(_past(d, at, meets, choice)):
			_held = choice
			return _way(d, at, choice)
		_shut[_key(choice)] = clock + SHUT_S
	return NONE


# Where the ball is when the blow lands, or where it leaves the shape if it rolls out before that.
static func meeting(d: Dictionary, at: Vector3, velocity: Vector3, seconds: float) -> Vector3:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if flat.length_squared() < 0.0001 or seconds <= 0.0:
		return at
	var dir := flat.normalized()
	return at + dir * minf(flat.length() * seconds, _run_out(d, _local(d, at), dir))


# The height of the floor at `to` if a ball can roll there from `from`, or INF when a wall or a
# drop is in the way.
static func floor_at_end(from: Vector3, to: Vector3, ball: PhysicsBody3D) -> float:
	var space := ball.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * AIR_M, WORLD_LAYER, [ball.get_rid()])
	var hit := space.intersect_ray(ray)
	if hit.is_empty():
		return INF
	var foot := Vector3(from.x, hit["position"].y, from.z)
	var way := Vector3(to.x - from.x, 0.0, to.z - from.z)
	var strides := maxi(1, ceili(way.length() / STRIDE_M))
	for i in strides:
		var next := foot + way / strides
		ray.from = next + Vector3.UP * STEP_M
		ray.to = next + Vector3.DOWN * STEP_M
		hit = space.intersect_ray(ray)
		if hit.is_empty():
			return INF
		next.y = hit["position"].y
		ray.from = foot + Vector3.UP * SHIN_M
		ray.to = next + Vector3.UP * SHIN_M
		if not space.intersect_ray(ray).is_empty():
			return INF
		foot = next
	return foot.y


func _gives_way(held: Dictionary, other: Dictionary, clock: float) -> bool:
	if other.is_empty() or _length(other) >= _length(held) * CLEARLY or _length(held) - _length(other) <= CLEARLY_M:
		_shorter_since = INF
		return false
	_shorter_since = minf(_shorter_since, clock)
	return clock - _shorter_since >= SURE_S


# Metres from where the blow meets the ball to the edge, and what turning towards it costs.
static func _length(side: Dictionary) -> float:
	return side["cost"] + side.get("turn", 0.0)


static func _turn(dir: Vector3, velocity: Vector3, cruise: float) -> float:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var against := -dir.dot(flat)
	if against <= flat.length() * BACK:
		return 0.0
	return against * TURN_S + (LAST_RESORT_M if flat.length() > cruise else 0.0)


static func _local(d: Dictionary, at: Vector3) -> Vector3:
	var centre: Vector3 = d.get("centre", at)
	return Vector3(at.x - centre.x, 0.0, at.z - centre.z)


static func _shortest(sides: Array) -> Dictionary:
	var best := {}
	for side: Dictionary in sides:
		if best.is_empty() or _length(side) < _length(best):
			best = side
	return best


# Every edge as {edge, bearing, cost}: `bearing` points out across a straight edge, and from the
# centre to the nearest spot of a round one (which also has its radius, `round`).
static func _sides(d: Dictionary, p: Vector3, middle := Vector3.ZERO) -> Array:
	var out := []
	match String(d.get("form", "")):
		"lane":
			# Back past the start stands whatever is about to run down the lane.
			var runner := d.has("front_m") or d.has("body_m")
			for wall: Dictionary in _walls(d):
				if runner and wall["edge"] == "start":
					continue
				out.append({"edge": wall["edge"], "bearing": wall["out"], "cost": maxf(wall["at"] - p.dot(wall["out"]), 0.0)})
		"radial":
			var r := p.length()
			var bearing := p / r if r > 0.01 else middle
			if bearing == Vector3.ZERO:
				bearing = _heading(float(d.get("a0", 0.0)))
			for edge in ["r_out", "r_in"]:
				var radius := float(d.get(edge, 0.0))
				if radius > 0.0:
					out.append({"edge": edge, "bearing": bearing, "cost": absf(radius - r), "round": radius})
			if r > 0.01:
				for spoke: Dictionary in _spokes(d):
					if p.dot(spoke["along"]) > 0.0 and p.dot(spoke["out"]) <= 0.01:
						out.append({"edge": spoke["edge"], "bearing": spoke["out"], "cost": maxf(-p.dot(spoke["out"]), 0.0)})
	return out


static func _heading(angle: float) -> Vector3:
	return Vector3(cos(angle), 0.0, sin(angle))


static func _walls(d: Dictionary) -> Array:
	var dir: Vector3 = d.get("dir", Vector3.FORWARD)
	dir = Vector3(dir.x, 0.0, dir.z).normalized()
	var side := Vector3(-dir.z, 0.0, dir.x)
	var half := float(d.get("half_width", 0.0))
	return [{"edge": "right", "out": side, "at": half}, {"edge": "left", "out": -side, "at": half},
		{"edge": "end", "out": dir, "at": float(d.get("length", 0.0))}, {"edge": "start", "out": -dir, "at": float(d.get("back", 0.0))}]


static func _is_whole(d: Dictionary) -> bool:
	return absf(float(d.get("a1", TAU)) - float(d.get("a0", 0.0))) >= TAU - 0.01


static func _spokes(d: Dictionary) -> Array:
	if _is_whole(d):
		return []
	var low := minf(d["a0"], d["a1"])
	var high := maxf(d["a0"], d["a1"])
	return [{"edge": "low", "along": _heading(low), "out": _heading(low - PI * 0.5)},
		{"edge": "high", "along": _heading(high), "out": _heading(high + PI * 0.5)}]


# Metres from `p` to the first edge along `dir`.
static func _run_out(d: Dictionary, p: Vector3, dir: Vector3) -> float:
	var metres := INF
	if d.get("form", "") == "lane":
		for wall: Dictionary in _walls(d):
			var pace: float = dir.dot(wall["out"])
			if pace > 0.0001:
				metres = minf(metres, (wall["at"] - p.dot(wall["out"])) / pace)
		return maxf(metres, 0.0)
	var towards := p.dot(dir)
	var outer := float(d.get("r_out", 0.0))
	metres = -towards + sqrt(maxf(towards * towards - p.length_squared() + outer * outer, 0.0))
	var inner := float(d.get("r_in", 0.0))
	var cut := towards * towards - p.length_squared() + inner * inner
	if inner > 0.0 and towards < 0.0 and cut > 0.0:
		metres = minf(metres, -towards - sqrt(cut))
	for spoke: Dictionary in _spokes(d):
		var pace: float = dir.dot(spoke["out"])
		if pace > 0.0001:
			var reach: float = -p.dot(spoke["out"]) / pace
			if reach >= 0.0 and (p + dir * reach).dot(spoke["along"]) > 0.0:
				metres = minf(metres, reach)
	return maxf(metres, 0.0)


static func _way(d: Dictionary, at: Vector3, side: Dictionary) -> Dictionary:
	var dir := _way_dir(d, at, side)
	return {"dir": dir, "metres": _run_out(d, _local(d, at), dir)}


static func _way_dir(d: Dictionary, at: Vector3, side: Dictionary) -> Vector3:
	var p := _local(d, at)
	var dir: Vector3 = side["bearing"]
	if side.has("round"):
		var there: Vector3 = side["bearing"] * side["round"] - p
		if there.length() > 0.01:
			dir = there.normalized()
		elif side["edge"] == "r_in":
			dir = -dir
	return dir


# Where the ball, met at `p`, stands clear of the edge.
static func _past(d: Dictionary, at: Vector3, p: Vector3, side: Dictionary) -> Vector3:
	var bearing: Vector3 = side["bearing"]
	var spot: Vector3 = p + bearing * (side["cost"] + Tuning.RADIUS)
	if side.has("round"):
		spot = bearing * maxf(side["round"] + (Tuning.RADIUS if side["edge"] == "r_out" else -Tuning.RADIUS), 0.0)
	return at - _local(d, at) + spot


# Other spots of a whole ring's edge, for when the nearest is refused.
static func _add_turns(d: Dictionary, p: Vector3, sides: Array) -> void:
	if d.get("form", "") != "radial" or not _is_whole(d):
		return
	for side: Dictionary in sides.duplicate():
		for turn: float in TURNS:
			var bearing: Vector3 = side["bearing"].rotated(Vector3.UP, turn)
			sides.append({"edge": side["edge"], "bearing": bearing, "round": side["round"], "cost": (bearing * side["round"] - p).length()})


# The held side as it lies now. On a round edge its spot trails after the ball, never across the middle.
func _follow(d: Dictionary, p: Vector3, sides: Array, clock: float) -> Dictionary:
	if _held.is_empty():
		return {}
	var now := {}
	for side: Dictionary in sides:
		if side["edge"] == _held["edge"]:
			now = side
			break
	if now.is_empty() or not now.has("round"):
		return now
	var bearing: Vector3 = _held["bearing"]
	var nearest_spot: Vector3 = now["bearing"]
	var radius: float = now["round"]
	var r := p.length()
	var off := nearest_spot.signed_angle_to(bearing, Vector3.UP)
	if r > 0.01 and absf(off) <= PI * 0.5 and not _is_shut(now, clock):
		var allowed: float = now["cost"] + maxf(now["cost"] * TRAIL, TRAIL_M)
		var limit := acos(clampf((radius * radius + r * r - allowed * allowed) / (2.0 * radius * r), -1.0, 1.0))
		bearing = nearest_spot.rotated(Vector3.UP, clampf(off, -limit, limit))
	return {"edge": now["edge"], "bearing": bearing, "round": radius, "cost": (bearing * radius - p).length()}


# A round edge is shut an eighth at a time.
static func _key(side: Dictionary) -> String:
	if not side.has("round"):
		return side["edge"]
	var bearing: Vector3 = side["bearing"]
	return "%s%d" % [side["edge"], posmod(roundi(atan2(bearing.z, bearing.x) / (PI * 0.25)), 8)]


func _is_shut(side: Dictionary, clock: float) -> bool:
	return clock < float(_shut.get(_key(side), -INF))
