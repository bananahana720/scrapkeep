extends RefCounted
# The way out of one warning: where the ball is out of it soonest with the speed it has, if the player pushes that way
# from now on. How hard the keys push is the ball's own rule, asked through `push`. Two ways are told apart by their
# time, not by their length. A fast ball is not asked to turn round: a way back is taken only when every other ends at a
# wall or, up to cruise speed, when no other brings the ball out in time.
# The way changes at most once: by itself to one that is clearly quicker, or when the player clearly steers to another
# that also gets the ball out in time. Walls and drops stand still: each edge is looked at once, when a way over
# it is first wanted. Other warnings do not count, they come and go while the ball rolls and the arrow would with them.
# Shapes are the descriptors of threat_grammar.gd. It only advises: nothing here moves the ball.

const Tuning := preload("res://src/movement/tuning.gd")

# The ways are reckoned anew this often, in steps of STEP_S, and no further ahead than LOOK_S.
const EVERY_S := 0.05
const STEP_S := 0.1
const LOOK_S := 3.0
# So many headings are tried out of a round shape.
const FAN := 8
# By itself it changes to a way that takes under this share of the held one's time and this much less, or that is in
# time where the held one is not, and only when that stays so for SURE_S: one bounce does not turn the arrow.
const CLEARLY := 0.7
const CLEARLY_S := 0.1
const SURE_S := 0.2
# It follows the player's hand after this long, when the hand points this much to the other way and not to the held one.
const STEERS_S := 0.25
const STEERS_TO := 0.7
const STEERS_OFF := 0.3
# Within this angle it is the same way. It swings there this fast, and only for this much time won.
const SAME_WAY := PI / 3.0
const SWING_RAD_S := PI / 2.0
const SWING_FOR_S := 0.05
# Faster than FAST a way with more than BACK of it against the roll asks the ball to turn round.
const FAST := 8.0
const CRUISE := 14.0
const BACK := 0.3
# Two ways that differ by less are as good as each other.
const TIE_S := 0.01
# How much a push has to point over the edge that it brings the ball out of.
const OWN_EDGE := 0.5
# The push of a ball nobody asks about, in m/s2.
const PLAIN_PUSH := 30.0
const WORLD_LAYER := 1
const STRIDE_M := 1.0
# More than this up or down in one stride is a wall or a drop.
const STEP_M := 1.2
const SHIN_M := 0.7
const AIR_M := 12.0
# Out of the mark the ball still rolls on, and with a boost this far. A way with a drop on that stretch leads over it, and
# only one with less than SHORT_M of ground is worse than a wall.
const ROLL_ON_M := 30.0
const SHORT_M := 8.0
const ROLL_STRIDE_M := 2.0
# Ground that lies this much lower within so many strides is a drop: a ball that is thrown flies off it.
const DEEP_M := 4.0
const DEEP_STRIDES := 4
# No hand and no roll keeps to a line better than this.
const STRAYS := 0.15
const AGAIN_M := 1.0
const NONE := {"dir": Vector3.ZERO, "metres": 0.0}

# ground_ahead for the ball: how many metres of ground lie on a line. Without it no drop is known.
var ground_on := Callable()
var _felt_at := Vector3.INF
# The shown way, level.
var _out := Vector3.ZERO
# The edges looked at for walls and drops, as [which way it faces, whether one stands there].
var _looked: Array[Array] = []
var _changed := false
var _quicker_since := INF
var _steers_since := INF
var _reckoned := -INF


# The shortest way out for a ball that stands still.
static func nearest(d: Dictionary, at: Vector3) -> Dictionary:
	var best := _shortest(_sides(d, _local(d, at)))
	return NONE if best.is_empty() else _way(d, at, best)


# `seconds` until the blow lands. `push` tells how hard the keys push a ball towards a way, from its speed along and
# across it. `hand` is the level way the player steers. `rolls` says whether the ball can roll from one place to another.
func pick(d: Dictionary, at: Vector3, velocity: Vector3, seconds: float, clock: float, push := Callable(),
		hand := Vector3.ZERO, rolls := Callable()) -> Dictionary:
	var p := _local(d, at)
	if clock - _reckoned >= EVERY_S - 0.0001:
		var ways := _own_edges(_ways(d, p, Vector3(velocity.x, 0.0, velocity.z), push))
		if ways.is_empty():
			return NONE
		var rolling := Vector3(velocity.x, 0.0, velocity.z)
		_mark_back(ways, rolling, seconds)
		var passed := minf(clock - _reckoned, EVERY_S * 2.0)
		_reckoned = clock
		if _out == Vector3.ZERO:
			_felt_at = at
			var free := _soonest_free(ways, at, at - p, rolls)
			_out = (_best_left(d, p, rolling, push, ways, seconds, at, rolls) if free.is_empty() else free)["out"]
		else:
			var held := _timed(d, p, rolling, _out, push)
			held["back"] = asks_back(_out, rolling)
			if at.distance_to(_felt_at) >= AGAIN_M:
				_felt_at = at
				_looked.clear()
				if _leads_over(held, at, at - p):
					var free := _soonest_free(ways, at, at - p, rolls)
					if not free.is_empty():
						_changed = true
						_out = free["out"]
						return {"dir": _out, "metres": _run_out(d, p, _out)}
			_weigh(ways, held, seconds, clock, passed, hand,
				func(some: Array) -> Dictionary: return _soonest_free(some, at, at - p, rolls))
	return {"dir": _out, "metres": _run_out(d, p, _out)}


# Before the first pick: the way the player is shown already (the side the pack leaves open round a stopped ball) stays the
# way out where no other is sooner, as for a ball that lies in the middle, and where it ends at no wall
# and leads over no drop.
func keep(open: Vector3, d: Dictionary, at: Vector3, velocity: Vector3, push: Callable, rolls: Callable) -> void:
	if open == Vector3.ZERO or _out != Vector3.ZERO:
		return
	var p := _local(d, at)
	var rolling := Vector3(velocity.x, 0.0, velocity.z)
	var held := _timed(d, p, rolling, open, push)
	var quicker := _own_edges(_ways(d, p, rolling, push)).any(func(way: Dictionary) -> bool: return held["s"] - way["s"] > TIE_S)
	if not quicker and open.dot(held["over"]) >= OWN_EDGE and not _ends_at_wall(held, at, at - p, rolls) and not _leads_over(held, at, at - p):
		_out = open


# Keeps the shown way, swings it a little, or changes it. `free` picks the soonest of some ways that ends at no wall.
func _weigh(ways: Array, held: Dictionary, seconds: float, clock: float, passed: float, hand: Vector3, free: Callable) -> void:
	var others := ways.filter(func(way: Dictionary) -> bool: return way["out"].angle_to(_out) > SAME_WAY)
	if not _changed:
		var better := others.filter(func(way: Dictionary) -> bool:
			if way["back"] != held["back"]:
				return held["back"]
			return (way["s"] < held["s"] * CLEARLY and held["s"] - way["s"] > CLEARLY_S) or (way["s"] <= seconds and held["s"] > seconds))
		var best: Dictionary = free.call(better)
		_quicker_since = INF if best.is_empty() else minf(_quicker_since, clock)
		if clock - _quicker_since >= SURE_S - 0.0001:
			_changed = true
			_out = best["out"]
			return
		var led: Dictionary = {}
		if hand.dot(_out) <= STEERS_OFF and hand.length() >= STEERS_TO:
			led = free.call(others.filter(func(way: Dictionary) -> bool: return way["s"] <= seconds and way["out"].dot(hand) >= STEERS_TO))
		_steers_since = INF if led.is_empty() else minf(_steers_since, clock)
		if clock - _steers_since >= STEERS_S - 0.0001:
			_changed = true
			_out = led["out"]
			return
	var near: Dictionary = free.call(ways.filter(func(way: Dictionary) -> bool:
		return not way["back"] and way["out"].angle_to(_out) <= SAME_WAY and held["s"] - way["s"] > SWING_FOR_S))
	if not near.is_empty():
		_out = _out.rotated(Vector3.UP, clampf(_out.signed_angle_to(near["out"], Vector3.UP), -SWING_RAD_S * passed, SWING_RAD_S * passed))


# Whether this way out asks a fast ball to turn round.
static func asks_back(out: Vector3, velocity: Vector3) -> bool:
	return velocity.length() > FAST and out.dot(velocity.normalized()) < -BACK


# Marks the ways that ask a fast ball to turn round, unless nothing else is in time and it is slow enough to do that.
static func _mark_back(ways: Array, rolling: Vector3, seconds: float) -> void:
	for way: Dictionary in ways:
		way["back"] = asks_back(way["out"], rolling)
	if rolling.length() <= CRUISE and not ways.any(func(way: Dictionary) -> bool: return not way["back"] and way["s"] <= seconds):
		for way: Dictionary in ways:
			way["back"] = way["back"] and way["s"] > seconds


# Whether `a` goes before `b`: a way on before a way back, then the sooner one.
static func _before(a: Dictionary, b: Dictionary) -> bool:
	return b["back"] if a["back"] != b["back"] else a["s"] < b["s"]


# A fast ball leaves over the edge ahead wherever it is pushed. A push that does not bring it out over an edge on that
# side is no way out there: the arrow would point where the ball never goes.
static func _own_edges(ways: Array) -> Array:
	var own := ways.filter(func(way: Dictionary) -> bool: return way["out"].dot(way["over"]) >= OWN_EDGE)
	return ways if own.is_empty() else own


# The ways to compare, as {out, s, spot, over}: pushed `out` from now on, the ball leaves the shape after `s` seconds
# at `spot`, over an edge that faces `over`. That edge may lie to the side when the ball drifts.
static func _ways(d: Dictionary, p: Vector3, v: Vector3, push: Callable) -> Array:
	var headings: Array[Vector3] = []
	for side: Dictionary in _sides(d, p):
		if not side.has("round"):
			headings.append(side["bearing"])
		elif side["edge"] == "r_out":
			var first := _bearing(side, p, v, push)
			for i in FAN:
				headings.append(first.rotated(Vector3.UP, TAU * i / FAN))
	return headings.map(func(out: Vector3) -> Dictionary: return _timed(d, p, v, out, push))


# Out of a circle, one hard push goes from the middle towards where the roll alone has the ball when it is out.
static func _bearing(side: Dictionary, p: Vector3, v: Vector3, push: Callable) -> Vector3:
	var pushes: float = push.call(0.0, v.length()) if push.is_valid() else PLAIN_PUSH
	var t := 0.0
	var there := p
	while t < LOOK_S:
		there = p + v * t
		if there.length() + 0.5 * pushes * t * t >= side["round"]:
			break
		t += STEP_S
	return there.normalized() if there.length() > 0.05 else side["bearing"]


static func _timed(d: Dictionary, p: Vector3, v: Vector3, out: Vector3, push: Callable) -> Dictionary:
	var along := v.dot(out)
	var over := v - out * along
	var across := over.length()
	var walls := _walls(d) if d["form"] == "lane" else _spokes(d)
	var at := p
	var t := 0.0
	while t < LOOK_S:
		var pushes: float = push.call(along, across) if push.is_valid() else PLAIN_PUSH
		var next := at + (over + out * (along + 0.5 * pushes * STEP_S)) * STEP_S
		var facing := _edge_past(d, walls, next)
		if facing != Vector3.ZERO:
			var step := next - at
			var share := minf(1.0, _run_out(d, at, step.normalized()) / maxf(step.length(), 0.001))
			return {"out": out, "s": t + STEP_S * share, "spot": at + step * share, "over": facing, "rolls": over + out * along}
		along += pushes * STEP_S
		at = next
		t += STEP_S
	return {"out": out, "s": LOOK_S + _run_out(d, at, out) * 0.1, "spot": at, "over": out, "rolls": over + out * along}


# Which way the edge faces that `p` lies past, ZERO inside the shape.
static func _edge_past(d: Dictionary, walls: Array, p: Vector3) -> Vector3:
	if d["form"] == "lane":
		for wall: Dictionary in walls:
			if p.dot(wall["out"]) >= wall["at"]:
				return wall["out"]
		return Vector3.ZERO
	var r := p.length()
	if r >= d["r_out"]:
		return p / r
	if r < d.get("r_in", 0.0):
		return -p / r if r > 0.01 else Vector3.FORWARD
	for spoke: Dictionary in walls:
		if p.dot(spoke["along"]) > 0.0 and p.dot(spoke["out"]) >= 0.0:
			return spoke["out"]
	return Vector3.ZERO


# Whether a ball can roll from `from` to `to`, with no wall and no drop in the way. `gives` says of a body whether the
# ball goes right through it. `from` may be the spot where the ball touches a bank, a little under its ground.
static func can_roll(from: Vector3, to: Vector3, ball: PhysicsBody3D, gives := Callable()) -> bool:
	var space := ball.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(from + Vector3.UP * SHIN_M, from + Vector3.DOWN * AIR_M, WORLD_LAYER, [ball.get_rid()])
	var hit := _solid(space, ray, gives)
	if hit.is_empty():
		return false
	var foot := Vector3(from.x, hit["position"].y, from.z)
	var way := Vector3(to.x - from.x, 0.0, to.z - from.z)
	var strides := maxi(1, ceili(way.length() / STRIDE_M))
	for i in strides:
		var next := foot + way / strides
		ray.from = next + Vector3.UP * STEP_M
		ray.to = next + Vector3.DOWN * STEP_M
		hit = _solid(space, ray, gives)
		if hit.is_empty():
			return false
		next.y = hit["position"].y
		ray.from = foot + Vector3.UP * SHIN_M
		ray.to = next + Vector3.UP * SHIN_M
		if not _solid(space, ray, gives).is_empty():
			return false
		foot = next
	return true


static func _solid(space: PhysicsDirectSpaceState3D, ray: PhysicsRayQueryParameters3D, gives: Callable) -> Dictionary:
	var hit := space.intersect_ray(ray)
	while not hit.is_empty() and gives.is_valid() and gives.call(hit["collider"]):
		ray.exclude = ray.exclude + [hit["rid"]]
		hit = space.intersect_ray(ray)
	return hit


static func _soonest(ways: Array) -> Dictionary:
	return ways.reduce(func(a: Dictionary, b: Dictionary) -> Dictionary: return b if _before(b, a) else a)


# How many of the `metres` along `line` have ground under them, for a ball that rolls there or is thrown. A wall ends the
# line and no drop comes after it.
static func ground_ahead(line: Array[Vector3], ball: PhysicsBody3D, gives := Callable()) -> float:
	var space := ball.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(line[0] + Vector3.UP * SHIN_M, line[0] + Vector3.DOWN * AIR_M, WORLD_LAYER, [ball.get_rid()])
	var hit := _solid(space, ray, gives)
	if hit.is_empty():
		return INF
	var foot := Vector3(line[0].x, hit["position"].y, line[0].z)
	var metres := 0.0
	var feet: Array[Vector2] = [Vector2(0.0, foot.y)]
	for i in range(1, line.size()):
		var way := Vector3(line[i].x - foot.x, 0.0, line[i].z - foot.z)
		var strides := maxi(1, ceili(way.length() / ROLL_STRIDE_M))
		for k in strides:
			var next := foot + way / strides
			ray.from = next + Vector3.UP * STEP_M * 2.0
			ray.to = next + Vector3.DOWN * DEEP_M
			hit = _solid(space, ray, gives)
			if not hit.is_empty():
				next.y = hit["position"].y
			ray.from = foot + Vector3.UP * SHIN_M
			ray.to = Vector3(next.x, maxf(foot.y, next.y) + SHIN_M, next.z)
			if not _solid(space, ray, gives).is_empty():
				return INF
			if hit.is_empty():
				return metres
			metres += way.length() / strides
			foot = next
			feet.append(Vector2(metres, foot.y))
			for k_back in range(2, mini(DEEP_STRIDES + 2, feet.size() + 1)):
				if feet[-k_back].y - foot.y > DEEP_M:
					return feet[-k_back].x
	return INF


# Metres of ground behind the edge a way leaves by, as the ball rolls then and as a boost throws it. INF where no drop comes.
# `strays` counts the ball that does not keep to the line.
func _ground_after(way: Dictionary, at: Vector3, middle: Vector3, strays := true) -> float:
	if not ground_on.is_valid():
		return INF
	var end: Vector3 = middle + way["spot"]
	var inside := Vector2(end.x - at.x, end.z - at.z).length()
	var metres := INF
	var rolls: Vector3 = way["rolls"].normalized()
	var ahead := [way["out"]]
	if strays:
		ahead.append_array([way["out"].rotated(Vector3.UP, STRAYS), way["out"].rotated(Vector3.UP, -STRAYS)])
	if rolls.dot(way["out"]) < cos(STRAYS):
		ahead.append(rolls)
	for on: Vector3 in ahead:
		var line: Array[Vector3] = [at, end, end + on * ROLL_ON_M]
		metres = minf(metres, float(ground_on.call(line)) - inside)
	return metres


func _leads_over(way: Dictionary, at: Vector3, middle: Vector3) -> bool:
	return _ground_after(way, at, middle) < INF


# Where no way is good, also not between the usual ones: the one with the most ground before the drop, then one that ends
# at a wall. A way that is too late goes last.
func _best_left(d: Dictionary, p: Vector3, v: Vector3, push: Callable, ways: Array, seconds: float, at: Vector3, rolls: Callable) -> Dictionary:
	if not ground_on.is_valid():
		return _soonest(ways)
	var between: Array = []
	for i in FAN:
		between.append(_timed(d, p, v, ways[0]["out"].rotated(Vector3.UP, TAU * (i + 0.5) / FAN), push))
	between = _own_edges(between)
	_mark_back(between, v, seconds)
	var free := _soonest_free(between, at, at - p, rolls)
	if not free.is_empty() and not free["back"] and free["s"] <= seconds:
		return free
	var best := {}
	var most := -INF
	for way: Dictionary in ways + between:
		# On a ridge the line itself may be good where a ball that strays from it is not.
		var ground := 0.5 * (minf(_ground_after(way, at, at - p), ROLL_ON_M) + minf(_ground_after(way, at, at - p, false), ROLL_ON_M))
		if _ends_at_wall(way, at, at - p, rolls):
			ground = minf(ground, SHORT_M)
		var worth: float = ground - (ROLL_ON_M if way["s"] > seconds else 0.0) - (2.0 * ROLL_ON_M if way["back"] else 0.0) - way["s"]
		if worth > most:
			most = worth
			best = way
	return best


# The soonest of `ways` that ends at no wall and leads over no drop, or nothing.
func _soonest_free(ways: Array, at: Vector3, middle: Vector3, rolls: Callable) -> Dictionary:
	var left := ways.duplicate()
	left.sort_custom(_before)
	for way: Dictionary in left:
		if not _ends_at_wall(way, at, middle, rolls) and not _leads_over(way, at, middle):
			return way
	return {}


func _ends_at_wall(way: Dictionary, at: Vector3, middle: Vector3, rolls: Callable) -> bool:
	if not rolls.is_valid():
		return false
	for known in _looked:
		if known[0].angle_to(way["over"]) < PI / FAN:
			return known[1]
	var walled: bool = not rolls.call(at, middle + way["spot"] + way["over"] * Tuning.RADIUS)
	_looked.append([way["over"], walled])
	return walled


static func _local(d: Dictionary, at: Vector3) -> Vector3:
	var centre: Vector3 = d.get("centre", at)
	return Vector3(at.x - centre.x, 0.0, at.z - centre.z)


static func _shortest(sides: Array) -> Dictionary:
	var best := {}
	for side: Dictionary in sides:
		if best.is_empty() or side["cost"] < best["cost"]:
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
