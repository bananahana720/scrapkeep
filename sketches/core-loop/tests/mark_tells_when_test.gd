extends SceneTree
@warning_ignore_start("return_value_discarded", "unsafe_method_access", "integer_division")
# guards: src/combat/near_miss.gd at_ball will_meet _leads_into _aside _out_after _open _rolled _sooner
# guards: src/combat/chaser.gd _begin_vault _step_vault
# guards: src/combat/bola_thrower.gd _warn_progress _live
# guards: src/combat/line_cutter.gd _warn_progress _live _live_boomerang
# guards: src/combat/burrower.gd _live
# guards: src/combat/rogue_fisher.gd _step_cast _whirl
# guards: src/combat/telegraph.gd appear
# guards: src/world/pit_blast.gd _mark_ground _lay_mark _hurts

# A mark says when it strikes, and the sign at the ball says it in time.
# 1. A ball that rolls or falls into a mark as the blow lands has the sign half a second before. One that rolls away,
#    stands outside or is through by then has none. What counts as a near miss and the way out stay as they were.
# 2. The mark of a machine that leaps or throws is full in the tick of the blow. Where a body runs down the mark,
#    nothing is hit before the body is there. At 60 and 120 Hz on a flat floor, with a ball that is only a point.
# 3. Wherever the loose rock of the Pit's blast hurts the ball there is red, and none is left once it no longer hurts.
# 4. A mark that was laid ahead of time says once that it is there.

const BolaThrower := preload("res://src/combat/bola_thrower.gd")
const Burrower := preload("res://src/combat/burrower.gd")
const Chaser := preload("res://src/combat/chaser.gd")
const LineCutter := preload("res://src/combat/line_cutter.gd")
const NearMiss := preload("res://src/combat/near_miss.gd")
const PitBlast := preload("res://src/world/pit_blast.gd")
const Rogue := preload("res://src/combat/rogue.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const SOON_S := 0.5
const GRAVITY := 26.0
const AFTER_S := 0.5
const DECK_M := 4.0
# Before this share of its warning a mark that is only driven does not tell its pace.
const GUESS := 0.1
const DROP_M := 8.0
const RATES: Array[int] = [60, 120]
const BALL := Vector3(0.0, 1.0, 0.0)
const LONGEST_S := 6.0
# A wall across the way of a ball this fast: the crane casts at a spot in front of it, sooner than it winds up as a rule.
const CRANE_MPS := 10.0
const WALL_Z := 13.0
const FACE := {"id": "face", "at": [0, 0], "yaw_deg": 90, "size": [57, 20, 62], "post": [-5, 34], "siren_s": 9, "ground": "tailings"}
const FLOOR_Y := -20.0


class Bus extends RefCounted:
	@warning_ignore("unused_signal")
	signal player_hit(amount: float, source: String)
	@warning_ignore("unused_signal")
	signal near_miss(kind: String, at: Vector3)


# Falls at one grade along +x from x = `from` on, `deep` metres at most.
class Ground extends RefCounted:
	var from := 0.0
	var grade := 0.0
	var deep := 0.0

	func _init(edge := 0.0, rise := 0.0, metres := 0.0) -> void:
		from = edge
		grade = rise
		deep = metres

	func height(x: float, _z: float) -> float:
		return -clampf((x - from) * grade, 0.0, deep)


# A level deck that the ground under it knows nothing of.
class Deck extends Ground:
	func height(_x: float, _z: float) -> float:
		return DECK_M


class Rolling extends RefCounted:
	var at := Vector3.ZERO
	var course := Vector3.ZERO

	func place() -> Vector3:
		return at

	func speed() -> Vector3:
		return course


class PitBall extends RefCounted:
	class Motion:
		var velocity := Vector3.ZERO

	var state := Motion.new()
	var at := Vector3.ZERO
	var pushes := 0

	func shown_position() -> Vector3:
		return at

	func add_external_accel(_accel: Vector3) -> void:
		pushes += 1


# What the machines ask of the ball.
class StillBall extends Node3D:
	class Motion:
		var velocity := Vector3.ZERO
		var grounded := true
		var contact_normal := Vector3.UP

		func on_floor() -> bool:
			return grounded

	class Kit:
		var hooked := false
		var gliding := false
		var anchor_body: Node3D = null

	var course := Vector3.ZERO
	var state := Motion.new()
	var kit := Kit.new()
	var events: RefCounted = null
	var class_def: RefCounted = null

	func ball_position() -> Vector3:
		return global_position

	func planar_velocity() -> Vector3:
		return course

	func speed_tier() -> int:
		return 0

	func cut_line(_by: String) -> void:
		kit.hooked = false


# Every hold takes.
class Holds extends RefCounted:
	@warning_ignore("unused_signal")
	signal released(source: Node3D, reason: String)
	var player: StillBall

	func catch(_source: Node3D, _kind: String, _breaks: Array, _seconds := 0.0, _shove := Vector3.ZERO, _anchor: Variant = null) -> bool:
		return true

	func held(_source: Node3D) -> bool:
		return false

	func release(_source: Node3D, _reason := "") -> void:
		pass


# The machines read from here that the fight is calm: they come without an arrival.
class Floor extends Node3D:
	var ctx := {"calm": true}


var _t := T.new("mark_tells_when_test")
var _world := Node3D.new()
var _floor := Floor.new()
var _ground := Ground.new()
var _ball := StillBall.new()
var _holds := Holds.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(_world)
	for hz in RATES:
		_sign(hz)
		_sign_waits(hz)
		_meets(hz)
		_steers(hz)
		_keeps_quiet(hz)
		_pit(hz)
		_pit_gaps(hz)
	_appears()
	_lay_floor()
	var usual := Engine.physics_ticks_per_second
	for hz in RATES:
		Engine.physics_ticks_per_second = hz
		await _frames(5)
		await _machines(hz)
		await _behind_the_disc(hz)
		await _crane(hz)
	Engine.physics_ticks_per_second = usual
	_floor.free()
	_world.free()
	quit(_t.verdict())


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


# --- 1. the sign at the ball ---

func _sign(hz: int) -> void:
	var level := Ground.new()
	var bank := Ground.new(0.0, tan(deg_to_rad(30.0)), 40.0)
	var cliff := Ground.new(0.0, 1000.0, 10.0)
	var down := Vector3(12.0, -12.0 * bank.grade, 0.0)
	# What it does, the ground, where the ball starts, how it moves, the middle of the mark and its radius, seconds to the blow.
	for row: Array in [
			["rolls in", level, Vector3(-12.0, 1.0, 0.0), Vector3(14.0, 0.0, 0.0), 0.0, 3.5, 0.85],
			["rolls in from further off", level, Vector3(-19.0, 1.0, 0.0), Vector3(14.0, 0.0, 0.0), 0.0, 3.5, 1.4],
			["rolls down a bank", bank, Vector3(2.0, bank.height(2.0, 0.0) + 1.0, 0.0), down, 13.0, 3.5, 0.9],
			["falls off a cliff", cliff, Vector3(0.5, 1.0, 0.0), Vector3(9.0, 0.0, 0.0), 8.5, 3.5, 0.9]]:
		var seen := _watch(hz, row)
		_t.check("%d Hz, a ball that %s: it is in the mark at the blow, and not long before" % [hz, row[0]], seen["in_at_blow"] and seen["in_s"] < SOON_S, str(seen))
		_t.check("%d Hz, a ball that %s: the sign is up in time and stays" % [hz, row[0]], seen["sign_s"] >= SOON_S, "%.2f s before the blow" % seen["sign_s"])
		_same(hz, row[0], seen)
	for row: Array in [
			["rolls away", level, Vector3(-6.0, 1.0, 0.0), Vector3(-14.0, 0.0, 0.0), 0.0, 3.5, 0.85],
			["stands outside", level, Vector3(-5.0, 1.0, 0.0), Vector3.ZERO, 0.0, 3.5, 0.85],
			["is through by then", level, Vector3(-12.0, 1.0, 0.0), Vector3(30.0, 0.0, 0.0), 0.0, 3.0, 0.9]]:
		var seen := _watch(hz, row)
		_t.check("%d Hz, a ball that %s: no sign while it is outside" % [hz, row[0]], not seen["in_at_blow"] and seen["signs_outside"] == 0, str(seen))
		_same(hz, row[0], seen)
		_t.eq("%d Hz, a ball that %s: near misses" % [hz, row[0]], seen["fired"], 1 if row[0] == "is through by then" else 0)


func _sign_waits(hz: int) -> void:
	var level := Ground.new()
	# The blow is 2 s away. Taken for 1 s away, it would already show.
	var slow := _watch(hz, ["creeps in", level, Vector3(-4.5, 1.0, 0.0), Vector3(2.0, 0.0, 0.0), 0.0, 3.5, 2.0])
	_t.check("%d Hz, a slow ball: no sign while the pace of the mark is a guess" % hz, slow["guessed"] == 0 and slow["in_at_blow"], str(slow))
	_t.check("%d Hz, a slow ball: the sign comes and does not go before the blow" % hz, slow["sign_s"] > 0.0 and slow["drops"] == 0, str(slow))
	var on_deck := ["rolls on a deck", level, Vector3(-19.0, DECK_M + 1.0, 0.0), Vector3(14.0, 0.0, 0.0), 0.0, 3.5, 1.4]
	var ahead := _watch(hz, on_deck + [Deck.new()])
	_t.check("%d Hz, a ball on a deck: a mark ahead on the deck has its sign early" % hz, ahead["in_at_blow"] and ahead["sign_s"] >= 0.9, str(ahead))
	var below := _watch(hz, on_deck + [level])
	_t.check("%d Hz, a ball on a deck: a mark on the ground below has none" % hz, not below["in_at_blow"] and below["signs_outside"] == 0, str(below))


func _rolling(at: Vector3, course: Vector3) -> Rolling:
	var ball := Rolling.new()
	ball.at = at
	ball.course = course
	return ball


func _thrown(at: Vector3, radius: float, warn: float) -> Telegraph:
	return Telegraph.secondary_ring(_world, _ground, Threat.Type.PROJECTILE, at, radius, warn)


func _met(watch: NearMiss, mark: Telegraph, within_s: float, known_s := -1.0) -> Dictionary:
	return watch.call(&"will_meet", mark, within_s, known_s) if watch.has_method("will_meet") else {}


# A machine throws at where a fast ball will be: that is known the moment its mark lies there.
func _meets(hz: int) -> void:
	var ball := _rolling(BALL, Vector3(34.0, 0.0, 0.0))
	var watch := _watcher(ball, _ground)
	watch.set("moving", ball.speed)
	var mark := _thrown(Vector3(55.0, 0.0, 0.0), 5.0, 1.6)
	var new := _met(watch, mark, 1.6)
	_t.near("%d Hz, a throw 55 m ahead: known before the watch has looked at it" % hz, new.get("left", -1.0), 1.6, 0.001)
	_t.check("%d Hz, a throw 55 m ahead: too far off for a shorter look" % hz, _met(watch, mark, 1.0).is_empty())
	var both := 0
	var apart := []
	var gaps := 0
	for i in roundi(1.5 * hz):
		ball.at += ball.course / hz
		mark.step(1.0 / hz)
		watch.step(1.0 / hz)
		gaps += int(_met(watch, mark, 1.6).is_empty())
		if watch.standing_in() >= 0.0:
			break
		var soon := _met(watch, mark, NearMiss.LED_S)
		var told := watch.at_ball()
		both += int(not soon.is_empty() and not told.is_empty())
		if soon.is_empty() != told.is_empty() or soon.get("left") != told.get("left") or soon.get("source") != told.get("source") or soon.get("run") != told.get("run"):
			apart.append([i, soon, told])
	_t.eq("%d Hz, a throw 55 m ahead: ticks in which it is not known" % hz, gaps, 0)
	_t.check("%d Hz, a throw 55 m ahead: the sign at the ball says the same" % hz, both > hz / 2 and apart.is_empty(), "%d ticks alike, apart %s" % [both, apart.slice(0, 1)])
	mark.free()
	ball.at = BALL
	for row: Array in [["8 m beside the way", Vector3(55.0, 0.0, 8.0)], ["that the ball will be past", Vector3(25.0, 0.0, 0.0)]]:
		mark = _thrown(row[1], 5.0, 1.6)
		_t.check("%d Hz, a throw %s: not met" % [hz, row[0]], _met(watch, mark, 1.6).is_empty())
		mark.free()
	# 24 m down the lane, half a second's flight: the blow is there 1.5 s from now, not the second that an unknown body takes.
	ball.course = Vector3.ZERO
	ball.at = Vector3(24.0, 1.0, 0.0)
	mark = Telegraph.secondary_lane(_world, _ground, Threat.Type.LANE, Vector3.ZERO, Vector3.RIGHT, 30.0, 3.0, 1.0)
	mark.set("body_mps", 48.0)
	mark.run_body(0.0, 1.6)
	_t.near("%d Hz, a body that said its speed: the time to the blow is right before it leaves" % hz, _met(watch, mark, 3.0).get("left", -1.0), 1.5, 0.001)
	mark.free()
	ball.course = Vector3(34.0, 0.0, 0.0)
	ball.at = BALL
	# Half a second from now the ball is 17 m on.
	mark = _thrown(Vector3(17.0, 0.0, 0.0), 5.0, 1.6)
	_t.check("%d Hz: by its own time this mark is not met" % hz, _met(watch, mark, 1.6).is_empty())
	_t.near("%d Hz: by the time that is known it is" % hz, _met(watch, mark, 1.6, 0.5).get("left", -1.0), 0.5, 0.001)
	_t.check("%d Hz: and not when the known time is too far off" % hz, _met(watch, mark, 0.4, 0.5).is_empty())
	mark.free()
	mark = Telegraph.ring(_world, _ground, Threat.Type.PROJECTILE, Vector3(17.0, 0.0, 0.0), 5.0)
	_t.check("%d Hz: a mark that is only driven says nothing at first" % hz, _met(watch, mark, 1.6).is_empty())
	_t.near("%d Hz: but the time that is known counts" % hz, _met(watch, mark, 1.6, 0.5).get("left", -1.0), 0.5, 0.001)
	mark.free()
	watch.free()


# The side the early sign points to. The ball rolls along +x, the middle of the mark lies `aside` beside its way.
func _steers(hz: int) -> void:
	for aside: float in [1.0, -1.0]:
		var near := Vector3(0.0, 0.0, -signf(aside))
		var open := _ways(hz, aside, 0.0, Callable())
		_t.check("%d Hz, middle %d m beside: it points square off the course, to the near side" % [hz, aside],
			open["signs"] > hz / 3 and open["ways"] == [near], str(open))
		var shut := func(_from: Vector3, to: Vector3) -> bool: return to.z * near.z <= 0.0
		var other := _ways(hz, aside, 0.0, shut)
		_t.check("%d Hz, middle %d m beside: to the other side where the near one is shut" % [hz, aside],
			other["signs"] > hz / 3 and other["ways"] == [-near], str(other))
	var none := _ways(hz, 1.0, 0.0, func(_from: Vector3, _to: Vector3) -> bool: return false)
	_t.check("%d Hz, both sides shut: the sign is up and points nowhere" % hz, none["ways"] == [Vector3.ZERO] and none["signs"] > hz / 3, str(none))
	var wobble := _ways(hz, 0.0, 0.6, Callable())
	_t.check("%d Hz, a ball that wobbles over the middle line: the side stays" % hz,
		wobble["crossed"] >= 2 and not wobble["ways"].is_empty() and wobble["ways"].all(func(way: Vector3) -> bool: return way.dot(wobble["ways"][0]) > 0.9), str(wobble))


# Metres of ground along a line of points, where the ground ends DROP_M beside the way on each of these sides.
func _ground_to(sides: Array[float], line: Array[Vector3]) -> float:
	var metres := 0.0
	for k in line.size() - 1:
		var length := line[k].distance_to(line[k + 1])
		for i in ceili(length / 0.1):
			var at := line[k].move_toward(line[k + 1], i * 0.1)
			if sides.any(func(side: float) -> bool: return at.z * side > DROP_M):
				return metres + i * 0.1
		metres += length
	return INF


# A way that ends at a drop, that is too long for the time left or that the ball cannot steer is not told.
func _keeps_quiet(hz: int) -> void:
	var right := Vector3.BACK
	# The middle of the mark lies 1 m to one side, so the near side is the other.
	for side: float in [1.0, -1.0]:
		var middle := right * side
		for row: Array in [["no drop", [] as Array[float], -middle], ["a drop on the near side", [-side] as Array[float], middle], ["a drop on both sides", [-1.0, 1.0] as Array[float], Vector3.ZERO]]:
			var seen := _ways(hz, side, 0.0, Callable(), _thrown(middle, 7.5, 1.6),
				func(watch: NearMiss) -> void: watch.ground_on = func(line: Array[Vector3]) -> float: return _ground_to(row[1], line))
			_t.check("%d Hz, middle %d m beside, %s: the arrow is %s" % [hz, side, row[0], row[2]], seen["signs"] > hz / 3 and seen["ways"] == [row[2]], str(seen))
	var lane: Telegraph = Telegraph.secondary_lane(_world, _ground, Threat.Type.INSTANT, Vector3(0.0, 0.0, -40.0), right, 80.0, 5.0, 1.0)
	_silent(hz, "a long lane across the way", lane, Callable())
	_silent(hz, "a mark too wide for the time left", _thrown(right, 8.0, 1.0), Callable())
	_silent(hz, "a pull holds the ball", _thrown(right, 3.5, 1.0), func(watch: NearMiss) -> void: watch.line = func() -> Vector3: return Vector3.RIGHT)
	_silent(hz, "the ball flies from the start", _thrown(right, 3.5, 1.0), func(watch: NearMiss) -> void: watch.rests = func() -> bool: return false)


func _silent(hz: int, name: String, mark: Telegraph, prepare: Callable) -> void:
	var seen := _ways(hz, 1.0, 0.0, Callable(), mark, prepare)
	_t.check("%d Hz, %s: the sign is up without an arrow" % [hz, name], seen["signs"] > hz / 3 and seen["ways"] == [Vector3.ZERO], str(seen))


# Every way the early sign points in one roll, each once, and in how many ticks it is up before the ball is in the mark.
func _ways(hz: int, aside: float, swing: float, rolls: Callable, other: Telegraph = null, prepare := Callable()) -> Dictionary:
	var mark := other if other != null else _thrown(Vector3(0.0, 0.0, aside), 3.5, 1.0)
	# The ball is at x = 0 when the blow lands.
	var back := 14.0 * mark.warn_seconds
	var ball := _rolling(Vector3(-back, 1.0, 0.0), Vector3(14.0, 0.0, 0.0))
	var watch := _watcher(ball, _ground)
	watch.set("moving", ball.speed)
	watch.rolls = rolls
	if prepare.is_valid():
		prepare.call(watch)
	var seen := {"signs": 0, "ways": [], "crossed": 0}
	var was := 0.0
	for i in range(1, roundi(mark.warn_seconds * hz)):
		var turn := TAU * 3.0 * i / hz
		ball.at = Vector3(-back + 14.0 * i / hz, 1.0, swing * sin(turn))
		# It rolls a little to and fro as it goes: less than the swing itself would ask for, so that it stays on its way.
		ball.course.z = swing * cos(turn)
		mark.step(1.0 / hz)
		watch.step(1.0 / hz)
		if watch.standing_in() >= 0.0:
			break
		var told := watch.at_ball()
		if told.is_empty():
			continue
		seen["signs"] += 1
		seen["crossed"] += int(was * ball.at.z < 0.0)
		was = ball.at.z
		var way: Vector3 = told.get("dir", Vector3.ZERO)
		if not seen["ways"].any(func(known: Vector3) -> bool: return known.distance_to(way) < 0.01):
			seen["ways"].append(way.snappedf(0.001))
	watch.free()
	mark.free()
	return seen


func _same(hz: int, name: String, seen: Dictionary) -> void:
	_t.check("%d Hz, a ball that %s: standing in, way out and near misses are those of a watch that knows no course" % [hz, name],
		seen["same"] and seen["fired"] == seen["fired_plain"], "%d and %d near misses" % [seen["fired"], seen["fired_plain"]])


func _watcher(ball: Rolling, ground: Ground) -> NearMiss:
	var watch := NearMiss.new()
	watch.setup(Bus.new(), ball.place)
	watch.ground = ground.height
	root.add_child(watch)
	watch.set_physics_process(false)
	return watch


# Without the function the sign is what it was: up only while the ball stands in the mark.
func _shown(watch: NearMiss) -> bool:
	var what: Dictionary = watch.call(&"at_ball") if watch.has_method("at_ball") else watch.escape()
	return not what.is_empty()


func _watch(hz: int, row: Array) -> Dictionary:
	var ground: Ground = row[1]
	var ball := Rolling.new()
	ball.at = row[2]
	ball.course = row[3]
	var blow_s: float = row[6]
	# A row with a floor of its own for the mark has a ball that lies on a deck.
	var decked := row.size() > 7
	var under: Ground = row[7] if decked else ground
	var mark: Telegraph = Telegraph.ring(_world, under, Threat.Type.PROJECTILE, Vector3(float(row[4]), 0.0, 0.0), row[5])
	var watch := _watcher(ball, ground)
	watch.set("moving", ball.speed)
	watch.set("falls", GRAVITY)
	if decked:
		watch.set("rests", func() -> bool: return true)
	var plain := _watcher(ball, ground)
	var seen := {"in_at_blow": false, "in_s": 0.0, "sign_s": 0.0, "signs_outside": 0, "guessed": 0, "drops": 0, "same": true}
	var delta := 1.0 / hz
	var blow := roundi(blow_s * hz)
	for i in range(1, blow + roundi(AFTER_S * hz)):
		ball.at += ball.course * delta
		var low := ground.height(ball.at.x, ball.at.z) + Tuning.RADIUS
		if ball.at.y > low + 0.01 and ground.grade > 100.0:
			ball.course.y -= GRAVITY * delta
		elif ground.grade > 100.0:
			ball.course.y = 0.0
		ball.at.y = maxf(ball.at.y, low)
		mark.set_progress(float(i) / blow)
		watch.step(delta)
		plain.step(delta)
		seen["same"] = seen["same"] and watch.standing_in() == plain.standing_in() and watch.escape() == plain.escape()
		if i < blow:
			seen["guessed"] += int(_shown(watch) and float(i) / blow <= GUESS)
			seen["drops"] += int(not _shown(watch) and float(seen["sign_s"]) > 0.0)
			seen["sign_s"] = float(seen["sign_s"]) + delta if _shown(watch) else 0.0
			seen["in_s"] = float(seen["in_s"]) + delta if mark.contains(ball.at) else 0.0
			seen["signs_outside"] += int(_shown(watch) and not mark.contains(ball.at))
		elif i == blow:
			seen["in_at_blow"] = mark.contains(ball.at)
	seen["fired"] = watch.fired
	seen["fired_plain"] = plain.fired
	watch.free()
	plain.free()
	mark.free()
	return seen


# --- 2. the machines ---

func _lay_floor() -> void:
	root.add_child(_floor)
	var slab := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	slab.add_child(shape)
	_floor.add_child(slab)
	_floor.add_child(_ball)
	_ball.global_position = BALL
	_holds.player = _ball


func _spawn(unit: Node3D, kind: String, at: Vector3) -> void:
	unit.position = at
	_floor.add_child(unit)
	unit.call(&"setup", _ball, _ground, _floor, func() -> bool: return true, 1.0, {"kind": kind, "holds": _holds})


func _machines(hz: int) -> void:
	await _leaps(hz, Chaser.new(), "chaser", "the spring", 9.0, 2.0)
	await _leaps(hz, BolaThrower.new(), "bola_thrower", "the throw", 14.0, 0.0)
	var cutter := LineCutter.new()
	cutter.next_attack = "line"
	await _leaps(hz, cutter, "line_cutter", "the throw", 14.0, 0.0)
	var digger := Burrower.new()
	digger.next_attack = "wall_skim"
	await _runs(hz, digger, "burrower", "the leap", 8.0, digger.get_global_position, 0.0)
	cutter = LineCutter.new()
	cutter.next_attack = "boomerang"
	await _runs(hz, cutter, "line_cutter", "the disc that comes back", 14.0, func() -> Vector3: return cutter.flying_disc().global_position, 7.0)


# The ball comes into the lane near the thrower, over a gap and on its line, when the disc is well past that place.
func _behind_the_disc(hz: int) -> void:
	_ball.global_position = BALL + Vector3.UP * 7.0
	_ball.state.grounded = false
	_ball.kit.hooked = true
	var cutter := LineCutter.new()
	cutter.next_attack = "boomerang"
	_spawn(cutter, "line_cutter", Vector3(14.0, 1.5, 0.0))
	var seen := {"hits": 0, "ticks_in": 0}
	cutter.hit_player.connect(func(_amount: float, _shove: Vector3) -> void: seen["hits"] += 1)
	for i in roundi(LONGEST_S * hz):
		await physics_frame
		var mark: Telegraph = cutter.telegraph()
		if cutter.returning_disc:
			break
		if mark != null and cutter.flying_disc() != null and (cutter.flying_disc().global_position - mark.center).dot(mark.dir) > 8.0:
			_ball.global_position = mark.center + mark.dir * 3.0 + Vector3.UP * 7.0
			seen["ticks_in"] += int(mark.contains(_ball.global_position))
	_t.check("%d Hz, line_cutter: a disc that has passed cuts no ball behind it" % hz, seen["ticks_in"] > 2 and seen["hits"] == 0 and _ball.kit.hooked, str(seen))
	cutter.free()


func _leaps(hz: int, unit: Node3D, kind: String, what: String, away: float, up: float) -> void:
	var blow: Dictionary = await _blow(unit, kind, away, Callable(), up)
	var label := "%d Hz, %s, %s" % [hz, kind, what]
	_t.check("%s: it hits the ball that stays" % label, blow["hit"] >= 0, str(blow))
	_t.check("%s: the mark is full in the tick of the blow" % label, blow["full"] >= 0 and absi(blow["full"] - blow["hit"]) <= 1,
		"full at tick %d, blow at %d" % [blow["full"], blow["hit"]])


func _runs(hz: int, unit: Node3D, kind: String, what: String, away: float, body: Callable, up: float) -> void:
	var blow: Dictionary = await _blow(unit, kind, away, body, up)
	var label := "%d Hz, %s, %s" % [hz, kind, what]
	_t.check("%s: it hits the ball that stays" % label, blow["hit"] >= 0, str(blow))
	_t.check("%s: not before the mark is full" % label, blow["full"] >= 0 and blow["full"] <= blow["hit"] + 1, str(blow))
	_t.check("%s: and not before its body is there" % label, blow["short_m"] <= blow["reach"], "%.1f m short, it reaches %.1f m" % [blow["short_m"], blow["reach"]])
	_t.near("%s: the mark knows where the body is" % label, blow["body_m"], blow["real_m"], 0.5)


# One attack on a ball that stays: the ticks in which its mark is full and in which it hits, and how far its body still
# had to go then.
func _blow(unit: Node3D, kind: String, away: float, body: Callable, up: float) -> Dictionary:
	_ball.global_position = BALL + Vector3.UP * up
	_ball.state.grounded = up == 0.0
	_ball.kit.hooked = up > 0.0
	_spawn(unit, kind, Vector3(away, 1.5, 0.0))
	var seen := {"hit": -1, "full": -1, "short_m": INF, "reach": 0.0, "body_m": INF, "real_m": -INF}
	unit.connect("hit_player", func(_amount: float, _shove: Vector3) -> void:
		if seen["hit"] >= 0:
			return
		seen["hit"] = Engine.get_physics_frames()
		var mark: Telegraph = unit.call(&"telegraph")
		if body.is_valid() and mark != null:
			var ball := _ball.ball_position()
			var d := mark.descriptor()
			var there: Vector3 = body.call()
			seen["real_m"] = (there - mark.center).dot(mark.dir)
			seen["short_m"] = (ball - mark.center).dot(mark.dir) - float(seen["real_m"])
			seen["body_m"] = float(d.get("body_m", INF))
			# A body that the mark knows nothing of is given its own half width.
			seen["reach"] = float(d.get("body_reach", mark.width * 0.5)))
	var marks := {}
	for i in roundi(LONGEST_S * Engine.physics_ticks_per_second):
		var mark: Telegraph = unit.call(&"telegraph")
		if mark != null and not marks.has(mark.get_instance_id()):
			marks[mark.get_instance_id()] = true
			mark.went_live.connect(func() -> void: seen["full"] = Engine.get_physics_frames())
		await physics_frame
		# One tick more, for a mark that is late.
		if seen["hit"] >= 0 and Engine.get_physics_frames() > int(seen["hit"]) + 2:
			break
	unit.free()
	return seen


# The crane's hook catches and does not hurt, so its blow is the tick in which the hook comes down.
func _crane(hz: int) -> void:
	_ball.global_position = BALL
	_ball.course = Vector3(0.0, 0.0, CRANE_MPS)
	_ball.state.grounded = true
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60.0, 40.0, 1.0)
	shape.shape = box
	wall.add_child(shape)
	wall.position.z = WALL_Z
	_floor.add_child(wall)
	var rogue: Node3D = Rogue.make("rogue_crane")
	_spawn(rogue, "rogue_crane", Vector3(20.0, 5.0, 0.0))
	rogue.set_physics_process(false)
	await _frames(3)
	rogue.call(&"meet", 1)
	rogue.call(&"take_place", {})
	var acts: Dictionary = rogue.get("Act")
	rogue.call(&"begin_act", acts["CAST"])
	var mark: Telegraph = rogue.call(&"telegraph")
	# The ball is at the middle of the mark when the hook is.
	var said := mark.center.z / CRANE_MPS
	var seen := {"full": -1, "down": -1, "tick": 0}
	mark.went_live.connect(func() -> void: seen["full"] = seen["tick"])
	for i in roundi(LONGEST_S * hz):
		seen["tick"] = i + 1
		_ball.global_position += _ball.course / hz
		rogue.call(&"step_sim", 1.0 / hz)
		if rogue.get("act") != acts["CAST"] and rogue.get("act") != acts["FLY"]:
			seen["down"] = i + 1
			break
	var label := "%d Hz, rogue_crane, a cast in front of a wall" % hz
	_t.check("%s: the mark lies short of the wall" % label, said > 0.5 and mark.center.z < WALL_Z, "%.1f m" % mark.center.z)
	_t.check("%s: it catches the ball" % label, rogue.get("act") == acts["TOW"])
	_t.near("%s: the hook comes down when the mark said" % label, float(seen["down"]) / hz, said, 2.5 / hz)
	_t.check("%s: the mark is full in that tick" % label, seen["full"] >= 0 and absi(seen["full"] - seen["down"]) <= 1, str(seen))
	_ball.course = Vector3.ZERO
	rogue.free()
	wall.free()


# --- 3. the rock in the Pit ---

func _pit(hz: int) -> void:
	# Balls that stay, all over the bench in front of the block.
	var hurt := 0
	var bare := []
	for x: float in [58.0, 60.0, 63.0, 67.0, 71.0, 75.0, 79.0, 81.0, 81.8]:
		for z: float in [0.0, 30.5]:
			var seen := _blast(hz, func(_slid: float) -> Vector3: return Vector3(x, FLOOR_Y + Tuning.RADIUS, z))
			hurt += int(seen["hurt"] > 0)
			if seen["bare"] > 0:
				bare.append("%s: %d of %d ticks" % [Vector2(x, z), seen["bare"], seen["hurt"]])
	_t.check("%d Hz: the rock reaches the balls on the bench" % hz, hurt >= 14, str(hurt))
	_t.check("%d Hz: no ball on the bench is hurt where there is no red" % hz, bare.is_empty(), str(bare))
	# Balls that go along with the rock: in front of it, in it and at its end.
	for off: float in [0.8, -2.0, -4.5]:
		var seen := _blast(hz, func(slid: float) -> Vector3:
			var u := clampf(slid / PitBlast.RUN_S, 0.0, 1.0)
			return Vector3(maxf(58.0, 57.0 + PitBlast.RUN_M * u * (2.0 - u) + off), FLOOR_Y + Tuning.RADIUS, 0.0))
		_t.check("%d Hz: a ball %.1f m from the front of the rock has red under it while it is hurt" % [hz, off], seen["hurt"] > hz and seen["bare"] == 0,
			"%d of %d ticks without" % [seen["bare"], seen["hurt"]])
		_t.eq("%d Hz: a ball %.1f m from the front of the rock: ticks with red after the last hurt" % [hz, off], seen["left"], 0)


# One blast with the ball where `where` puts it, so many seconds after the rock began to move.
func _blast(hz: int, where: Callable) -> Dictionary:
	var ball := PitBall.new()
	ball.at = Vector3(-60.0, 1.0, 0.0)
	var ground := Ground.new(0.0, 20.0 / 57.0, -FLOOR_Y)
	var blast := PitBlast.new()
	root.add_child(blast)
	blast.build([FACE], {"height": ground.height, "terrain": ground, "player": ball, "draw": false, "seed": 1}, {})
	blast.crank("face")
	# Up to just before the red is laid nothing depends on the steps.
	blast.step(7.0)
	var seen := {"hurt": 0, "bare": 0, "left": 0}
	for i in roundi(6.5 * hz):
		ball.at = where.call(7.0 + (i + 1.0) / hz - float(FACE["siren_s"]) - PitBlast.SLIDE_AT_S)
		var before := ball.pushes
		blast.step(1.0 / hz)
		var marks := blast.get_children().filter(func(node: Node) -> bool: return node is Telegraph and not node.is_queued_for_deletion() and (node as Node3D).visible)
		if ball.pushes > before:
			seen["hurt"] += 1
			seen["left"] = 0
			seen["bare"] += int(not marks.any(func(mark: Telegraph) -> bool: return mark.contains(ball.at)))
		else:
			seen["left"] += int(not marks.is_empty())
	blast.teardown()
	blast.free()
	return seen


# The red is no higher than 3.5 m and begins 0.3 m in front of the block, so the rock hurts no further either.
func _pit_gaps(hz: int) -> void:
	for row: Array in [["that hops, its middle 3.8 m up", Vector3(65.0, FLOOR_Y + 3.8, 0.0)], ["at the foot of the block", Vector3(57.1, FLOOR_Y + Tuning.RADIUS, 0.0)]]:
		var seen := _blast(hz, func(_slid: float) -> Vector3: return row[1])
		_t.check("%d Hz: a ball %s is not hurt without red" % [hz, row[0]], seen["bare"] == 0, "%d of %d ticks without" % [seen["bare"], seen["hurt"]])


# --- 4. a mark laid ahead of time ---

func _appears() -> void:
	var mark: Telegraph = Telegraph.ring(_world, Ground.new(), Threat.Type.INSTANT, Vector3.ZERO, 3.0)
	var heard := [0]
	if _t.check("a mark can say that it is there", mark.has_signal("appeared")):
		var _is_new := mark.connect("appeared", func() -> void: heard[0] += 1)
	mark.appear()
	_t.eq("a mark that never waited says nothing", heard[0], 0)
	for k in 2:
		mark.stand_by()
		_t.eq("waiting it says nothing, time %d" % k, heard[0], k)
		mark.appear()
		mark.appear()
		_t.eq("it says once that it is there, time %d" % k, heard[0], k + 1)
	mark.free()
