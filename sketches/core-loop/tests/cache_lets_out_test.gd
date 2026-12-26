# smoke: solo timeout=900s fixed-fps=90
extends SceneTree

# A ball that has got into a walled cache over its walls is never held there. The front wall gives way before it from
# inside, at any speed and at a mere touch, and costs it nothing. That opens nothing: the wall stands again behind it, no
# prize comes out, and from outside the wall still asks for its hit.
# Asked in full at the Sinkhole's balcony, over which balls roll: every way of the stick, from four places, at three
# physics rates. Then once at every other walled cache of the six parks into which a ball let down from above comes. A
# room whose roof keeps it out everywhere is only counted, and so is a front that stands alone with open ground beside it.
# `-- --rate=60` asks one physics rate, `--stage=4` one park.
# PLANT --plant-shut -> [the stick alone brings it out], [the wall costs no speed]: a solid stands where the wall is

const ChildRuns := preload("res://tests/trees/child_runs.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

const BALCONY := "caisson_balcony_cache"
const BALCONY_STAGE := 4
const RATES := [60, 90, 120]
const STAGES := [1, 2, 3, 4, 5, 6]
const WAYS := 8
# In the cache's own frame, whose front looks along +z: the middle, by the wall, and in two corners.
const SPOTS := [Vector2(0.0, -4.0), Vector2(0.0, -1.6), Vector2(-4.8, -6.5), Vector2(4.8, -2.0)]
const SPEEDS := [0.5, 3.0, 8.0, 20.0, 45.0]
const DROP_M := 4.0
const HELD_S := 2.0
const OUT_S := 4.0
const KEEP := 0.95
# A ball let down from HIGH_M over the floor is in the room if it comes lower than IN_M.
const HIGH_M := 45.0
const IN_M := 3.0
# A ball that can roll this far to any side from the middle is not held.
const FREE_M := 16.0

var _t := T.new("cache_lets_out_test")
var _game
var _player
var _source := Intent.Scripted.new()
var _hz := 90
var _done: Array = []
var _planted: StaticBody3D


func _initialize() -> void:
	var stage := 0
	var rate := 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--rate="):
			rate = int(arg.trim_prefix("--rate="))
		if arg.begins_with("--stage="):
			stage = int(arg.trim_prefix("--stage="))
	if rate == 0 and stage == 0:
		_all()
		return
	_hz = rate if rate > 0 else 90
	Engine.physics_ticks_per_second = _hz
	_run.call_deferred(stage)


func _all() -> void:
	var jobs := []
	for rate: int in RATES:
		jobs.append(["--rate=%d" % rate])
	for stage: int in STAGES:
		jobs.append(["--stage=%d" % stage])
	var results := ChildRuns.run(jobs.map(func(args: Array) -> Dictionary:
		return {"script": "res://tests/cache_lets_out_test.gd", "args": args + Array(OS.get_cmdline_user_args())}), 400.0, 3)
	for i in jobs.size():
		for line in String(results[i]["log"]).split("\n"):
			if line.begins_with("CACHE") or "-> " in line or "SCRIPT ERROR" in line:
				print(line)
		_t.check("%s: no walled cache holds a ball" % jobs[i][0], results[i]["code"] == 0 and not results[i]["timed_out"])
	quit(_t.verdict())


func _run(stage: int) -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_player = _game.player
	_player.source = _source
	_game.events.activity_done.connect(func(id: String, _at: Vector3) -> void: _done.append(id))
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	_game.flow.enter_stage(stage if stage > 0 else BALCONY_STAGE, Vector3.ZERO, false)
	for i in 6000:
		if i > 40 and _game.ctx.terrain.is_ready(_game.run.stage):
			break
		await physics_frame
	_game.world.activities.finish_build()
	await _ticks(5)
	var walled: Array = _game.world.activities.sites.filter(func(s) -> bool: return s.wall != null and not s.done)
	_t.check("the park has walled caches", not walled.is_empty())
	if stage > 0:
		var closed := 0
		var alone := 0
		for s in walled:
			var ways := _ways_in(s)
			print("CACHE park %d, %s %s: a ball from above comes in at %d of 35 places" % [stage, s.given_id, s.row_id, ways])
			# Only a room with a front of its own is built with a roof.
			_t.check("%s %s: a cache of plain walls is open above" % [s.given_id, s.row_id], ways > 0 or s.has_meta("front_state"))
			if ways == 0:
				closed += 1
				continue
			var free := _free_sides(s)
			_t.check("%s %s: a cache of plain walls is shut on every side" % [s.given_id, s.row_id], free == 0 or s.has_meta("front_state"), "%d of 16 free" % free)
			if free > 0:
				alone += 1
				print("CACHE park %d, %s: a front that stands alone, %d of 16 ways are free" % [stage, s.row_id, free])
				continue
			await _once(s)
		print("CACHE park %d: %d walled caches, %d closed above, %d fronts that stand alone" % [stage, walled.size(), closed, alone])
	else:
		var here: Array = walled.filter(func(s) -> bool: return s.row_id == BALCONY)
		_t.eq("the balcony's cache stands", here.size(), 1)
		await _in_full(here[0])
	_game.queue_free()
	quit(_t.verdict())


func _in_full(s) -> void:
	_plant(s)
	var slowest := 0.0
	for spot: Vector2 in SPOTS:
		for k in WAYS:
			var way := Vector2.UP.rotated(k * TAU / WAYS)
			var label := "from %s, stick %d" % [spot, k * 360 / WAYS]
			_drop(s, spot)
			await _ticks(_hz)
			# A ball that lies at the wall has it sunk before it already.
			_t.check("%s: the ball lies in the shut room" % label, _in_room(s) and (s.wall.visible or spot.y > -3.0), str(_local(s).snappedf(0.1)))
			_source.hold = {"move": way}
			var after := await _out(s, HELD_S)
			# A stick that points at another wall holds the ball against that one. The next try is the way out.
			if after < 0.0:
				_source.hold = {"move": _stick(s.global_basis.z)}
				after = await _out(s, OUT_S)
			_source.hold = {}
			slowest = maxf(slowest, after)
			_t.check("%s: the stick alone brings it out" % label, after >= 0.0, "%.1f s, at %s" % [after, _local(s).snappedf(0.1)])
			await _shut_again(s, label)
	print("CACHE %d Hz: %d drops, out %.1f s after the stick points there at most" % [_hz, SPOTS.size() * WAYS, slowest])
	for speed: float in SPEEDS:
		await _costs_nothing(s, speed)
	await _from_outside(s)


# At how many places over the room's floor a ball let down from above comes in.
func _ways_in(s) -> int:
	var ask := _ball_query()
	ask.motion = Vector3.DOWN * HIGH_M
	var space := root.get_world_3d().direct_space_state
	var ways := 0
	for x in range(-3, 4):
		for z in range(1, 6):
			var at: Vector3 = s.to_global(Vector3(x * 1.4, 0.0, -_half_z(s) - z * 1.25))
			ask.transform = Transform3D(Basis.IDENTITY, Vector3(at.x, _ground(at) + HIGH_M, at.z))
			var share := space.cast_motion(ask)
			if share[0] > 0.0 and HIGH_M * (1.0 - share[0]) < IN_M:
				ways += 1
	return ways


# Of 16 ways over the ground from the middle of the room, those on which nothing stops a ball.
func _free_sides(s) -> int:
	var ask := _ball_query()
	var middle: Vector3 = s.to_global(Vector3(0.0, 0.0, -4.0))
	ask.transform = Transform3D(Basis.IDENTITY, Vector3(middle.x, _ground(middle) + 1.15, middle.z))
	var free := 0
	for k in 16:
		ask.motion = Vector3.BACK.rotated(Vector3.UP, k * TAU / 16) * FREE_M
		if root.get_world_3d().direct_space_state.cast_motion(ask)[0] >= 1.0:
			free += 1
	return free


func _ball_query() -> PhysicsShapeQueryParameters3D:
	var ball := SphereShape3D.new()
	ball.radius = 1.0
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = ball
	ask.collision_mask = _player.body().collision_mask
	ask.exclude = [_player.body().get_rid()]
	return ask


func _once(s) -> void:
	_plant(s)
	var label: String = "%s %s" % [s.given_id, s.row_id]
	# Close by the wall: in one closed room of the dam a leg of the gantry stands behind this place.
	_put(s, Vector2(0.0, -_half_z(s) - 1.25), 0.5)
	_source.hold = {"move": _stick(s.global_basis.z)}
	var after := await _out(s, OUT_S)
	_source.hold = {}
	_t.check("%s: the stick alone brings it out" % label, after >= 0.0, "%.1f s, at %s" % [after, _local(s).snappedf(0.1)])
	await _shut_again(s, label)


# The same roll with the wall's solid taken away is what it is held against.
func _costs_nothing(s, speed: float) -> void:
	var ends := []
	for free: bool in [true, false]:
		_solid(s.wall, not free)
		if _planted != null:
			_solid(_planted, not free)
		_put(s, Vector2(0.0, -3.0), speed)
		var speeds := []
		for i in roundi(_hz * minf(2.0, 8.0 / speed)):
			await physics_frame
			speeds.append(_player.state.velocity.length())
		ends.append(speeds)
		_solid(s.wall, true)
	var least := 1.0
	for i in ends[0].size():
		if ends[0][i] > 1.0:
			least = minf(least, ends[1][i] / ends[0][i])
	print("CACHE %d Hz: out at %.1f m/s keeps %.1f %%" % [_hz, speed, least * 100.0])
	_t.check("out at %.1f m/s the wall costs no speed" % speed, least >= KEEP, "%.3f" % least)
	await _shut_again(s, "out at %.1f m/s" % speed)


# By its shapes: the layer of the wall is the game's own to switch.
func _solid(body: Node, on: bool) -> void:
	for shape in body.find_children("*", "CollisionShape3D", false, false):
		shape.disabled = not on


func _shut_again(s, label: String) -> void:
	_player.reset_to(s.to_global(Vector3(0.0, 0.0, 14.0)) + Vector3.UP * 3.0, Vector3.ZERO)
	await _ticks(roundi(_hz * 0.7))
	var ray := PhysicsRayQueryParameters3D.create(s.to_global(Vector3(0.0, 3.0, _half_z(s) + 0.3)), s.to_global(Vector3(0.0, 3.0, 0.0)))
	ray.exclude = [_player.body().get_rid()]
	var hit := root.get_world_3d().direct_space_state.intersect_ray(ray)
	_t.check("%s: the wall stands again and nothing is won" % label, hit.get("collider") == s.wall and s.wall.visible
			and not s.done and s.pickup == null and _done.is_empty(), "%s, done %s" % [hit.get("collider"), s.done])


func _from_outside(s) -> void:
	var bar: float = _game.world.activities.ram_bar(s)
	for share: float in [0.85, 1.15]:
		_put(s, Vector2(0.0, 7.0), -bar * share)
		for i in roundi(_hz * 1.0):
			if _local(s).z > 3.0:
				_player.set_velocity_now(-s.global_basis.z * bar * share)
			await physics_frame
			if s.done:
				break
		if share < 1.0:
			_t.check("from outside a hit under the bar leaves it shut", not s.done and s.wall.visible and _local(s).z > 0.5, str(_local(s)))
		else:
			_t.check("from outside a hit over the bar opens it", s.done and not s.wall.visible)
			await _ticks(5)
			_t.check("and then the prize is there", s.pickup != null and _done == ["cracked_cache"], str(_done))


func _plant(s) -> void:
	if not T.plant_active("--plant-shut"):
		return
	var solid := StaticBody3D.new()
	solid.add_child((s.wall.find_children("*", "CollisionShape3D", false, false)[0] as CollisionShape3D).duplicate())
	s.add_child(solid)
	solid.position = s.wall.position
	_planted = solid


func _half_z(s) -> float:
	return ((s.wall.find_children("*", "CollisionShape3D", false, false)[0] as CollisionShape3D).shape as BoxShape3D).size.z * 0.5


func _local(s) -> Vector3:
	return s.to_local(_player.ball_position())


func _in_room(s) -> bool:
	return _local(s).z < 0.0


func _ground(at: Vector3) -> float:
	return _game.ctx.terrain.height(at.x, at.z)


func _drop(s, spot: Vector2) -> void:
	var at: Vector3 = s.to_global(Vector3(spot.x, 0.0, spot.y))
	_player.reset_to(Vector3(at.x, _ground(at) + DROP_M, at.z), Vector3.ZERO)


# On the ground, rolling out of the front at `speed`.
func _put(s, spot: Vector2, speed: float) -> void:
	var at: Vector3 = s.to_global(Vector3(spot.x, 0.0, spot.y))
	_player.reset_to(Vector3(at.x, _ground(at) + 1.03, at.z), s.global_basis.z * speed)


# The stick that rolls the ball that way over the ground, as the camera stands.
func _stick(way: Vector3) -> Vector2:
	var yaw: float = _game.camera.yaw
	return Vector2(way.dot(Vector3(cos(yaw), 0.0, -sin(yaw))), way.dot(Vector3(-sin(yaw), 0.0, -cos(yaw)))).normalized()


# Seconds until the ball is out before the front, or -1.
func _out(s, within: float) -> float:
	for i in roundi(within * _hz):
		await physics_frame
		if _local(s).z > _half_z(s) + 1.5:
			return float(i) / _hz
	return -1.0


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame
