extends RefCounted
# The way out of one warning: where the ball is out of it soonest with the speed it has, if the player pushes that way
# from now on. How hard the keys push is the ball's own rule, asked through `push`. Two ways are told apart by their
# time, not by their length. A fast ball is not asked to turn round: a way back is taken only when every other ends at a
# wall or, up to cruise speed, when no other brings the ball out in time.
# The way changes at most once: by itself to one that is clearly quicker, or when the player clearly steers to another
# that also gets the ball out in time. A way counts only where the whole ball gets along it, past walls, posts, drops and
# machines: the line it really rolls is felt out when the way is first wanted. The shown way is felt out again each AGAIN_M
# the ball has rolled, and no further than out of the shape. One that turns out shut is left at once and never taken
# again. Other warnings do not count for the arrow, they come and go while the ball rolls and it would with them.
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
# Ground that rises more than this for each metre, over a low kerb, throws the ball back like a wall.
const STEEP := 0.75
const KERB_M := 0.1
const AIR_M := 12.0
# The ball that is sent along a way to feel it out: a little smaller than the real one and off the ground, so that a
# slope or a low kerb is no wall.
const BODY_M := 0.85
const LIFT_M := 1.3
const ROOM_M := 3.0
const AGREES := 0.3
# What is asked of a way, best first: the room behind the edge, whether it may end in another mark, whether it has to
# agree with the way another mark shows.
const WISHES := [[ROOM_M, false, true], [Tuning.RADIUS, false, true], [ROOM_M, false, false], [Tuning.RADIUS, false, false],
	[ROOM_M, true, false], [Tuning.RADIUS, true, false]]
# So much of its speed a ball keeps when it comes back off a wall.
const REBOUND := 0.65
const RIDE_STEP_S := 0.05
# A ball that is pushed along the shown way and gets nowhere for so long is held up by something: that way is shut too.
const HELD_UP_S := 0.2
const HELD_UP_MPS := 1.0
# A blow has to leave a way that is out this long before it lands.
const SPARE_S := 0.15
# A ball that rolls into the mark this long after the blow is due still meets the body, and so does one this close to it.
const LATE_S := 0.3
# One that stays in the air for longer than this after the blow is too high for it.
const OVER_IT_S := 0.4
const BRUSH_M := 0.6
# Out of the mark the ball still rolls on. One that starts from rest is boosted along the arrow, and that carries it
# ROLL_ON_M. One that rolls already goes on as it rolls then: a pilot who turns against the roll after REACTS_S needs the
# stretch of _to_stop, and with SPARE times as much ground it is as good as if no drop came.
const ROLL_ON_M := 30.0
const REACTS_S := 0.25
const BRAKES := 22.0
const SPARE := 1.6
# A ball that is turned or braked hard is out this much later than reckoned.
const TURNS_S := 0.07
# A ball slower than this counts as one that starts from rest.
const SLOW := 3.0
const ROLL_STRIDE_M := 2.0
# Ground that lies this much lower within so many strides is a drop: a ball that is thrown flies off it.
const DEEP_M := 4.0
const DEEP_STRIDES := 4
# No hand and no roll keeps to a line better than this.
const STRAYS := 0.15
# What a way that is not good costs, in metres of ground. Two ways that differ by less than TIE_M are as bad as each other.
const LATE := 5.8
const WALLED := 40.0
const BACKWARD := 200.0
const TIE_M := 0.3
const AGAIN_M := 1.0
# So many lines are looked along in one step. A first search that needs more goes on in the next steps, and the best way
# so far is shown until then. A line nobody has looked along yet counts as no ground.
const LOOKS := 12
const UNSEEN := -1000.0
# A blow that is about to begin is answered in one step, however many lines that takes.
const EVERY_LOOK := 100000
const NONE := {"dir": Vector3.ZERO, "metres": 0.0}

# ground_ahead for the ball: how many metres of ground lie on a line. Without it no drop is known.
var ground_on := Callable()
# How the ground's slope pulls the ball, level, in m/s2.
var slope := Vector3.ZERO
# How long the ball still flies, and how much of the keys' push it feels until then.
var aloft := 0.0
var air := 1.0
# The room behind the edge that is enough if it has to be.
var least := Tuning.RADIUS
# The way the pack was told to leave open when the blow was begun. It is the way out if it is still a good one.
var granted := Vector3.ZERO
# Whether another red mark lies at a spot. A way that ends in one is taken only where no other is open.
var red := Callable()
# The way another mark has just shown. One that agrees with it goes first: the arrow does not send the ball to and fro.
var led := Vector3.ZERO
# What the ball rolls out of, how it rolls, how hard it is pushed and when the blow lands, as last reckoned.
var _shape := {}
var _rolling := Vector3.ZERO
var _push := Callable()
var _due := 0.0
# The shown way, level.
var _out := Vector3.ZERO
# The ways felt out, as [the push, which way the edge faces it brings the ball over, whether it is shut, the room asked for].
var _looked: Array[Array] = []
# The ways that turned out shut, and where the ball was when the shown one was last felt out.
var _shut: Array[Vector3] = []
var _felt_at := Vector3.INF
var _held_up_since := INF
# The ground looked at, as [the push, where it leaves, whether a ball that strays counts, the metres].
var _grounds: Array[Array] = []
# How fast the ball rolls.
var _speed := 0.0
var _looks := 0
var _put_off := false
var _search := Callable()
var _changed := false
var _quicker_since := INF
var _steers_since := INF
var _reckoned := -INF


static func _small_ball() -> SphereShape3D:
	var ball := SphereShape3D.new()
	ball.radius = BODY_M
	return ball


# The shortest way out for a ball that stands still.
static func nearest(d: Dictionary, at: Vector3) -> Dictionary:
	var best := _shortest(_sides(d, _local(d, at)))
	return NONE if best.is_empty() else _way(d, at, best)


# `seconds` until the blow lands. `push` tells how hard the keys push a ball towards a way, from its speed along and
# across it. `hand` is the level way the player steers. `rolls` says whether the ball can roll from one place to another.
func pick(d: Dictionary, at: Vector3, velocity: Vector3, seconds: float, clock: float, push := Callable(),
		hand := Vector3.ZERO, rolls := Callable()) -> Dictionary:
	var p := _local(d, at)
	_looks = 0
	if _search.is_valid():
		_go_on()
	elif clock - _reckoned >= EVERY_S - 0.0001:
		var ways := _own_edges(_ways(d, p, Vector3(velocity.x, 0.0, velocity.z), push))
		if ways.is_empty():
			return NONE
		var rolling := Vector3(velocity.x, 0.0, velocity.z)
		_mark_back(ways, rolling, seconds)
		_reckon(d, rolling, push, seconds)
		var passed := minf(clock - _reckoned, EVERY_S * 2.0)
		_reckoned = clock
		if _out == Vector3.ZERO:
			_felt_at = at
			_search = _first.bind(d, p, rolling, push, ways, seconds, at, rolls)
			_go_on()
		else:
			var held := _timed(d, p, rolling, _out, push)
			held["back"] = asks_back(_out, rolling)
			var pressed := hand.dot(_out) >= STEERS_TO and rolling.length() < HELD_UP_MPS
			_held_up_since = minf(_held_up_since, clock) if pressed else INF
			var stuck := clock - _held_up_since >= HELD_UP_S
			if stuck or at.distance_to(_felt_at) >= AGAIN_M:
				_felt_at = at
				_held_up_since = INF
				_forget()
				var shut := stuck or rolls.is_valid() and not (_gets_along(held, at, at - p, rolls) and _stays_out(held, at, rolls))
				if shut:
					_shut.append(_out)
				if shut or _ground_after(held, at, at - p) < _to_stop(held):
					var good := _good(d, p, rolling, push, ways, seconds, at, rolls)
					if not good.is_empty():
						_changed = true
						_out = good["out"]
						return {"dir": _out, "metres": _run_out(d, p, _out)}
			_weigh(ways, held, seconds, clock, passed, hand,
				func(some: Array) -> Dictionary: return _safest(some, INF, at, at - p, rolls))
	return {"dir": _out, "metres": _run_out(d, p, _out)}


# One step of the first search. The arrow changes only when the search is at its end.
func _go_on() -> void:
	_put_off = false
	var best: Dictionary = _search.call()
	if _out == Vector3.ZERO or not _put_off:
		_out = best["out"]
	if not _put_off:
		_search = Callable()


func _may_look() -> bool:
	_put_off = _put_off or _looks >= LOOKS
	_looks += 1
	return _looks <= LOOKS


# The way out that a blow into this shape in `seconds` leaves the ball, with the speed it has and without turning round, as
# {"open": bool, "out": Vector3}. `out` is ZERO for a ball that never comes into the shape. Fill in `slope`, `aloft`, `air`
# and `led` first. `side` is the side the pack leaves open. A ball that is not in the shape yet is taken to roll on. One
# that something stops or throws back on its way there, or that lies so close to the edge that the body brushes it, has
# no way out that could be shown in time.
func opens(d: Dictionary, at: Vector3, velocity: Vector3, seconds: float, push: Callable, rolls: Callable, side := Vector3.ZERO) -> Dictionary:
	var walls := _walls(d) if d["form"] == "lane" else _spokes(d)
	var rolling := Vector3(velocity.x, 0.0, velocity.z)
	var shut := {"open": false, "out": Vector3.ZERO}
	if aloft > 0.0:
		# A ball in the air is shown nothing and can do little until it is down.
		var flown := minf(aloft, maxf(seconds, 0.0))
		at += rolling * flown
		seconds -= flown
		aloft -= flown
		if aloft > OVER_IT_S:
			return {"open": true, "out": Vector3.ZERO}
		aloft = 0.0
	least = Tuning.RADIUS + BRUSH_M
	while _edge_past(d, walls, _local(d, at)) != Vector3.ZERO:
		if seconds <= -LATE_S or rolling.length() <= 0.5:
			var p := _local(d, at)
			return {"open": _edge_past(d, walls, p - _edge_past(d, walls, p) * BRUSH_M) != Vector3.ZERO, "out": Vector3.ZERO}
		if rolls.is_valid() and not rolls.call(at, at + rolling * STEP_S):
			return shut
		at += rolling * STEP_S
		rolling += slope * STEP_S
		seconds -= STEP_S
	if side != Vector3.ZERO:
		keep(side, d, at, rolling, push, rolls)
	var p := _local(d, at)
	_reckon(d, rolling, push, seconds)
	var in_time := seconds - SPARE_S
	if _out != Vector3.ZERO:
		var kept := _timed(d, p, rolling, _out, push)
		if kept["s"] <= in_time and _stays_out(kept, at, rolls):
			return {"open": true, "out": _out}
	var ways := _own_edges(_ways(d, p, rolling, push))
	_mark_back(ways, rolling, seconds)
	_looks = -EVERY_LOOK
	var free := _good(d, p, rolling, push, ways, in_time, at, rolls)
	if free.is_empty() or free["back"] or free["s"] > in_time or led != Vector3.ZERO and free["out"].dot(led) < AGREES:
		return shut
	return {"open": true, "out": free["out"]}


# Where a ball that is pushed `out` for so long has got to, and how fast it is then. One at rest starts with a leap,
# unless the keys are `held` already.
static func pushed(at: Vector3, velocity: Vector3, out: Vector3, seconds: float, push: Callable, held := false) -> Array[Vector3]:
	var v := Vector3(velocity.x, 0.0, velocity.z)
	if v.length() <= Tuning.BANK_REST * CRUISE and not held:
		v = out * CRUISE * float(Tuning.BANK_DEFAULT["ratio"])
	while seconds > 0.0:
		var dt := minf(STEP_S, seconds)
		var along := v.dot(out)
		var pushes: float = push.call(along, (v - out * along).length()) if push.is_valid() else PLAIN_PUSH
		at += (v + out * 0.5 * pushes * dt) * dt
		v += out * pushes * dt
		seconds -= dt
	return [at, v]


# Before the first pick: the way the player is shown already (the side the pack leaves open round a stopped ball) stays the
# way out where no other is sooner, as for a ball that lies in the middle, and where it ends at no wall
# and leads over no drop.
func keep(open: Vector3, d: Dictionary, at: Vector3, velocity: Vector3, push: Callable, rolls: Callable) -> void:
	if open == Vector3.ZERO or _out != Vector3.ZERO:
		return
	var p := _local(d, at)
	var rolling := Vector3(velocity.x, 0.0, velocity.z)
	_reckon(d, rolling, push, 0.0)
	_looks = 0
	var held := _timed(d, p, rolling, open, push)
	var quicker := _own_edges(_ways(d, p, rolling, push)).any(func(way: Dictionary) -> bool: return held["s"] - way["s"] > TIE_S)
	if not quicker and open.dot(held["over"]) >= OWN_EDGE and not _ends_at_wall(held, at, at - p, rolls) and _ground_after(held, at, at - p) == INF:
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


# The ways to compare, as {out, s, spot, over, rolls, via}: pushed `out` from now on, the ball leaves the shape after `s` seconds
# at `spot`, over an edge that faces `over`. That edge may lie to the side when the ball drifts.
func _ways(d: Dictionary, p: Vector3, v: Vector3, push: Callable) -> Array:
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


func _timed(d: Dictionary, p: Vector3, v: Vector3, out: Vector3, push: Callable) -> Dictionary:
	var along := v.dot(out)
	var over := v - out * along
	var across := over.length()
	var walls := _walls(d) if d["form"] == "lane" else _spokes(d)
	var at := p
	var t := 0.0
	var via: Array[Vector3] = []
	while t < LOOK_S:
		var pushes: float = (push.call(along, across) if push.is_valid() else PLAIN_PUSH) * (air if t < aloft else 1.0)
		var next := at + (over + out * (along + 0.5 * pushes * STEP_S)) * STEP_S
		var facing := _edge_past(d, walls, next)
		if facing != Vector3.ZERO:
			var step := next - at
			var share := minf(1.0, _run_out(d, at, step.normalized()) / maxf(step.length(), 0.001))
			return {"out": out, "s": t + STEP_S * share, "spot": at + step * share, "over": facing, "via": via, "rolls": over + out * along}
		along += (pushes + slope.dot(out)) * STEP_S
		over += (slope - out * slope.dot(out)) * STEP_S
		at = next
		if at.distance_to(p if via.is_empty() else via[-1]) >= ROLL_STRIDE_M:
			via.append(at)
		t += STEP_S
	return {"out": out, "s": LOOK_S + _run_out(d, at, out) * 0.1, "spot": at, "over": out, "via": via, "rolls": over + out * along}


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
	var shape := _small_ball()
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
		if next.y - foot.y > way.length() / strides * STEEP + KERB_M or not _passes(space, foot, next, ball, gives, i == 0, shape):
			return false
		foot = next
	return true


# Whether the whole ball gets from one foot to the next. At the start it may lean on a bank or a wall already: there only
# what stands across its middle counts.
static func _passes(space: PhysicsDirectSpaceState3D, foot: Vector3, next: Vector3, ball: PhysicsBody3D, gives: Callable, first: bool, shape: SphereShape3D) -> bool:
	var body := PhysicsShapeQueryParameters3D.new()
	body.shape = shape
	body.transform.origin = foot + Vector3.UP * LIFT_M
	body.motion = next - foot
	body.collision_mask = WORLD_LAYER
	body.exclude = [ball.get_rid()]
	while true:
		var gets := space.cast_motion(body)
		if gets.is_empty() or gets[1] >= 1.0:
			return true
		if first and gets[1] <= 0.0:
			var ray := PhysicsRayQueryParameters3D.create(foot + Vector3.UP * SHIN_M, next + Vector3.UP * SHIN_M, WORLD_LAYER, body.exclude)
			return _solid(space, ray, gives).is_empty()
		if not gives.is_valid():
			return false
		var there := PhysicsShapeQueryParameters3D.new()
		there.shape = shape
		there.transform.origin = body.transform.origin + body.motion * gets[1]
		there.collision_mask = WORLD_LAYER
		there.exclude = body.exclude
		var met := space.get_rest_info(there)
		if met.is_empty() or not gives.call(instance_from_id(met["collider_id"])):
			return false
		body.exclude = body.exclude + [met["rid"]]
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
# A ball that strays a little from the line counts too, except on a ridge that has no other way.
func _ground_after(way: Dictionary, at: Vector3, middle: Vector3, strays := true) -> float:
	if not ground_on.is_valid():
		return INF
	var out: Vector3 = way["out"]
	for known in _grounds:
		if known[0] == out and known[1] == way["spot"] and known[2] == strays:
			return known[3]
	var metres := _ground_after(way, at, middle, false) if strays else INF
	if metres == UNSEEN:
		return UNSEEN
	var end: Vector3 = middle + way["spot"]
	var on: Vector3 = way["rolls"].normalized() if _speed > SLOW else out
	var reach := _to_stop(way) * SPARE if _speed > SLOW else ROLL_ON_M
	if not strays:
		if not _may_look():
			return UNSEEN
		var line: Array[Vector3] = [at]
		var inside := 0.0
		for spot: Vector3 in way["via"] + [way["spot"]]:
			line.append(middle + spot)
			inside += Vector2(line[-1].x - line[-2].x, line[-1].z - line[-2].z).length()
		line.append(end + on * reach)
		metres = float(ground_on.call(line)) - inside
	elif metres >= _to_stop(way):
		for aside: float in [STRAYS, -STRAYS]:
			if not _may_look():
				return metres
			var line: Array[Vector3] = [end, end + on.rotated(Vector3.UP, aside) * reach]
			metres = minf(metres, ground_on.call(line))
	_grounds.append([out, way["spot"], strays, metres])
	return metres


# How far a ball still rolls behind the edge until its pilot has stopped it.
static func _to_stop(way: Dictionary) -> float:
	var speed: float = way["rolls"].length()
	return speed * REACTS_S + speed * speed / (2.0 * BRAKES) + Tuning.RADIUS


func _forget() -> void:
	_looked.clear()
	_grounds.clear()


# Of the ways that are out in time, end at no wall and leave the ball enough ground to stop: the soonest without a drop,
# else the one with the most ground. Nothing where there is none. Ways `back` against a fast roll only where asked for.
func _safest(ways: Array, seconds: float, at: Vector3, middle: Vector3, rolls: Callable, back := false,
		room := Tuning.RADIUS, in_red := true) -> Dictionary:
	var left := ways.filter(func(way: Dictionary) -> bool:
		return (back or not way["back"]) and way["s"] <= seconds and (in_red or not red.call(middle + way["spot"] + way["over"])))
	left.sort_custom(_before)
	var best := {}
	var most := 0.0
	for way: Dictionary in left:
		var ground := _ground_after(way, at, middle)
		if ground < _to_stop(way) or ground <= most or _ends_at_wall(way, at, middle, rolls, room):
			continue
		most = ground
		best = way
		if ground == INF:
			break
	return best


# The way for the first arrow. What the blow was allowed for goes first, while it is still good. Where nothing is good it is
# still better than the least bad way: there too little ground costs its metres, and being late costs LATE.
func _first(d: Dictionary, p: Vector3, v: Vector3, push: Callable, ways: Array, seconds: float, at: Vector3, rolls: Callable) -> Dictionary:
	if granted != Vector3.ZERO:
		var told := _timed(d, p, v, granted, push)
		told["back"] = false
		if not _safest([told], seconds, at, at - p, rolls).is_empty():
			return told
	var good := _good(d, p, v, push, ways, seconds, at, rolls)
	if not good.is_empty():
		return good
	if granted != Vector3.ZERO:
		return {"out": granted}
	if not ground_on.is_valid():
		return _soonest(ways)
	var best := {}
	var lowest := INF
	for way: Dictionary in ways + _fan(d, p, v, push, ways, seconds):
		var cost: float = way["s"]
		if way["s"] > seconds - TURNS_S:
			cost += LATE
		if way["back"] and _speed > CRUISE:
			cost += BACKWARD
		# The usual ways come first, and one between them has to be better, not only as good.
		if cost < lowest - TIE_M:
			cost += maxf(0.0, _to_stop(way) - _ground_after(way, at, at - p, false))
		if cost < lowest - TIE_M and _ends_at_wall(way, at, at - p, rolls):
			cost += WALLED
		if cost < lowest - TIE_M:
			lowest = cost
			best = way
	return best


# A way that is open, in time and with ground to stop, or nothing. Where the usual ones are not good, the ones between them
# are tried too. Only where no way on is good, and up to cruise speed, a ball is sent back or aslant against its roll. Where
# every way is late, the safest of them. One with room behind the edge goes before one that ends close to a wall: a fast ball
# comes back off it into the shape.
func _good(d: Dictionary, p: Vector3, v: Vector3, push: Callable, ways: Array, seconds: float, at: Vector3, rolls: Callable) -> Dictionary:
	if not ground_on.is_valid() and not rolls.is_valid():
		return _soonest_free(ways, at, at - p, rolls)
	var fan := _fan(d, p, v, push, ways, seconds)
	var between := _own_edges(fan)
	var late := not (ways + fan).any(func(way: Dictionary) -> bool: return way["s"] <= seconds)
	for wish: Array in WISHES:
		if wish[2] and led == Vector3.ZERO or not wish[1] and not red.is_valid():
			continue
		var agree := func(way: Dictionary) -> bool: return not wish[2] or way["out"].dot(led) >= AGREES
		var room := maxf(wish[0], least)
		var good := _safest(ways.filter(agree), seconds, at, at - p, rolls, false, room, wish[1])
		if not good.is_empty() and _ground_after(good, at, at - p) == INF:
			return good
		var other := _safest(between.filter(agree), seconds, at, at - p, rolls, false, room, wish[1])
		if good.is_empty() or not other.is_empty() and _ground_after(other, at, at - p) > _ground_after(good, at, at - p):
			good = other
		if good.is_empty() and _speed <= CRUISE:
			good = _safest((ways + fan).filter(agree), seconds - TURNS_S, at, at - p, rolls, true, room, wish[1])
		if good.is_empty() and late:
			good = _safest((ways + fan).filter(agree), INF, at, at - p, rolls, false, room, wish[1])
		if not good.is_empty():
			return good
	return {}


func _fan(d: Dictionary, p: Vector3, v: Vector3, push: Callable, ways: Array, seconds: float) -> Array:
	var fan: Array = []
	for i in FAN * 2:
		fan.append(_timed(d, p, v, ways[0]["out"].rotated(Vector3.UP, TAU * (i + 0.5) / FAN * 0.5), push))
	_mark_back(fan, v, seconds)
	return fan


# The soonest of `ways` that ends at no wall, or nothing.
func _soonest_free(ways: Array, at: Vector3, middle: Vector3, rolls: Callable) -> Dictionary:
	var left := ways.duplicate()
	left.sort_custom(_before)
	for way: Dictionary in left:
		if not _ends_at_wall(way, at, middle, rolls):
			return way
	return {}


func _ends_at_wall(way: Dictionary, at: Vector3, middle: Vector3, rolls: Callable, room := Tuning.RADIUS) -> bool:
	if not rolls.is_valid():
		return false
	if _shut.any(func(out: Vector3) -> bool: return out.angle_to(way["out"]) < PI / FAN):
		return true
	for known in _looked:
		if known[3] == room and known[0].angle_to(way["out"]) < PI / FAN * 0.5 and known[1].angle_to(way["over"]) < PI / FAN:
			return known[2]
	if not _may_look():
		return true
	var walled: bool = not _gets_along(way, at, middle, rolls, way["over"] * room) or not _stays_out(way, at, rolls)
	_looked.append([way["out"], way["over"], walled, room])
	return walled


func _reckon(d: Dictionary, rolling: Vector3, push: Callable, seconds: float) -> void:
	_shape = d
	_rolling = rolling
	_speed = rolling.length()
	_push = push
	_due = seconds


# Whether a ball that is pushed that way until it is out, and then rolls on, stays out until the blow lands. One at
# rest starts with a leap, and off a wall behind the edge it may come back.
func _stays_out(way: Dictionary, at: Vector3, rolls: Callable) -> bool:
	var walls := _walls(_shape) if _shape["form"] == "lane" else _spokes(_shape)
	var out: Vector3 = way["out"]
	var v := _rolling
	if aloft <= 0.0 and v.length() <= Tuning.BANK_REST * CRUISE and _push.is_valid() and led == Vector3.ZERO:
		v = out * CRUISE * float(Tuning.BANK_DEFAULT["ratio"])
	var inside := true
	var t := 0.0
	var ends: float = maxf(_due, way["s"] + 2.0 * STEP_S)
	while t < ends:
		if inside:
			var along := v.dot(out)
			v += out * (_push.call(along, (v - out * along).length()) if _push.is_valid() else PLAIN_PUSH) * (air if t < aloft else 1.0) * RIDE_STEP_S
		v += slope * RIDE_STEP_S
		var next := at + v * RIDE_STEP_S
		if v.length() > HELD_UP_MPS and not rolls.call(at, next + v.normalized() * Tuning.RADIUS):
			v *= -REBOUND
		else:
			at = next
		var was_inside := inside
		inside = _edge_past(_shape, walls, _local(_shape, at)) == Vector3.ZERO
		if inside and not was_inside:
			return false
		t += RIDE_STEP_S
	return not inside


# Whether the ball can roll the whole line of a way, and `on` past its end.
static func _gets_along(way: Dictionary, at: Vector3, middle: Vector3, rolls: Callable, on := Vector3.ZERO) -> bool:
	var from := at
	for spot: Vector3 in way["via"] + [way["spot"] + on]:
		if not rolls.call(from, middle + spot):
			return false
		from = middle + spot
	return true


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
