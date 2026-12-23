# PLANT --plant-nearer-edge -> [rolling across the middle: one side only]
# PLANT --plant-no-cruise -> [above cruise never back, however wide the line]
extends SceneTree

# The dodge arrow (near_miss.gd escape, way_out.gd). It points where the ball will be out soonest
# when the blow lands, keeps its side while the ball rolls across the middle, changes once when the
# ball clearly turns back, and does not ask a fast ball to turn round.

const Hazard := preload("res://src/boss/hazard.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const NearMiss := preload("res://src/combat/near_miss.gd")
const T := preload("res://tests/support/t.gd")

const HALF := 3.0
const WARN := 2.0
const CRUISE := 14.0

var _t := T.new("dodge_arrow_test")
var _ball := Node3D.new()
var _speed := Vector3.ZERO
var _nearer := OS.get_cmdline_user_args().has("--plant-nearer-edge")
var _no_cruise := OS.get_cmdline_user_args().has("--plant-no-cruise")


class _Bus:
	signal player_hit(amount: float, source: String)
	signal near_miss(kind: String, at: Vector3)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(_ball)
	for hz in [60, 90, 120]:
		_rolling(hz)
		_beside_another(hz)
	_turning_back()
	quit(_t.verdict())


func _rolling(hz: int) -> void:
	var across := _sides(hz, -2.4, func(_age: float) -> float: return 2.4)
	_t.check("%d Hz, rolling across the middle: one side only" % hz, across == ["right"], str(across))
	var back := _sides(hz, -1.0, func(age: float) -> float: return 2.4 if age < 0.9 else -6.0)
	_t.check("%d Hz, clearly turned back: the new side, once" % hz, back == ["right", "left"], str(back))
	var shaken := _sides(hz, 0.2, func(age: float) -> float: return 3.0 if fmod(age, 0.1) < 0.05 else -3.0)
	_t.check("%d Hz, shaken on the middle line: one side only" % hz, shaken.size() == 1, str(shaken))
	_t.check("%d Hz, and each shake alone would turn the arrow" % hz, _meets_side(3.0) == 1.0 and _meets_side(-3.0) == -1.0)
	var ram := _sides(hz, -2.4, func(_age: float) -> float: return 1.8, 30.0)
	_t.check("%d Hz, across the middle ahead of a ram: one side only" % hz, ram == ["right"], str(ram))
	var turned := _ring(hz)
	_t.check("%d Hz, across the middle of a ring: the arrow never turns round" % hz, turned < 45.0, "%.1f degrees" % turned)


# The sides the arrow shows, in order, while the ball moves sideways in a lane that runs to -z.
# With `ram` a body comes down the lane at that speed once the warning is over.
func _sides(hz: int, from: float, sideways: Callable, ram := 0.0) -> Array:
	var lane := _lane()
	if ram > 0.0:
		lane.lane_front = 3.0
	var watch := _watch()
	_ball.position = Vector3(from, 1.0, -20.0)
	var seen := []
	for tick in int(3.0 * hz):
		lane.age = float(tick) / hz
		if lane.age >= WARN:
			lane.state = Hazard.LIVE
			lane.lane_front = 3.0 + ram * (lane.age - WARN) if ram > 0.0 else -1.0
		_speed = Vector3(sideways.call(lane.age), 0.0, 0.0)
		watch.step(1.0 / hz)
		var way: Dictionary = watch.escape()
		if way.is_empty():
			break
		if _nearer:
			way = NearMiss.way_out_reach(lane.descriptor(), _ball.position)
		var side := "right" if way["dir"].x > 0.9 else ("left" if way["dir"].x < -0.9 else str(way["dir"]))
		if seen.is_empty() or seen[-1] != side:
			seen.append(side)
		_ball.position += _speed / hz
	watch.free()
	lane.free()
	return seen


# The side that is shorter from where the ball meets the blow, a second before it lands.
func _meets_side(sideways: float) -> float:
	var lane := _lane()
	var d: Dictionary = lane.descriptor()
	lane.free()
	var meets := NearMiss.WayOut.meeting(d, Vector3(0.2, 1.0, -20.0), Vector3(sideways, 0.0, 0.0), 1.0)
	return signf(NearMiss.way_out(d, meets).x)


func _ring(hz: int) -> float:
	var ring := Hazard.new()
	ring.commit_annulus("slam", Threat.Type.INSTANT, Vector3(0.0, 0.0, -20.0), Vector2(0.0, 6.0), 4.0, WARN, 1.0)
	root.add_child(ring)
	var watch := _watch()
	_ball.position = Vector3(-3.0, 1.0, -19.7)
	_speed = Vector3(3.0, 0.0, 0.0)
	var first := Vector3.ZERO
	var most := 0.0
	for tick in int(WARN * hz):
		ring.age = float(tick) / hz
		watch.step(1.0 / hz)
		var dir: Vector3 = (NearMiss.way_out_reach(ring.descriptor(), _ball.position) if _nearer else watch.escape())["dir"]
		if first == Vector3.ZERO:
			first = dir
		most = maxf(most, rad_to_deg(first.angle_to(dir)))
		_ball.position += _speed / hz
	watch.free()
	ring.free()
	return most


# Another warning lies on the side the ball rolls to, and goes before the ball gets there.
func _beside_another(hz: int) -> void:
	var second := Hazard.new()
	second.commit_annulus("slag", Threat.Type.INSTANT, Vector3(HALF + 3.0, 0.0, -20.0), Vector2(0.0, 4.0), 4.0, WARN, 1.0)
	root.add_child(second)
	var there := [second]
	var seen := _sides(hz, -2.4, func(age: float) -> float:
		if age > 0.2 and not there.is_empty():
			there.pop_back().free()
		return 2.4)
	_t.check("%d Hz, another warning comes and goes beside the line: one side only" % hz, seen == ["right"], str(seen))


# Late in the warning, just inside the left edge, rolling to the right.
func _turning_back() -> void:
	_t.eq("a slow ball is shown the short way back", _late_side(1.0), "left")
	_t.eq("a fast one the way on", _late_side(CRUISE + 2.0), "right")
	_t.check("above cruise never back, however wide the line", _late_side(CRUISE + 2.0, 12.0) != "left")


func _late_side(sideways: float, half := HALF) -> String:
	var lane := _lane(half)
	lane.age = WARN - 0.05
	var watch := _watch()
	_ball.position = Vector3(1.0 - half, 1.0, -20.0)
	_speed = Vector3(sideways, 0.0, 0.0)
	watch.step(1.0 / Engine.physics_ticks_per_second)
	var dir: Vector3 = (NearMiss.way_out_reach(lane.descriptor(), _ball.position) if _nearer else watch.escape())["dir"]
	watch.free()
	lane.free()
	return "right" if dir.x > 0.9 else ("left" if dir.x < -0.9 else str(dir))


func _watch() -> Node:
	var watch := NearMiss.new()
	watch.setup(_Bus.new(), func() -> Vector3: return _ball.global_position, func() -> Vector3: return _speed,
		Callable() if _no_cruise else func() -> float: return CRUISE)
	root.add_child(watch)
	watch.set_physics_process(false)
	return watch


# 6 m wide, from 3 m behind the origin to 40 m along -z.
func _lane(half := HALF) -> Hazard:
	var lane := Hazard.new()
	lane.commit_lane("stamp", Threat.Type.LANE, Vector3.ZERO, Vector3.FORWARD, 3.0, 40.0, half, 5.0, WARN, 2.0)
	root.add_child(lane)
	return lane
