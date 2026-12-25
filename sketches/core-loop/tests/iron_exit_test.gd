extends SceneTree

# A machine that walked into something solid while it was far away comes out over several steps once it is near, not in
# one. Only the push has a pace, and on its way out it neither pushes the ball nor strikes. A ball that rams it meanwhile
# strikes it once. Iron that comes over a machine already near counts too, a brush with a ledge does not.
# --hz=90 runs one rate alone.
# PLANT --plant-one-step -> [60 Hz lobber in a block: the push stays under its pace]
# PLANT --plant-no-first-step -> [60 Hz lobber in the edge of a block: the push stays under its pace]
# PLANT --plant-no-late-shove -> [60 Hz lobber in a block that comes later: the push stays under its pace]
# PLANT --plant-stays-waiting -> [60 Hz a lobber wedged for good: it fights after 1.5 s]
# PLANT --plant-through-ball -> [60 Hz a ball over it: it is not lifted]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const IronExit := preload("res://src/combat/iron_exit.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const T := preload("res://tests/support/t.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const KINDS := ["lobber", "chaser"]
const FREE_M := 0.05
const RAM := 25.0

var t := T.new("iron_exit_test")
var game
var spot := Vector3.ZERO
var running := ""
var strikes: Array[String] = []


class OneStep:
	extends IronExit

	func settle(_body: CharacterBody3D, _start: Vector3, _speed: float, _ball: Vector3, _fresh: bool) -> void:
		pass


class NoFirstStep:
	extends IronExit

	func settle(body: CharacterBody3D, start: Vector3, speed: float, ball: Vector3, _fresh: bool) -> void:
		super(body, start, speed, ball, false)


class NoLateShove:
	extends IronExit

	func settle(body: CharacterBody3D, start: Vector3, speed: float, ball: Vector3, fresh: bool) -> void:
		if fresh or inside:
			super(body, start, speed, ball, fresh)


class StaysWaiting:
	extends IronExit

	func settle(body: CharacterBody3D, start: Vector3, speed: float, ball: Vector3, fresh: bool) -> void:
		var waited := waits
		super(body, start, speed, ball, fresh)
		waits = inside and (waited or waits)


class ThroughBall:
	extends IronExit

	func _under_ball(_body: CharacterBody3D, _from: Vector3, step: Vector3, _ball: Vector3) -> Vector3:
		return step


func _initialize() -> void:
	_run.call_deferred()


# SolidWatch ends a headless run at the first throw. The case it stopped in is the red one.
func _finalize() -> void:
	if running != "":
		t.check(running, false, "the run was stopped by a solid contact")
		t.verdict()


func _run() -> void:
	await _boot()
	var original := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		if not _wanted(hz):
			continue
		Engine.physics_ticks_per_second = hz
		# The new rate reaches the steps already queued for this frame one frame late.
		while not is_equal_approx(root.get_physics_process_delta_time(), 1.0 / hz):
			await physics_frame
		for kind in KINDS:
			await _comes_out(hz, kind, "a block", func(at): return [_block(at + Vector3.BACK * 0.6, Vector3(12.0, 6.0, 4.0))])
			await _comes_out(hz, kind, "a ramp", func(at): return [_ramp(at)])
			await _comes_out(hz, kind, "a sheet through its middle", func(at): return [_sheet(at)])
			await _comes_out(hz, kind, "the edge of a block", _edge.bind(1.3 if kind == "lobber" else 1.0))
			await _comes_out(hz, kind, "a block that comes later", func(at): return [_block(at + Vector3.BACK * 0.6, Vector3(12.0, 6.0, 4.0))], true)
		await _brushes(hz)
		await _comes_out(hz, "lobber", "a wedge", func(at): return [
			_block(at + Vector3.BACK * 1.6, Vector3(12.0, 6.0, 2.0)), _block(at + Vector3.FORWARD * 1.6, Vector3(12.0, 6.0, 2.0))])
		await _wedged(hz)
		await _resting_ball(hz)
		await _ball_above(hz)
		await _rammed(hz)
	Engine.physics_ticks_per_second = original
	running = ""
	quit(t.verdict())


func _wanted(hz: int) -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--hz="):
			return arg == "--hz=%d" % hz
	return true


func _boot() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "slice"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.run.set_max_hp(99999.0)
	game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	await physics_frame
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	game.player.struck.connect(func(_enemy: Node3D, kind: String, _force: float): strikes.append(kind))
	var home: Vector3 = game.ctx.terrain.spawn_point(1)
	spot = Vector3(home.x, home.y + 61.0, home.z)
	_block(spot + Vector3.DOWN, Vector3(120.0, 2.0, 120.0))


# `at` is the middle of its foot, but the slab's own is its middle.
func _block(at: Vector3, size: Vector3) -> StaticBody3D:
	var shape := BoxShape3D.new()
	shape.size = size
	return _solid(at + (Vector3.UP * size.y * 0.5 if size.x < 100.0 else Vector3.ZERO), shape)


# A hand's breadth into the side of a machine this wide.
func _edge(at: Vector3, radius: float) -> Array:
	return [_block(at + Vector3.BACK * (radius + 1.65), Vector3(12.0, 6.0, 4.0))]


# A bare sheet of iron on a slope, as the hoist's ramps are: there is no inside to it.
func _ramp(at: Vector3) -> StaticBody3D:
	var sheet := ConcavePolygonShape3D.new()
	sheet.backface_collision = true
	var a := Vector3(-8.0, -0.5, -6.0)
	var b := Vector3(8.0, -0.5, -6.0)
	var c := Vector3(8.0, 4.0, 6.0)
	var d := Vector3(-8.0, 4.0, 6.0)
	sheet.set_faces(PackedVector3Array([a, b, c, a, c, d]))
	return _solid(at, sheet)


# It pushes to both sides alike.
func _sheet(at: Vector3) -> StaticBody3D:
	var sheet := ConcavePolygonShape3D.new()
	sheet.backface_collision = true
	var a := Vector3(-8.0, -0.5, 0.0)
	var b := Vector3(8.0, -0.5, 0.0)
	var c := Vector3(8.0, 4.5, 0.0)
	var d := Vector3(-8.0, 4.5, 0.0)
	sheet.set_faces(PackedVector3Array([a, b, c, a, c, d]))
	return _solid(at, sheet)


func _solid(at: Vector3, shape: Shape3D) -> StaticBody3D:
	var body := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	root.add_child(body)
	body.global_position = at
	return body


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


# It stands on the slab as a distant one, the iron is built round it, and it turns near. `late`: it was near before.
func _machine(kind: String, build: Callable, late := false) -> Array:
	var machine: Node3D = game.combat.spawn_enemy(kind, spot + Vector3.UP * 3.0)
	machine.hp = 100000.0
	if T.plant_active("--plant-through-ball"):
		machine.iron_exit = ThroughBall.new()
	if T.plant_active("--plant-one-step"):
		machine.iron_exit = OneStep.new()
	if T.plant_active("--plant-no-first-step"):
		machine.iron_exit = NoFirstStep.new()
	if T.plant_active("--plant-stays-waiting"):
		machine.iron_exit = StaysWaiting.new()
	if T.plant_active("--plant-no-late-shove"):
		machine.iron_exit = NoLateShove.new()
	await _ticks(Engine.physics_ticks_per_second)
	machine.set_physics_process(false)
	machine.global_position = spot + Vector3.UP * (machine.global_position.y - spot.y)
	await _ticks(2)
	var iron: Array = build.call(spot)
	await _ticks(2)
	if not late:
		machine.set_lod_tier(Enemy.LodTier.FAR)
		machine.set_lod_tier(Enemy.LodTier.NEAR)
	machine.set_physics_process(true)
	return [machine, iron]


func _depth(machine: Node3D) -> float:
	var query := PhysicsTestMotionParameters3D.new()
	query.from = machine.global_transform
	query.motion = Vector3.ZERO
	query.recovery_as_collision = true
	var result := PhysicsTestMotionResult3D.new()
	PhysicsServer3D.body_test_motion(machine.get_rid(), query, result)
	return maxf(result.get_travel().length(), result.get_collision_depth() if result.get_collision_count() > 0 else 0.0)


func _comes_out(hz: int, kind: String, what: String, build: Callable, late := false) -> void:
	var name := "%d Hz %s in %s" % [hz, kind, what]
	running = name + ": the push stays under its pace"
	game.player.reset_to(spot + Vector3(30.0, Tuning.RADIUS, 0.0))
	var made: Array = await _machine(kind, build, late)
	var machine: Node3D = made[0]
	var blows := [0]
	machine.hit_player.connect(func(_amount: float, _shove: Vector3): blows[0] += 1)
	var began := _depth(machine)
	var slams: int = machine.wall_slams
	var fastest := 0.0
	var out := -1.0
	var blows_inside := 0
	for i in 2 * hz:
		var was := machine.global_position
		var own: float = machine.velocity.length()
		await physics_frame
		fastest = maxf(fastest, was.distance_to(machine.global_position) * hz - own)
		if out < 0.0 and _depth(machine) <= FREE_M and not machine.iron_exit.inside:
			out = float(i + 1) / hz
			blows_inside = blows[0]
	t.check(running, began > FREE_M and fastest <= IronExit.PACE_MPS + 1.0, "%.2f m deep, at most %.1f m/s over its own" % [began, fastest])
	t.check(name + ": it is out in time", out > 0.0 and out <= 1.5, "%.2f s" % out)
	t.check(name + ": it stays above the floor", machine.global_position.y > spot.y, str(machine.global_position - spot))
	t.check(name + ": it strikes nothing on the way and slams no wall", blows_inside == 0 and machine.wall_slams == slams)
	_clear(made)
	await _ticks(2)


# What every landing does: it is set right at once, and goes on fighting.
func _brushes(hz: int) -> void:
	var name := "%d Hz a lobber that brushes a ledge" % hz
	running = name + ": it goes on fighting"
	game.player.reset_to(spot + Vector3(30.0, Tuning.RADIUS, 0.0))
	var made: Array = await _machine("lobber", _edge.bind(1.3), true)
	var machine: Node3D = made[0]
	var began := _depth(machine)
	var fights := true
	for i in 4:
		await physics_frame
		fights = fights and machine.in_play()
	t.check(running, began > FREE_M and fights and _depth(machine) <= FREE_M, "%.2f m deep, %.2f m after" % [began, _depth(machine)])
	_clear(made)
	await _ticks(2)


# Between two walls too high to climb out of. At 60 Hz the engine throws it from one to the other each step for good.
func _wedged(hz: int) -> void:
	var name := "%d Hz a lobber wedged for good" % hz
	running = name + ": it fights after 1.5 s"
	game.player.reset_to(spot + Vector3(30.0, Tuning.RADIUS, 0.0))
	var made: Array = await _machine("lobber", func(at): return [
		_block(at + Vector3.BACK * 2.85, Vector3(12.0, 60.0, 4.0)), _block(at + Vector3.FORWARD * 2.55, Vector3(12.0, 60.0, 4.0))])
	var machine: Node3D = made[0]
	await physics_frame
	var waited: bool = not machine.in_play()
	await _ticks(int(1.5 * hz))
	var fights := true
	for i in hz / 2:
		await physics_frame
		fights = fights and machine.in_play()
	t.check(running, waited and fights, "waited at first: %s, still in the walls: %s" % [waited, machine.iron_exit.inside])
	_clear(made)
	await _ticks(2)


# The ball rests where the block would let the machine out soonest.
func _resting_ball(hz: int) -> void:
	var name := "%d Hz a ball in the way" % hz
	running = name + ": it is not pushed"
	game.player.reset_to(spot + Vector3(30.0, Tuning.RADIUS, 0.0))
	var made: Array = await _machine("lobber", func(at): return [_block(at + Vector3.BACK * 0.6, Vector3(12.0, 6.0, 4.0))])
	var machine: Node3D = made[0]
	var rest := spot + Vector3(0.0, Tuning.RADIUS, -machine.radius - Tuning.RADIUS - 0.6)
	game.player.reset_to(rest)
	strikes.clear()
	var fastest := 0.0
	var nearest := INF
	var out := -1.0
	for i in 2 * hz:
		await physics_frame
		if out < 0.0:
			fastest = maxf(fastest, game.player.state.velocity.length())
			var to: Vector3 = game.player.shown_position() - machine.global_position
			nearest = minf(nearest, maxf(absf(to.x), absf(to.z)))
		if out < 0.0 and _depth(machine) <= FREE_M and not machine.iron_exit.inside:
			out = float(i + 1) / hz
	t.check(running, fastest <= 1.0, "%.2f m/s" % fastest)
	t.check(name + ": the machine does not come through it", nearest > machine.radius, "%.2f m" % nearest)
	t.check(name + ": it is out in time", out > 0.0 and out <= 1.5, "%.2f s" % out)
	_clear(made)
	await _ticks(2)


# Wedged between two walls it can only go up, and the ball lies in the groove on top.
func _ball_above(hz: int) -> void:
	var name := "%d Hz a ball over it" % hz
	running = name + ": it is not lifted"
	game.player.reset_to(spot + Vector3(30.0, Tuning.RADIUS, 0.0))
	var made: Array = await _machine("lobber", func(at): return [
		_block(at + Vector3.BACK * 1.6, Vector3(12.0, 6.0, 2.0)), _block(at + Vector3.FORWARD * 1.6, Vector3(12.0, 6.0, 2.0))])
	var machine: Node3D = made[0]
	game.player.reset_to(spot + Vector3(0.0, 6.0 + Tuning.RADIUS, 0.0))
	var fastest := 0.0
	var highest := -INF
	var rose := 0.0
	var foot := machine.global_position.y
	for i in 2 * hz:
		await physics_frame
		rose = maxf(rose, machine.global_position.y - foot)
		# The ball first settles into the groove.
		if i > hz / 3:
			fastest = maxf(fastest, game.player.state.velocity.length())
			highest = maxf(highest, game.player.shown_position().y - spot.y - 6.0)
	t.check(running, fastest <= 1.0 and highest <= Tuning.RADIUS + 0.05, "%.2f m/s, %.2f m over the walls, the machine rose %.2f m" % [fastest, highest, rose])
	t.check(name + ": the machine does go up to it", rose > 1.0, "%.2f m" % rose)
	t.check(name + ": it fights again in time", not machine.iron_exit.waits)
	_clear(made)
	await _ticks(2)


func _rammed(hz: int) -> void:
	var name := "%d Hz a ball that rams it on its way out" % hz
	running = name + ": it strikes once"
	game.player.reset_to(spot + Vector3(30.0, Tuning.RADIUS, 0.0))
	var made: Array = await _machine("lobber", func(at): return [_block(at + Vector3.BACK * 1.4, Vector3(12.0, 6.0, 4.0))])
	var machine: Node3D = made[0]
	strikes.clear()
	game.player.reset_to(spot + Vector3(0.0, Tuning.RADIUS, -machine.radius - Tuning.RADIUS - 1.0), Vector3(0.0, 0.0, RAM))
	var was_inside := false
	var fastest := 0.0
	for i in hz:
		await physics_frame
		if strikes.is_empty():
			was_inside = machine.iron_exit.inside
		fastest = maxf(fastest, game.player.state.velocity.length())
	t.check(running, strikes == ["ram"] and was_inside, "%s, still inside when struck: %s" % [strikes, was_inside])
	t.check(name + ": it is not thrown", fastest <= RAM + 1.0, "%.2f m/s" % fastest)
	_clear(made)
	await _ticks(2)


func _clear(made: Array) -> void:
	made[0].free()
	for body in made[1]:
		body.free()
