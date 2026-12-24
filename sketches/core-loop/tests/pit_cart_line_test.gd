extends SceneTree
# smoke: timeout=360s

# The loaded cart on the Pit's direct line, on the real ground with the real ball.
# 1. A ball that hits it at two speeds, in its middle and half a ball off, at 60 and 120 Hz, keeps KEEP of the speed it
#    has without the cart, is not thrown up and does not stop. The cart leaves and runs ahead of it.
# 2. Its rails stop no ball, straight or aslant, and nowhere hang over the ground.
# 3. It always breaks up at the same place, short of the Warden's ground.
# 4. A slow ball that comes past beside it is not held up.
# PLANT --plant-wall -> (1) a solid stays where the cart stood

const Game := preload("res://src/game.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const T := preload("res://tests/support/t.gd")

const STAGE := 3
const CART := "moab_bench_cart"
const KEEP := 0.95
const RUN_UP_M := 9.0
# Seconds after the hit in which the ball is watched.
const WATCH_S := 1.2
const HANG_M := 0.35

var _t := T.new("pit_cart_line_test")
var _game
var _row := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	await _until(func() -> bool: return _game.flow != null)
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _ticks(20)
	var map = _game.ctx.terrain.map_for(STAGE)
	_row = map.park.fall_rows.filter(func(row: Dictionary) -> bool: return row.id == CART)[0]
	var ends: Array[Vector3] = []
	for hz: int in [60, 120]:
		Engine.physics_ticks_per_second = hz
		for speed: float in [16.0, 25.0]:
			for off: float in [0.0, _radius()]:
				ends.append(await _check_hit(hz, speed, off))
	for speed: float in [12.0, 20.0]:
		ends.append(await _check_hit(120, speed, -_radius()))
	Engine.physics_ticks_per_second = 60
	_check_end(ends, map.park.landmark)
	_check_rails()
	await _check_aslant()
	await _check_past()
	_game.queue_free()
	quit(_t.verdict())


func _radius() -> float:
	return 1.0


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _until(done: Callable, ticks := 1800) -> bool:
	for i in ticks:
		if done.call():
			return true
		await physics_frame
	return done.call()


func _fresh() -> void:
	_game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	await _until(func() -> bool: return _game.ctx.terrain.is_ready(STAGE) and _game.world.falls != null)
	await _ticks(4)


func _height(x: float, z: float) -> float:
	return _game.ctx.terrain.height(x, z)


func _clear_cart() -> void:
	for part: String in _game.world.falls.parts_of(CART):
		_game.ctx.destructibles.settle_broken(part)


# Speed and climb of the ball, one pair a tick, and whether the cart went.
func _roll(from: Vector2, way: Vector2, speed: float, seconds: float) -> Dictionary:
	var ahead := Vector3(way.x, 0.0, way.y).normalized()
	_game.player.reset_to(Vector3(from.x, _height(from.x, from.y) + 1.05, from.y), ahead * speed)
	var flat: Array[float] = []
	var up: Array[float] = []
	var hit := -1
	for i in int(seconds * Engine.physics_ticks_per_second):
		await physics_frame
		var v: Vector3 = _game.player.state.velocity
		flat.append(Vector2(v.x, v.z).length())
		up.append(v.y)
		if hit < 0 and _game.world.falls.state_of(CART) != "held":
			hit = i
	return {"flat": flat, "up": up, "hit": hit, "at": _game.player.shown_position()}


func _check_hit(hz: int, speed: float, off: float) -> Vector3:
	var tag := "%d Hz, %d m/s, %.1f m off" % [hz, int(speed), off]
	var from := Vector2(float(_row.at[0]) + off, float(_row.at[1]) - RUN_UP_M)
	var seconds := RUN_UP_M / speed + WATCH_S
	await _fresh()
	_clear_cart()
	var bare := await _roll(from, Vector2(0.0, 1.0), speed, seconds)
	await _fresh()
	if "--plant-wall" in OS.get_cmdline_user_args():
		_plant_wall()
	var got := await _roll(from, Vector2(0.0, 1.0), speed, seconds)
	_t.check("%s: the cart breaks loose" % tag, got.hit >= 0)
	var least := 1.0
	var thrown := 0.0
	for i in range(maxi(got.hit, 0), got.flat.size()):
		least = minf(least, got.flat[i] / bare.flat[i])
		thrown = maxf(thrown, got.up[i] - bare.up[i])
	_t.check("%s: the hit takes at most a twentieth of the speed" % tag, least >= KEEP, "least share %.3f" % least)
	_t.check("%s: the ball is not thrown up" % tag, thrown < 0.5, "%.2f m/s" % thrown)
	print("MEASURE %s: keeps %.1f %%, up %.2f m/s, side %.2f m, without the cart %.1f m/s at the end, with it %.1f" % [
		tag, least * 100.0, thrown, got.at.x - bare.at.x, bare.flat[-1], got.flat[-1]])
	_t.check("%s: the cart comes to its end" % tag, await _until(func() -> bool: return _game.world.falls.state_of(CART) == "down", hz * 20))
	return _game.world.falls.rest_of(CART)


func _plant_wall() -> void:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(3.0, 2.4, 1.0)
	wall.add_child(shape)
	_game.world.falls.add_child(wall)
	wall.global_position = Vector3(float(_row.at[0]), _height(float(_row.at[0]), float(_row.at[1])) + 1.2, float(_row.at[1]))


func _check_end(ends: Array[Vector3], landmark: Dictionary) -> void:
	var apart := 0.0
	for end in ends:
		apart = maxf(apart, end.distance_to(ends[0]))
	print("MEASURE ends of %d runs: %s" % [ends.size(), str(ends)])
	_t.check("ten runs, one place where it breaks up", ends.size() == 10 and apart < 0.01, "%.2f m apart" % apart)
	var room := Vector2(ends[0].x - float(landmark.at[0]), ends[0].z - float(landmark.at[1])).length() - float(landmark.reach_m)
	_t.check("that is short of the Warden's ground", room > 20.0, "%.0f m" % room)


# A rail is a straight piece between two points of the ground.
func _check_rails() -> void:
	var rails := _game.world.falls.get_node("Load_" + CART) as Node3D
	var solid: Array = rails.find_children("*", "CollisionObject3D", true, false).filter(func(body: Node) -> bool: return body.collision_layer != 0)
	_t.check("nothing of the track or the wreck is solid", solid.is_empty(), str(solid))
	var x := float(_row.at[0])
	var worst := 0.0
	var where := 0.0
	var along := -8.0
	while along < float(_row.roll_m):
		var a := float(_row.at[1]) + along
		var long := minf(4.0, float(_row.roll_m) - along)
		for i in 9:
			for side: float in [-0.72, 0.72]:
				var share := i / 8.0
				var gap := lerpf(_height(x, a), _height(x, a + long), share) - _height(x + side, a + long * share)
				if absf(gap) > absf(worst):
					worst = gap
					where = a + long * share
		along += 4.0
	print("MEASURE rails: %.2f m off the ground at most, at z %.0f" % [worst, where])
	_t.check("no rail hangs over the ground or is lost in it", absf(worst) < HANG_M, "%.2f m at z %.0f" % [worst, where])


# Over the bare track, aslant, against the same line on ground without one.
func _check_aslant() -> void:
	await _fresh()
	for degrees: float in [0.0, 20.0, 60.0]:
		var way := Vector2(0.0, 1.0).rotated(deg_to_rad(degrees))
		var got := await _roll(Vector2(0.0, -142.0) - way * 6.0 + Vector2(0.0, 6.0), way, 16.0, 0.8)
		var jolt := 0.0
		for i in range(1, got.up.size()):
			jolt = maxf(jolt, absf(got.up[i] - got.up[i - 1]))
		print("MEASURE rails at %d degrees: %.2f to %.2f m/s, jolt %.2f m/s" % [int(degrees), got.flat[0], got.flat[-1], jolt])
		_t.check("the ball rolls over the rails at %d degrees without a jolt" % int(degrees), jolt < 0.6 and got.flat[-1] > 14.0,
			"jolt %.2f, end %.1f" % [jolt, got.flat[-1]])


func _check_past() -> void:
	await _fresh()
	var got := await _roll(Vector2(3.2, -158.0), Vector2(0.0, 1.0), 4.0, 3.5)
	_t.check("a slow ball gets past beside the cart", got.at.z > -147.0 and _game.world.falls.state_of(CART) == "held", str(got.at))
	got = await _roll(Vector2(0.0, -157.0), Vector2(0.0, 1.0), 4.0, 3.0)
	print("MEASURE a ball at 4 m/s in the middle: cart %s, ball at %s" % [_game.world.falls.state_of(CART), str(got.at)])
