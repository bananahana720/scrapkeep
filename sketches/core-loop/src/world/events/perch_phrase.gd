extends RefCounted

# What the hand calls down on a ball that comes for the bolt and then carries it to its post: phrases of strikes, the
# same ones every time for the pieces it has left. The first call on a ball that has just taken the bolt is always the
# charge jar on a wire: shoot it while it hangs, and the rest of the phrase never comes and the bolt burns afresh.
# The strikes say where the ball will be if it does nothing. Nothing falls where the bolt lies or belongs.

signal struck(at: Vector3)
# The hand begins a call: which one, and how long ago.
signal called(what: int, since: float)
# A shot broke the jar, and its charge jumps to the bolt on the ball.
signal fed(from: Vector3)

const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Look := preload("res://src/combat/pit_hoist_look.gd")
const Parts := preload("res://src/world/crown_parts.gd")
const AppShell := preload("res://src/core/app_shell.gd")

const RADIUS := 5.0
const REACH := 3.0
const BESIDE := 2.0 * RADIUS - 0.5
const WARN := 1.2
# The hand moves this long before the marks it calls appear.
const TELL_S := 0.4
const QUIET_S := 3.0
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
	4: [[1.2, JAR], [0.0, POINT]],
	3: [[1.0, JAR], [0.0, POINT]],
	2: [[0.9, JAR], [0.9, SWEEP], [0.0, GATE]],
	1: [[0.8, JAR], [0.8, GATE], [0.0, SWEEP]],
}
# The jar drops to its height, jerks on its wire, hangs there and is let go. The shares are of its warning.
const JAR_WARN := 1.5
const JAR_FROM_M := 30.0
const HANGS_M := 9.0
const HANGS_FROM := 0.24
const HANGS_TO := 0.62
const JERK_M := 1.2
const SHOT_REACH := 3.0
const JAR_SITS := 2.0

var strikes: Array[Dictionary] = []
var landed := 0
var hits := 0
var jars_shot := 0

var _hand
var _carry
var _keep_off: Array[Vector3] = []
var _calls: Array = []
var _call := 0
var _wait := 0.0
var _told := false


func _init(hand, carry) -> void:
	_hand = hand
	_carry = carry


# The ball comes for the bolt that lies at `source`. True when the hand has something to say to that.
func fetch(source: Vector3, home: Vector3, spire: Vector3) -> bool:
	var calls: Array = FETCH[_left()]
	if not calls.is_empty() and not is_same(calls, _calls):
		_begin(calls, [source, home, spire])
	return not calls.is_empty()


# The ball has the bolt. `home` is the place that waits for it, `spire` the middle of the bowl.
func carry(home: Vector3, spire: Vector3) -> void:
	_begin(CARRY[_left()], [home, home, spire])


func _begin(calls: Array, keep_off: Array[Vector3]) -> void:
	_calls = calls
	_keep_off = keep_off
	_call = 0
	_wait = TELL_S
	_told = false


func _left() -> int:
	return clampi(_hand.chunks_left(), 1, 4)


# He has nothing more to call. What is on its way still comes.
func hush() -> void:
	_calls = []


# The bolt is home or lost: what is still on its way does not come any more.
func clear() -> void:
	hush()
	for strike in strikes:
		_drop(strike)
	strikes.clear()


# In the middle of a phrase, in the quiet after it, or with a strike still on its way.
func calling() -> bool:
	return not _calls.is_empty() or not strikes.is_empty()


# The jar within a player's reach, or an empty dictionary.
func hanging() -> Dictionary:
	for strike in strikes:
		if strike["jar"] != null:
			var jar: Node3D = strike["jar"]
			return {"at": jar.global_position, "age": strike["age"]}
	return {}


# A player's shot from one point to another. One that passes the jar breaks it up there.
func shot(_weapon: String, from: Vector3, to: Vector3) -> void:
	for strike in strikes:
		if strike["jar"] == null:
			continue
		var jar: Node3D = strike["jar"]
		var jar_at := jar.global_position
		if Geometry3D.get_closest_point_to_segment(jar_at, from, to).distance_to(jar_at) <= SHOT_REACH:
			jars_shot += 1
			clear()
			_carry.refill()
			fed.emit(jar_at)
			return


func step(delta: float) -> void:
	for strike in strikes.duplicate():
		_step_strike(strike, delta)
	if _calls.is_empty():
		return
	_wait -= delta
	var row: Array = _calls[_call]
	var what: int = row[1]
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
	if _hand.fleet == null:
		return
	var at: Vector3 = _hand.global_position
	match what:
		POINT:
			_hand.fleet.events().world_fact.emit(POINTS, at)
		GATE:
			_hand.fleet.events().world_fact.emit(CLOSES, at)
		SWEEP:
			_hand.fleet.events().world_fact.emit(SWEEPS, at)
		JAR:
			_hand.fleet.events().world_fact.emit(CALLS_JAR, at)


func _loose(what: int) -> void:
	var ball: Vector3 = _hand.target.shown_position()
	var run: Vector3 = _hand.target.planar_velocity()
	var ahead := run.normalized() if run.length() > 0.1 else (_keep_off[1] - ball).slide(Vector3.UP).normalized()
	var across := ahead.cross(Vector3.UP) * BESIDE
	if what == JAR:
		_mark(ball + run * JAR_WARN, JAR_WARN, true)
		return
	var aim := ball + run * WARN
	if what != GATE:
		_mark(aim, WARN)
	if what != POINT:
		_mark(aim + across, WARN)
		_mark(aim - across, WARN)


func _mark(at: Vector3, warn: float, hung := false) -> void:
	for i in _keep_off.size():
		if (at - _keep_off[i]).slide(Vector3.UP).length() < (SPIRE_M if i == 2 else HOME_M):
			return
	at.y = _hand.terrain.height(at.x, at.z)
	var ring: Telegraph = Telegraph.secondary_ring(_hand.world_root, _hand.terrain, Threat.Type.INSTANT, at, RADIUS, warn, REACH)
	ring.struck_by = _hand.kind
	strikes.append({"at": at, "age": 0.0, "warn": warn, "ring": ring, "jar": _make_jar(at) if hung else null})


func _make_jar(at: Vector3) -> Node3D:
	var jar := Node3D.new()
	_hand.world_root.add_child(jar)
	jar.global_position = at + Vector3.UP * JAR_FROM_M
	if not AppShell.headless():
		jar.add_child(Parts.centred("charge_jar", JAR_SITS))
		jar.add_child(Look.view(Look.hang_rope_mesh(), null, Vector3.UP * (JAR_SITS + Look.HANG_ROPE * 0.5)))
	return jar


func _step_strike(strike: Dictionary, delta: float) -> void:
	var age: float = strike["age"] + delta
	strike["age"] = age
	var share := clampf(age / float(strike["warn"]), 0.0, 1.0)
	var ring: Telegraph = strike["ring"]
	ring.set_progress(share)
	if strike["jar"] != null:
		var jar: Node3D = strike["jar"]
		var at: Vector3 = strike["at"]
		jar.global_position = at + Vector3.UP * (JAR_SITS + _height(share))
	if share < 1.0:
		return
	landed += 1
	if ring.contains(_hand.target.shown_position()):
		_hand.landed_attack = "pulse"
		if _hand.deal_big_hit(Vector3.UP * 4.0):
			hits += 1
		_hand.landed_attack = ""
	_drop(strike)
	strikes.erase(strike)
	struck.emit(strike["at"])


static func _height(share: float) -> float:
	if share < HANGS_FROM:
		var run := share / HANGS_FROM
		return lerpf(JAR_FROM_M, HANGS_M, run * run)
	var since := (share - HANGS_FROM) / (HANGS_TO - HANGS_FROM)
	var jerk := -JERK_M * sin(since * TAU) * exp(-3.0 * since) if since < 1.0 else 0.0
	var let_go := maxf(0.0, (share - HANGS_TO) / (1.0 - HANGS_TO))
	return HANGS_M * (1.0 - let_go * let_go) + jerk


func _drop(strike: Dictionary) -> void:
	for key: String in ["ring", "jar"]:
		if is_instance_valid(strike[key]):
			var node: Node3D = strike[key]
			node.queue_free()
