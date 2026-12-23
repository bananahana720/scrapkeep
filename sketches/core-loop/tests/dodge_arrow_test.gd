# PLANT --plant-nearer-edge -> [rolling across the middle: one side only]
# PLANT --plant-open-ground -> [a wall on the nearer side: the other side]
extends SceneTree

# The dodge arrow (near_miss.gd escape, way_out.gd). It points where the ball will be out soonest
# when the blow lands, keeps its side while the ball rolls across the middle, changes once when the
# ball clearly turns back, and never points at a wall, a drop or another warning.

const Hazard := preload("res://src/boss/hazard.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const NearMiss := preload("res://src/combat/near_miss.gd")
const T := preload("res://tests/support/t.gd")

const HALF := 3.0
const WARN := 2.0
const CRUISE := 14.0

var _t := T.new("dodge_arrow_test")
var _ball := RigidBody3D.new()
var _speed := Vector3.ZERO
var _nearer := OS.get_cmdline_user_args().has("--plant-nearer-edge")
var _open_ground := OS.get_cmdline_user_args().has("--plant-open-ground")


class _Bus:
	signal player_hit(amount: float, source: String)
	signal near_miss(kind: String, at: Vector3)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_ball.freeze = true
	_ball.position = Vector3(0.0, 1.0, -20.0)
	root.add_child(_ball)
	for hz in [60, 90, 120]:
		_rolling(hz)
	await _ground()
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


func _ground() -> void:
	_speed = Vector3.ZERO
	var floor_box := _box(Vector3(0.0, -0.5, -20.0), Vector3(40.0, 1.0, 60.0))
	_t.eq("open ground: the nearer side", await _side_at(1.0), "right")
	var wall := _box(Vector3(HALF + 0.5, 2.0, -20.0), Vector3(0.4, 4.0, 60.0))
	_t.eq("a wall on the nearer side: the other side", await _side_at(1.0), "left")
	var other := _box(Vector3(-HALF - 0.5, 2.0, -20.0), Vector3(0.4, 4.0, 60.0))
	var lane := _lane()
	var watch := _watch(true)
	_ball.position = Vector3(1.0, 1.0, -20.0)
	await _settle()
	watch.step(1.0 / Engine.physics_ticks_per_second)
	var way: Dictionary = watch.escape()
	_t.check("walls on both sides of a long lane: along it, not into them", absf(way["dir"].x) < 0.1 and way["dir"] != Vector3.ZERO, str(way))
	var stopper := _box(Vector3(0.0, 2.0, -20.0 - 3.0), Vector3(10.0, 4.0, 0.4))
	var stopper_back := _box(Vector3(0.0, 2.0, -20.0 + 3.0), Vector3(10.0, 4.0, 0.4))
	await _settle()
	watch.step(1.0)
	way = watch.escape()
	_t.check("shut in all round: no arrow, but the warning keeps its source", way.get("dir") == Vector3.ZERO and way.has("source"), str(way))
	for thing in [watch, lane, wall, other, stopper, stopper_back, floor_box]:
		thing.free()
	var ledge := _box(Vector3(-20.0 + HALF, -0.5, -20.0), Vector3(40.0, 1.0, 60.0))
	_t.eq("a drop past the nearer side: the other side", await _side_at(1.0), "left")
	ledge.free()
	var ramp := _box(Vector3(0.0, -0.5, -20.0), Vector3(40.0, 1.0, 60.0), 0.45)
	_t.eq("a slope the ball can roll up is no wall", await _side_at(1.0), "right")
	ramp.free()
	await _past_a_corner()
	await _turning_back()
	floor_box = _box(Vector3(0.0, -0.5, -20.0), Vector3(40.0, 1.0, 60.0))
	var second := Hazard.new()
	second.commit_annulus("slam", Threat.Type.INSTANT, Vector3(HALF + 3.0, 0.0, -20.0), Vector2(0.0, 4.0), 4.0, WARN, 1.0)
	root.add_child(second)
	_t.eq("another warning past the nearer side: the other side", await _side_at(1.0), "left")
	second.age = WARN + 0.95
	_t.eq("a warning that is over before the ball gets there closes nothing", await _side_at(1.0), "right")
	second.free()
	floor_box.free()


# A block stands beside the lane where the ball is now, not where it will roll out.
func _past_a_corner() -> void:
	var floor_box := _box(Vector3(0.0, -0.5, -20.0), Vector3(40.0, 1.0, 60.0))
	var block := _box(Vector3(HALF + 1.5, 2.0, -21.0), Vector3(3.0, 4.0, 5.0))
	var lane := _lane()
	var watch := _watch(true)
	_speed = Vector3(3.0, 0.0, 6.0)
	_ball.position = Vector3(-2.0, 1.0, -20.0)
	await _settle()
	var seen := []
	var dt := 1.0 / Engine.physics_ticks_per_second
	for tick in int(1.5 / dt):
		lane.age = tick * dt
		watch.step(dt)
		var side := signf(watch.escape()["dir"].x)
		if seen.is_empty() or seen[-1] != side:
			seen.append(side)
		_ball.position += _speed * dt
	_t.check("rolling clear of a block beside the lane: the side it rolls to, from the start", seen == [1.0], str(seen))
	_speed = Vector3.ZERO
	for thing in [watch, lane, block, floor_box]:
		thing.free()


# The side ahead of the ball is walled. A slow ball is sent back, a fast one along the lane, and
# back only when the lane is closed as well.
func _turning_back() -> void:
	var things := [_box(Vector3(0.0, -0.5, -20.0), Vector3(40.0, 1.0, 60.0)), _box(Vector3(HALF + 0.5, 2.0, -20.0), Vector3(0.4, 4.0, 60.0))]
	_speed = Vector3(3.0, 0.0, 0.0)
	_t.eq("rolling slowly at a wall: back", await _side_at(-1.0), "left")
	_speed = Vector3(CRUISE + 2.0, 0.0, 0.0)
	var fast := await _side_at(-1.0)
	_t.check("above cruise at a wall: not back while the lane is open", fast != "left" and fast != str(Vector3.ZERO), fast)
	for z in [-17.0, -23.0]:
		things.append(_box(Vector3(0.0, 2.0, z), Vector3(10.0, 4.0, 0.4)))
	_t.eq("above cruise with nothing else open: back", await _side_at(-1.0), "left")
	_speed = Vector3.ZERO
	for thing in things:
		thing.free()


func _side_at(x: float) -> String:
	var lane := _lane()
	var watch := _watch(true)
	_ball.position = Vector3(x, 2.0, -20.0)
	await _settle()
	watch.step(1.0 / Engine.physics_ticks_per_second)
	var dir: Vector3 = watch.escape().get("dir", Vector3.ZERO)
	watch.free()
	lane.free()
	return "right" if dir.x > 0.9 else ("left" if dir.x < -0.9 else str(dir))


func _settle() -> void:
	for i in 3:
		await physics_frame


func _watch(on_ground := false) -> Node:
	var watch := NearMiss.new()
	var floor_to := func(from: Vector3, to: Vector3) -> float: return NearMiss.WayOut.floor_at_end(from, to, _ball)
	watch.setup(_Bus.new(), func() -> Vector3: return _ball.global_position, func() -> Vector3: return _speed,
		floor_to if on_ground and not _open_ground else Callable(), func() -> float: return CRUISE)
	root.add_child(watch)
	watch.set_physics_process(false)
	return watch


# 6 m wide, from 3 m behind the origin to 40 m along -z.
func _lane() -> Hazard:
	var lane := Hazard.new()
	lane.commit_lane("stamp", Threat.Type.LANE, Vector3.ZERO, Vector3.FORWARD, 3.0, 40.0, HALF, 5.0, WARN, 2.0)
	root.add_child(lane)
	return lane


func _box(at: Vector3, size: Vector3, lean := 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	body.position = at
	body.rotation.z = lean
	root.add_child(body)
	return body
