# PLANT --plant-nearer-edge -> [a fast one the way on]
# PLANT --plant-open-ground -> [a wall on the nearer side: the other side]
# PLANT --plant-no-cruise -> [24 m/s: no way out asks the ball to turn round]
# PLANT --plant-all-solid -> [a fence that gives way is no wall]
extends SceneTree
# guards: src/combat/way_out.gd nearest pick _solid _way
# guards: src/combat/near_miss.gd setup
# guards: src/combat/combat.gd _ball_can_roll

# The dodge arrow (near_miss.gd escape, way_out.gd). It points where the ball is out soonest, changes side at
# most once while the ball rolls across the middle, and does not ask a fast ball to turn round. A side that
# ends at a wall or a drop is passed over when it is first wanted, and that is not judged again.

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
var _gives := func(body: Object) -> bool: return body.has_meta("gives") and not OS.get_cmdline_user_args().has("--plant-all-solid")
var _open_ground := OS.get_cmdline_user_args().has("--plant-open-ground")


class _Bus:
	signal player_hit(amount: float, source: String)
	signal near_miss(kind: String, at: Vector3)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_ball.freeze = true
	root.add_child(_ball)
	for hz in [60, 90, 120]:
		_rolling(hz)
		_beside_another(hz)
	_turning_back()
	_never_back()
	await _ground()
	quit(_t.verdict())


func _rolling(hz: int) -> void:
	var across := _sides(hz, -2.4, func(_age: float) -> float: return 2.4)
	_t.check("%d Hz, rolling across the middle: it changes once and shows the way on" % hz, across == ["left", "right"], str(across))
	var back := _sides(hz, -1.0, func(age: float) -> float: return 2.4 if age < 0.9 else -6.0)
	_t.check("%d Hz, clearly turned back: the new side, once" % hz, back == ["right", "left"], str(back))
	var shaken := _sides(hz, 0.2, func(age: float) -> float: return 3.0 if fmod(age, 0.1) < 0.05 else -3.0)
	_t.check("%d Hz, shaken on the middle line: one side only" % hz, shaken.size() == 1, str(shaken))
	_t.check("%d Hz, and each shake alone would turn the arrow" % hz, _meets_side(3.0) == 1.0 and _meets_side(-3.0) == -1.0)
	var ram := _sides(hz, -2.4, func(_age: float) -> float: return 1.8, 30.0)
	_t.check("%d Hz, across the middle ahead of a ram: the same" % hz, ram == ["left", "right"], str(ram))
	var turned := _ring(hz)
	_t.check("%d Hz, across the middle of a ring: it changes at most once" % hz, turned <= 1, "%d changes" % turned)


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


# The side a ball on the middle line is out of soonest, a second before the blow.
func _meets_side(sideways: float) -> float:
	var lane := _lane()
	var d: Dictionary = lane.descriptor()
	lane.free()
	return signf(NearMiss.WayOut.new().pick(d, Vector3(0.0, 1.0, -20.0), Vector3(sideways, 0.0, 0.0), 1.0, 0.0)["dir"].x)


# How often the arrow jumps to another way.
func _ring(hz: int) -> int:
	var ring := Hazard.new()
	ring.commit_annulus("slam", Threat.Type.INSTANT, Vector3(0.0, 0.0, -20.0), Vector2(0.0, 6.0), 4.0, WARN, 1.0)
	root.add_child(ring)
	var watch := _watch()
	_ball.position = Vector3(-3.0, 1.0, -19.7)
	_speed = Vector3(3.0, 0.0, 0.0)
	var last := Vector3.ZERO
	var changes := 0
	for tick in int(WARN * hz):
		ring.age = float(tick) / hz
		watch.step(1.0 / hz)
		var dir: Vector3 = (NearMiss.way_out_reach(ring.descriptor(), _ball.position) if _nearer else watch.escape())["dir"]
		changes += int(last != Vector3.ZERO and last.angle_to(dir) > PI / 6.0)
		last = dir
		_ball.position += _speed / hz
	watch.free()
	ring.free()
	return changes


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
	_t.check("%d Hz, another warning comes and goes beside the line: no other way than without it" % hz, seen == ["left", "right"], str(seen))


# Late in the warning, just inside the left edge, rolling to the right.
func _turning_back() -> void:
	_t.eq("a slow ball is shown the short way back", _late_side(1.0), "left")
	_t.eq("a fast one the way on", _late_side(CRUISE + 2.0), "right")
	_t.check("above cruise never back, however wide the line", _late_side(CRUISE + 2.0, 12.0) != "left")


# Anywhere in a lane, a ring or a band and rolling any way over open ground, there is a way out that keeps the roll.
func _never_back() -> void:
	var soonest: bool = OS.get_cmdline_user_args().has("--plant-no-cruise")
	for speed: float in [10.0, 16.0, 24.0, 45.0]:
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		var back := 0
		for i in 600:
			var middle := Vector3(0.0, 0.0, -20.0)
			var shape := [{"form": "lane", "centre": Vector3.ZERO, "dir": Vector3.FORWARD, "half_width": rng.randf_range(2.0, 10.0), "length": 40.0, "back": 0.0},
				{"form": "radial", "centre": middle, "r_out": 12.0}, {"form": "radial", "centre": middle, "r_out": 14.0, "r_in": 6.0}][i % 3] as Dictionary
			var off := Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU) * rng.randf_range(6.1, 11.9)
			var at := middle + off if i % 3 > 0 else Vector3(rng.randf_range(-0.9, 0.9) * float(shape["half_width"]), 0.0, rng.randf_range(-38.0, -2.0))
			var rolling := Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU) * speed
			var out: Vector3 = NearMiss.WayOut.nearest(shape, at)["dir"] if soonest else NearMiss.WayOut.new().pick(shape, at, rolling, 3.0, 0.0)["dir"]
			back += int(out == Vector3.ZERO or out.dot(rolling.normalized()) < -0.3)
		_t.eq("%d m/s: no way out asks the ball to turn round" % speed, back, 0)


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


func _ground() -> void:
	var floor_box := _box(Vector3(0.0, -0.5, -20.0), Vector3(40.0, 1.0, 60.0))
	_t.check("open ground: the nearer side", await _shown(1.0) == ["right"])
	# Where a ball touches a hollow bank, the spot reckoned from its middle lies a little under the ground.
	await _settle()
	_t.check("from a spot a little under the ground the ball can roll", NearMiss.WayOut.can_roll(Vector3(0.0, -0.1, -20.0), Vector3(4.0, 0.0, -20.0), _ball))
	var wall := _box(Vector3(HALF + 0.5, 2.0, -20.0), Vector3(0.4, 4.0, 60.0))
	var seen := await _shown(1.0)
	_t.check("a wall on the nearer side: the other side", seen == ["left"], str(seen))
	seen = await _shown(-1.0, 2.0)
	_t.check("rolling at the wall: the other side to the end", seen == ["left"], str(seen))
	seen = await _shown(1.0, 0.0, wall)
	_t.check("the wall goes: not judged again", seen == ["left"], str(seen))
	seen = await _shown(1.0, 0.0, null, true)
	_t.check("a wall comes: not judged again", seen == ["right"], str(seen))
	var fence := _box(Vector3(HALF + 0.5, 2.0, -20.0), Vector3(0.4, 4.0, 60.0))
	fence.set_meta("gives", true)
	seen = await _shown(1.0)
	_t.check("a fence that gives way is no wall", seen == ["right"], str(seen))
	fence.free()
	floor_box.free()
	var ledge := _box(Vector3(HALF - 20.0, -0.5, -20.0), Vector3(40.0, 1.0, 60.0))
	seen = await _shown(1.0)
	_t.check("a drop past the nearer side: the other side", seen == ["left"], str(seen))
	ledge.free()
	var ramp := _box(Vector3(0.0, -0.5, -20.0), Vector3(40.0, 1.0, 60.0), 0.45)
	seen = await _shown(1.0)
	_t.check("a slope the ball can roll up is no wall", seen == ["right"], str(seen))
	ramp.free()


# The sides shown through one warning. `goes` is taken away, or a wall put up, after the first arrow.
func _shown(from: float, sideways := 0.0, goes: Node = null, comes := false) -> Array:
	var lane := _lane()
	var watch := _watch(not _open_ground)
	var wall: Node = null
	_ball.position = Vector3(from, 2.0, -20.0)
	_speed = Vector3(sideways, 0.0, 0.0)
	await _settle()
	var seen := []
	var dt := 1.0 / Engine.physics_ticks_per_second
	for tick in int(WARN / dt):
		lane.age = tick * dt
		watch.step(dt)
		var dir: Vector3 = watch.escape()["dir"]
		var side := "right" if dir.x > 0.9 else ("left" if dir.x < -0.9 else str(dir))
		if seen.is_empty() or seen[-1] != side:
			seen.append(side)
		_ball.position += _speed * dt
		if tick == 0:
			if goes != null:
				goes.free()
			if comes:
				wall = _box(Vector3(HALF + 0.5, 2.0, -20.0), Vector3(0.4, 4.0, 60.0))
			await _settle()
	for thing in [watch, lane, wall]:
		if thing != null:
			thing.free()
	return seen


func _settle() -> void:
	for i in 3:
		await physics_frame


func _watch(on_ground := false) -> Node:
	var watch := NearMiss.new()
	watch.setup(_Bus.new(), func() -> Vector3: return _ball.global_position, func() -> Vector3: return _speed,
		Callable(),
		func(from: Vector3, to: Vector3) -> bool: return NearMiss.WayOut.can_roll(from, to, _ball, _gives) if on_ground else true)
	root.add_child(watch)
	watch.set_physics_process(false)
	return watch


# 6 m wide, from 3 m behind the origin to 40 m along -z.
func _lane(half := HALF) -> Hazard:
	var lane := Hazard.new()
	lane.commit_lane("stamp", Threat.Type.LANE, Vector3.ZERO, Vector3.FORWARD, 3.0, 40.0, half, 5.0, WARN, 2.0)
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
