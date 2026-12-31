# smoke: timeout=200s
# PLANT --plant-nearest-edge -> [whoever follows the arrow is out in time wherever that is possible]
# PLANT --plant-aside -> [the arrow points over the edge the ball then crosses]
# PLANT --plant-deaf -> [steered the other way before the ball answers: the arrow follows after a quarter second]
extends SceneTree
# guards: src/combat/way_out.gd _own_edges _weigh pick

# The way out (near_miss.gd escape, way_out.gd) is the one a rolling ball is out of soonest. A ball that pushes where
# the arrow points, by its own rules on level ground, is out before the blow wherever any one push gets it out, from
# rest to 30 m/s, in circles and lines, at 60, 90 and 120 Hz. The arrow changes side at most once, by itself or after
# the player's hand.
#
# Evidence limit: level open ground and a camera that looks where the ball rolls. No human play.

const Hazard := preload("res://src/boss/hazard.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const NearMiss := preload("res://src/combat/near_miss.gd")
const BallRules := preload("res://src/movement/ball_rules.gd")
const BallState := preload("res://src/movement/ball_state.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const SPEEDS := [0.0, 8.0, 20.0, 30.0]
const WARNS := [0.5, 0.8, 1.2]
const HEADINGS := 48
# The time of the slowest hand and eye is not part of this: the ball pushes from the first tick on.
const SPARE := 0.05
const SOONEST_SPARE := 0.12
const TURNED := PI / 3.0

var _t := T.new("way_out_soonest_test")
var _tuning := Tuning.new()
var _nearest := OS.get_cmdline_user_args().has("--plant-nearest-edge")
var _deaf := OS.get_cmdline_user_args().has("--plant-deaf")
var _aside := OS.get_cmdline_user_args().has("--plant-aside")
var _at := Vector3.ZERO
var _hand := Vector3.ZERO
var _state := BallState.new()
# When the last side of _shown came.
var _shown_at := 0.0


class _Bus:
	signal player_hit(amount: float, source: String)
	signal near_miss(kind: String, at: Vector3)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for hz in [60, 90, 120]:
		_follows(hz)
		_hand_leads(hz)
	quit(_t.verdict())


# name, mark, places of the ball with the way it rolls. The nearest edge of the last of each is behind the ball.
func _rows() -> Array:
	var lane := {"kind": "lane", "size": 4.0}
	var circle := {"kind": "circle", "size": 7.0}
	return [
		["lane, straight along", lane, Vector3(1.0, 0.0, -20.0), Vector3.FORWARD],
		["lane, slanted", lane, Vector3(-2.0, 0.0, -20.0), Vector3(1.0, 0.0, -1.0).normalized()],
		["lane, against the nearest edge", lane, Vector3(3.0, 0.0, -20.0), Vector3.LEFT],
		["lane, straight across", {"kind": "lane", "size": 6.0}, Vector3(5.0, 0.0, -20.0), Vector3.LEFT],
		["circle, straight through", circle, Vector3(0.0, 0.0, -15.0), Vector3.FORWARD],
		["circle, slanted", circle, Vector3(3.0, 0.0, -16.0), Vector3(1.0, 0.0, -1.0).normalized()],
		["circle, against the nearest edge", circle, Vector3(5.5, 0.0, -20.0), Vector3.LEFT],
	]


func _mark(shape: Dictionary, warn: float) -> Hazard:
	var mark := Hazard.new()
	if shape.kind == "lane":
		mark.commit_lane("stamp", Threat.Type.LANE, Vector3.ZERO, Vector3.FORWARD, 3.0, 40.0, shape.size, 5.0, warn, 2.0)
	else:
		mark.commit_annulus("slam", Threat.Type.INSTANT, Vector3(0.0, 0.0, -20.0), Vector2(0.0, shape.size), 5.0, warn, 1.0)
	root.add_child(mark)
	return mark


func _watch() -> Node:
	var watch := NearMiss.new()
	watch.setup(_Bus.new(), func() -> Vector3: return _at, func() -> Vector3: return _state.velocity,
		func(along: float, across: float) -> float: return BallRules.push_towards(_tuning, along, across), Callable(),
		func() -> Vector3: return Vector3.ZERO if _deaf else _hand)
	root.add_child(watch)
	watch.set_physics_process(false)
	return watch


func _start(at: Vector3, velocity: Vector3) -> void:
	_at = at
	_hand = Vector3.ZERO
	_state = BallState.new()
	_state.grounded = true
	_state.velocity = velocity


# One tick of the ball's own rules with the keys held towards `way`.
func _push(way: Vector3, dt: float) -> void:
	var look := Basis.looking_at(_state.velocity) if _state.velocity.length() > 0.5 else Basis.IDENTITY
	var intent := Intent.new()
	intent.move = Vector2(way.dot(look.x), -way.dot(look.z))
	BallRules.tick_steer(_state, dt)
	var wish := BallRules.wish_direction(intent, look, _state)
	var held := BallRules.level_way(intent, look)
	_state.velocity += (BallRules.drive_accel(_state, _tuning, wish, intent) + BallRules.side_push(_state, _tuning, wish, held, intent.move)) * dt
	_state.velocity += BallRules.resistance(_state, _tuning, intent, dt)
	_at += _state.velocity * dt


# Which way the edge faces that the ball has just crossed, out of a shape of _rows.
func _facing(shape: Dictionary) -> Vector3:
	if shape.kind == "circle":
		return (_at - Vector3(0.0, 0.0, -20.0)).normalized()
	if absf(_at.x) >= shape.size:
		return Vector3(signf(_at.x), 0.0, 0.0)
	return Vector3.FORWARD if _at.z < -20.0 else Vector3.BACK


# The seconds until the ball is out when it pushes one way all the time, for the best such way.
func _possible(mark: Hazard, at: Vector3, velocity: Vector3) -> float:
	var best := INF
	for i in HEADINGS:
		_start(at, velocity)
		var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / HEADINGS)
		for tick in 180:
			if tick / 60.0 >= best:
				break
			_push(way, 1.0 / 60.0)
			if not mark.contains(_at):
				best = (tick + 1) / 60.0
				break
	return best


func _follows(hz: int) -> void:
	var late := []
	var slow := []
	var turns := []
	var astray := []
	var blind := []
	var could := 0
	for row: Array in _rows():
		for speed: float in SPEEDS:
			for warn: float in WARNS:
				var mark := _mark(row[1], warn)
				var velocity: Vector3 = row[3] * speed
				var best := _possible(mark, row[2], velocity)
				_start(row[2], velocity)
				var watch := _watch()
				var way := Vector3.ZERO
				var changes := 0
				var out := INF
				for tick in 3 * hz:
					mark.age = minf(float(tick) / hz, warn - 0.001)
					watch.step(1.0 / hz)
					var says: Dictionary = NearMiss.way_out_reach(mark.descriptor(), _at) if _nearest else watch.escape()
					var dir: Vector3 = says.get("dir", Vector3.ZERO)
					if dir == Vector3.ZERO:
						blind.append([row[0], speed, tick])
						break
					changes += int(way != Vector3.ZERO and way.angle_to(dir) > TURNED)
					way = dir
					_push(way, 1.0 / hz)
					if not mark.contains(_at):
						out = float(tick + 1) / hz
						if (way if not _aside else way.cross(Vector3.UP)).dot(_facing(row[1])) < 0.45:
							astray.append([row[0], speed, warn, way, _facing(row[1])])
						break
				var name := "%s, %d m/s, %.1f s: out after %.2f, possible %.2f" % [row[0], speed, warn, out, best]
				if best <= warn - SPARE:
					could += 1
					if out > warn:
						late.append(name)
				if out > best + SOONEST_SPARE:
					slow.append(name)
				if changes > 1:
					turns.append([name, changes])
				watch.free()
				mark.free()
	_t.check("%d Hz: the arrow always shows a way" % hz, blind.is_empty(), str(blind))
	_t.check("%d Hz: whoever follows the arrow is out in time wherever that is possible" % hz, late.is_empty() and could > 30, "%d of 84 possible, late: %s" % [could, late])
	_t.check("%d Hz: and where it is not, is out about as soon as can be" % hz, slow.is_empty(), str(slow))
	_t.check("%d Hz: the arrow points over the edge the ball then crosses" % hz, astray.is_empty(), str(astray))
	_t.check("%d Hz: it changes side at most once" % hz, turns.is_empty(), str(turns))


# The sides shown while the hand steers by `says` (tick -> way), and the ball obeys it or rolls on.
func _shown(hz: int, warn: float, from: Vector3, velocity: Vector3, says: Callable, obeys := true) -> Array:
	var mark := _mark({"kind": "lane", "size": 4.0}, warn)
	var watch := _watch()
	_start(from, velocity)
	var seen := []
	for tick in int(warn * hz):
		mark.age = float(tick) / hz
		_hand = says.call(tick)
		watch.step(1.0 / hz)
		var way: Dictionary = watch.escape()
		if way.is_empty():
			break
		var side := "right" if way["dir"].x > 0.9 else ("left" if way["dir"].x < -0.9 else str(way["dir"]))
		if seen.is_empty() or seen[-1] != side:
			seen.append(side)
			_shown_at = mark.age
		if obeys and _hand != Vector3.ZERO:
			_push(_hand, 1.0 / hz)
		else:
			_at += _state.velocity / hz
	watch.free()
	mark.free()
	return seen


func _hand_leads(hz: int) -> void:
	var slow := Vector3.FORWARD * 8.0
	var from := Vector3(0.5, 0.0, -10.0)
	var left := func(_tick: int) -> Vector3: return Vector3.LEFT
	var led := _shown(hz, 1.5, from, slow, left)
	_t.check("%d Hz: steered the other way, and in time that way: the arrow follows once" % hz, led == ["right", "left"], str(led))
	led = _shown(hz, 1.5, from, slow, left, false)
	_t.check("%d Hz: steered the other way before the ball answers: the arrow follows after a quarter second" % hz,
		led == ["right", "left"] and _shown_at >= 0.25 and _shown_at < 0.36, "%s at %.2f s" % [led, _shown_at])
	var tap := roundi(0.05 * hz)
	var tapped := _shown(hz, 1.5, from, slow, func(tick: int) -> Vector3:
		return Vector3.LEFT if tick < tap else (Vector3.RIGHT if tick < tap * 2 else Vector3.ZERO))
	_t.check("%d Hz: a short tap the other way and back turns nothing" % hz, tapped == ["right"], str(tapped))
	var tapped_only := _shown(hz, 1.5, from, slow, func(tick: int) -> Vector3: return Vector3.LEFT if tick < tap * 4 else Vector3.ZERO, false)
	_t.check("%d Hz: a hand that steers there for a fifth of a second only turns nothing" % hz, tapped_only == ["right"], str(tapped_only))
	var beat := roundi(0.3 * hz)
	var to_and_fro := _shown(hz, 1.5, from, slow, func(tick: int) -> Vector3: return Vector3.LEFT if tick % (beat * 2) < beat else Vector3.RIGHT)
	_t.check("%d Hz: steered to and fro: never a second change" % hz, to_and_fro.size() <= 2, str(to_and_fro))
	var shaken := _shown(hz, 1.5, Vector3(0.02, 0.0, -10.0), slow, func(tick: int) -> Vector3: return Vector3.LEFT if (tick + 2) % 8 < 4 else Vector3.RIGHT)
	_t.check("%d Hz: a trembling hand on the middle line turns nothing" % hz, shaken.size() == 1, str(shaken))
	var late := _shown(hz, 0.3, Vector3(3.0, 0.0, -10.0), slow, left)
	_t.check("%d Hz: steered the other way, but too late for that way: the arrow stays" % hz, late == ["right"], str(late))
