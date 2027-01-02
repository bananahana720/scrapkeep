extends RefCounted

# What the hand calls down on a ball that comes for the bolt and then carries it to its post: phrases of strikes, the
# same ones every time for the pieces it has left. The first call on a ball that has just taken the bolt is always the
# charge jar on a wire: shoot it while it hangs, and the rest of the phrase never comes and the bolt burns afresh.
# The strikes say where the ball will be if it does nothing. Nothing falls where the bolt lies or belongs.

signal struck(at: Vector3)
# The hand begins a call: which one, and how long ago.
signal called(what: int, since: float)
# A shot broke the jar, and its charge jumps to the bolt on the ball.
signal fed(from: Vector3, to: Vector3)

const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Look := preload("res://src/combat/pit_hoist_look.gd")
const Ballast := preload("res://src/combat/island_ballast.gd")
const Mind := preload("res://src/combat/warden_mind.gd")
const LoosePaint := preload("res://src/core/loose_paint.gd")
const HungLoad := preload("res://src/combat/hung_load.gd")
const Parts := preload("res://src/world/crown_parts.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const Hand := preload("res://src/combat/warden.gd")
const Strike := preload("res://src/world/events/carried_strike.gd")
const GameEvents := preload("res://src/core/game_events.gd")

const RADIUS := 5.0
const REACH := 3.0
const BESIDE := 2.0 * RADIUS - 0.5
const WARN := 1.2
# The hand moves this long before the marks it calls appear.
const TELL_S := 0.4
const QUIET_S := 2.4
# How far from the middle of a post or of the spire a strike keeps, so the last stretch in is the ball's own.
const HOME_M := 19.0
const SPIRE_M := 22.0
# Calls. A gate leaves the ball's own line free, a sweep closes it and both its sides.
const POINT := 1
const GATE := 2
const SWEEP := 3
const JAR := 4
const POINTS := "hand_points"
const CLOSES := "hand_closes"
const SWEEPS := "hand_sweeps"
const CALLS_JAR := "hand_calls_jar"
# Seconds to the next call, then the call, by the pieces the hand has left. The first piece teaches the jar.
const FETCH := {
	4: [],
	3: [[0.9, POINT], [0.0, GATE]],
	2: [[0.9, POINT], [0.9, SWEEP], [0.0, GATE]],
	1: [[0.8, GATE], [0.8, SWEEP], [0.0, POINT]],
}
const CARRY := {
	4: [[1.3, JAR], [0.0, POINT]],
	3: [[1.2, JAR], [0.9, POINT], [0.0, GATE]],
	2: [[1.2, JAR], [0.9, SWEEP], [0.0, GATE]],
	1: [[1.1, JAR], [0.8, GATE], [0.0, SWEEP]],
}
# It is larger than the jars on the ground, to be hit from the far end of its wire. Half its height is where its middle
# is once it is down.
const JAR_SCALE := 1.5
const JAR_SITS := 2.0 * JAR_SCALE
# The bucket's cream targets fit round the jar at this scale.
const TARGETS := 0.93
# The strikes round the place the hand gets up from: one behind the ball that reaches over the middle, one on each side.
const BEHIND := 3.0
# The jar hangs this far aside at most, and the line of sight to it passes the post at this distance.
const WIDE_M := 15.0
const CLEAR_M := 3.5
const LENS_M := 10.0
const SIGHTS := 12
const ROUND_HIM := 7.5
# A strike whose edge comes this near to where the ball will be is one to warn of.
const COMES_NEAR := 3.0

var strikes: Array[Dictionary] = []
var landed := 0
var hits := 0
var jars_shot := 0
# A ball rammed the hand while it lay: it calls nothing until the ball has the next bolt.
var dazed := false

var _hand: Hand
var _plates: Mesh
var _wire: Mesh
var _wire_paint: Material
var _bolt: Strike
var _keep_off: Array[Vector3] = []
var _post := Vector3.INF
var _calls: Array = []
var _call := 0
var _wait := 0.0
var _told := false


func _init(hand: Hand, bolt: Strike) -> void:
	_hand = hand
	_bolt = bolt


func _ball() -> Vector3:
	var roller: Object = _hand.target
	var at: Vector3 = roller.call("shown_position")
	return at


func _run() -> Vector3:
	var roller: Object = _hand.target
	var run: Vector3 = roller.call("planar_velocity")
	return run


# The ball comes for the bolt that lies at `source`. True when the hand has something to say to that.
func fetch(source: Vector3, home: Vector3, spire: Vector3) -> bool:
	var calls: Array = FETCH[_left()]
	if dazed:
		return false
	if not calls.is_empty() and not is_same(calls, _calls):
		_begin(calls, [source, home, spire])
	return not calls.is_empty()


# The ball has the bolt. `home` is the place that waits for it, `spire` the middle of the bowl, `post` where it was taken.
func carry(home: Vector3, spire: Vector3, post := Vector3.INF) -> void:
	dazed = false
	_post = post
	_begin(CARRY[_left()], [home, home, spire])


func _begin(calls: Array, keep_off: Array[Vector3]) -> void:
	_calls = calls
	_keep_off = keep_off
	_call = 0
	_wait = TELL_S
	_told = false


func _left() -> int:
	return clampi(_hand.chunks_left(), 1, 4)


# The hand gets up from `at`: strikes come down round it. The way straight on is free, staying is not.
func shut(at: Vector3) -> void:
	var run := _run()
	var ahead := run.normalized() if run.length() > 0.1 else Vector3.FORWARD
	# With no call running the next bolt has no place yet, and the last one's place is of no more use. A ball that has
	# the bolt already keeps its places free, and the calls go on with them.
	if _calls.is_empty():
		_keep_off = []
	for k in 3:
		_mark(at - ahead.rotated(Vector3.UP, TAU * k / 3.0) * (ROUND_HIM if k > 0 else BEHIND), WARN)


# Whether the hand lies open to a ram.
func open() -> bool:
	return _hand.staggered()


# The hand is on its way down or down, and the ball is this near.
func lies_near(metres: float) -> bool:
	var mind: Mind = _hand.mount_driver
	return mind.phase in ["knocked", "down"] and (_ball() - _hand.global_position).slide(Vector3.UP).length() < metres


# He has nothing more to call. What is on its way still comes.
func hush() -> void:
	_calls = []


# The bolt is home or lost: what is still on its way does not come any more.
func clear() -> void:
	hush()
	for strike: Dictionary in strikes:
		_drop(strike)
	strikes.clear()


# In the middle of a phrase, in the quiet after it, or with a strike still on its way.
func calling() -> bool:
	return not _calls.is_empty() or not strikes.is_empty()


# The jar within a player's reach, or an empty dictionary.
func hanging() -> Dictionary:
	for strike: Dictionary in strikes:
		if strike["jar"] != null:
			var jar: Node3D = strike["jar"]
			return {"at": jar.global_position, "age": strike["age"]}
	return {}


# The next strike that lands on the ball if it rolls on, or else the next one that comes near it, and how far its mark
# has filled. Empty while none does.
func coming_blow() -> Dictionary:
	var next := {}
	var soonest := INF
	var next_hits := false
	var ball := _ball()
	var run := _run()
	for strike: Dictionary in strikes:
		var warn: float = strike["warn"]
		var age: float = strike["age"]
		var at: Vector3 = strike["at"]
		var left := warn - age
		var miss := (ball + run * left - at).slide(Vector3.UP).length()
		var on_it := miss < RADIUS
		if miss >= RADIUS + COMES_NEAR or (next_hits and not on_it):
			continue
		if left < soonest or (on_it and not next_hits):
			soonest = left
			next_hits = on_it
			next = {"at": at, "share": clampf(age / warn, 0.0, 1.0)}
	return next


# A player's shot from one point to another. One that passes the jar breaks it up there.
func shot(weapon: String, from: Vector3, to: Vector3) -> void:
	for strike: Dictionary in strikes:
		if strike["jar"] == null:
			continue
		var jar: Node3D = strike["jar"]
		var jar_at := jar.global_position
		if HungLoad.struck(jar_at, from, to, weapon):
			jars_shot += 1
			clear()
			_bolt.refill()
			fed.emit(jar_at, _ball())
			return


func step(delta: float) -> void:
	for strike: Dictionary in strikes.duplicate():
		_step_strike(strike, delta)
	if _calls.is_empty():
		return
	# He calls from a post only: nobody can read a hand in flight.
	var mind: Mind = _hand.mount_driver
	_wait -= delta
	if not _told and mind.flying():
		_wait = maxf(_wait, TELL_S + delta)
	var row: Array = _calls[_call]
	var what: int = row[1]
	if not _told and _wait <= TELL_S and what == JAR and not _has_room(_ball() + _run() * TELL_S):
		# So near the end of the way no place is left for a jar. It is not called, and the next call comes in its time.
		_call += 1
		_wait = row[0]
		return
	if not _told and _wait <= TELL_S:
		_told = true
		called.emit(what, TELL_S - _wait)
		_say(what)
	if _wait > 0.0:
		return
	_told = false
	_loose(what)
	_call += 1
	_wait = row[0]
	if _call == _calls.size():
		_call = 0
		_wait = QUIET_S


# Every call has a sound of its own, from the hand.
func _say(what: int) -> void:
	var crew: Object = _hand.fleet
	if crew == null:
		return
	var at := _hand.global_position
	var events: GameEvents = crew.call("events")
	match what:
		POINT:
			events.world_fact.emit(POINTS, at)
		GATE:
			events.world_fact.emit(CLOSES, at)
		SWEEP:
			events.world_fact.emit(SWEEPS, at)
		JAR:
			events.world_fact.emit(CALLS_JAR, at)


func _loose(what: int) -> void:
	var ball := _ball()
	var run := _run()
	var ahead := run.normalized() if run.length() > 0.1 else (_keep_off[1] - ball).slide(Vector3.UP).normalized()
	var across := ahead.cross(Vector3.UP) * BESIDE
	if what == JAR:
		_mark(_in_sight(ball, run), HungLoad.WARN, true)
		return
	var aim := ball + run * WARN
	if what != GATE:
		_mark(aim, WARN)
	if what != POINT:
		_mark(aim + across, WARN)
		_mark(aim - across, WARN)


# Where the jar hangs: beside the way home, at the first place the post with the bolt does not hide while the ball rolls
# past it. A lens this far behind the ball looks at it.
func _in_sight(ball: Vector3, run: Vector3) -> Vector3:
	var places := HungLoad.places(ball, _keep_off[1], RADIUS + 1.0, WIDE_M)
	var free := places.filter(func(place: Vector3) -> bool: return not _kept_off(place))
	var best: Vector3 = places[0] if free.is_empty() else free[0]
	if not _post.is_finite():
		return best
	var most := -1.0
	var post := Vector2(_post.x, _post.z)
	for place: Vector3 in free:
		var room := INF
		for sight: int in SIGHTS:
			var lens := ball + run * (HungLoad.WARN * sight / SIGHTS) - run.normalized() * LENS_M
			# Once the lens is at the post itself, nothing stands between.
			if Vector2(lens.x, lens.z).distance_to(post) < CLEAR_M:
				continue
			var past := Geometry2D.get_closest_point_to_segment(post, Vector2(lens.x, lens.z), Vector2(place.x, place.z))
			room = minf(room, past.distance_to(post))
		if room >= CLEAR_M:
			return place
		if room > most:
			most = room
			best = place
	return best


# Whether a jar can hang anywhere for a ball that is there.
func _has_room(ball: Vector3) -> bool:
	return not HungLoad.places(ball, _keep_off[1], RADIUS + 1.0, WIDE_M).all(_kept_off)


# Nothing comes down where the bolt lies or goes, nor at the spire.
func _kept_off(at: Vector3) -> bool:
	for i in _keep_off.size():
		if (at - _keep_off[i]).slide(Vector3.UP).length() < (SPIRE_M if i == 2 else HOME_M):
			return true
	return false


func _mark(at: Vector3, warn: float, hung := false) -> void:
	if _kept_off(at):
		return
	var ground: Object = _hand.terrain
	at.y = ground.call("height", at.x, at.z)
	var ring: Telegraph = Telegraph.secondary_ring(_hand.world_root, _hand.terrain, Threat.Type.INSTANT, at, RADIUS, warn, REACH)
	ring.struck_by = _hand.kind
	strikes.append({"at": at, "age": 0.0, "warn": warn, "ring": ring, "jar": _make_jar(at) if hung else null})


func _make_jar(at: Vector3) -> Node3D:
	var jar := Node3D.new()
	_hand.world_root.add_child(jar)
	jar.global_position = at + Vector3.UP * HungLoad.FROM_M
	if not AppShell.headless():
		dress_jar(jar)
	return jar


# All that is drawn of a jar.
func dress_jar(jar: Node3D) -> void:
	_fill_jar(jar)
	var wire := Look.view(_wire, _wire_paint)
	wire.name = "Rope"
	jar.add_child(wire)
	HungLoad.dress(jar)


# While the place is built: the paints of a jar near the lens are made now and not with the first throw.
func ready_jar(parent: Node3D) -> void:
	if AppShell.headless():
		return
	var jar := Node3D.new()
	_fill_jar(jar)
	LoosePaint.prepare(jar, parent)
	jar.free()
	# The rope's paint is its own and never copied, so it stands by itself.
	var wire := Look.view(_wire, _wire_paint)
	wire.name = "RopeAhead"
	wire.visible = false
	parent.add_child(wire)


func _fill_jar(jar: Node3D) -> void:
	var glass := Parts.centred("charge_jar", JAR_SITS / JAR_SCALE)
	glass.scale = Vector3.ONE * JAR_SCALE
	jar.add_child(glass)
	# Every jar shares them, so that no throw makes a paint of its own.
	if _plates == null:
		_plates = Look.bucket_plates()
		_wire = Look.hang_rope_mesh()
		_wire_paint = Ballast.scanned("w1_mooring_rope", 0.0, Look.HANG_ROPE)
	var targets := Look.view(_plates, null)
	targets.scale = Vector3.ONE * TARGETS
	jar.add_child(targets)


func _step_strike(strike: Dictionary, delta: float) -> void:
	var age: float = strike["age"] + delta
	strike["age"] = age
	var share := clampf(age / float(strike["warn"]), 0.0, 1.0)
	var ring: Telegraph = strike["ring"]
	ring.set_progress(share)
	if strike["jar"] != null:
		var jar: Node3D = strike["jar"]
		var at: Vector3 = strike["at"]
		HungLoad.pose(jar, at + Vector3.UP * JAR_SITS, share, JAR_SITS)
		if share >= HungLoad.LETS_GO:
			HungLoad.free_rope(jar)
	if share < 1.0:
		return
	landed += 1
	if ring.contains(_ball()):
		_hand.landed_attack = "pulse"
		if _hand.deal_big_hit(Vector3.UP * 4.0):
			hits += 1
		_hand.landed_attack = ""
	_drop(strike)
	strikes.erase(strike)
	struck.emit(strike["at"])


func _drop(strike: Dictionary) -> void:
	if is_instance_valid(strike["jar"]):
		var jar: Node3D = strike["jar"]
		HungLoad.free_rope(jar)
	for key: String in ["ring", "jar"]:
		if is_instance_valid(strike[key]):
			var node: Node3D = strike[key]
			node.queue_free()
