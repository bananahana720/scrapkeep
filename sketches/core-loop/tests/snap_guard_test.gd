extends SceneTree

# The engine reads one step of a body's movement as its speed. A machine that is set down somewhere else in a single
# step (lifted, turned, turned with a part far out, or jumped 1.30 m as a lobber in the Pit did) never throws a ball
# resting beside it. A ball that rams or lands on a machine still strikes it, whichever step the machine jumps in.
# PLANT --plant-no-guard -> [60 Hz lifted: the resting ball is not thrown]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SnapGuard := preload("res://src/movement/snap_guard.gd")
const T := preload("res://tests/support/t.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const PIT_JUMP := Vector3(0.071663, 0.342041, 1.249008)
const HALF := Vector3(1.2, 2.0, 1.2)
const ARM_OUT := 9.0
const SLACK := 3.0
const RAM := 25.0

var t := T.new("snap_guard_test")
var game
var spot := Vector3.ZERO
var running := ""
var strikes: Array[String] = []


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
		Engine.physics_ticks_per_second = hz
		# The new rate reaches the steps already queued for this frame one frame late.
		while not is_equal_approx(root.get_physics_process_delta_time(), 1.0 / hz):
			await physics_frame
		var beside := HALF.x + Tuning.RADIUS
		await _rest(hz, "lifted", Vector3(0.0, -2.5, 0.4), func(m): m.global_position.y += 2.5)
		await _rest(hz, "turned", Vector3(0.0, 0.0, -beside - 0.1), func(m): m.rotate_y(PI * 0.25))
		await _rest(hz, "turned with a part far out", Vector3(-ARM_OUT, 0.0, -Tuning.RADIUS - 0.6), func(m): m.rotate_y(-0.2), true)
		await _rest(hz, "jumped 1.30 m", Vector3(0.0, 0.0, -beside - 0.5), func(m): m.global_position += PIT_JUMP)
		await _struck(hz, "ram", Vector3(0.0, 0.0, -10.0), Vector3(0.0, 0.0, RAM))
		await _struck(hz, "stomp", Vector3(0.0, 9.0, 0.0), Vector3(0.0, -RAM, 0.0))
	Engine.physics_ticks_per_second = original
	running = ""
	quit(t.verdict())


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
	if T.plant_active("--plant-no-guard"):
		for child in game.player.get_children():
			if is_instance_of(child, SnapGuard):
				child.free()
	game.player.struck.connect(func(_enemy: Node3D, kind: String, _force: float): strikes.append(kind))
	var home: Vector3 = game.ctx.terrain.spawn_point(1)
	var slab := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80.0, 2.0, 80.0)
	shape.shape = box
	slab.add_child(shape)
	root.add_child(slab)
	slab.global_position = Vector3(home.x, home.y + 60.0, home.z)
	spot = slab.global_position + Vector3.UP * (1.0 + Tuning.RADIUS)


# A real lobber that only this test moves, its feet on the slab.
func _machine(offset: Vector3, arm := false) -> Node3D:
	var machine: Node3D = game.combat.spawn_enemy("lobber", spot + offset + Vector3.UP * 20.0)
	machine.hp = 100000.0
	machine.set_physics_process(false)
	if arm:
		var part := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(2.0, 2.0, 1.0)
		part.shape = box
		part.position = Vector3(ARM_OUT, 0.0, 0.0)
		machine.add_child(part)
	machine.global_position = spot + offset + Vector3.UP * (HALF.y - Tuning.RADIUS + 0.02)
	return machine


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _rest(hz: int, how: String, offset: Vector3, move: Callable, arm := false) -> void:
	running = "%d Hz %s: the resting ball is not thrown" % [hz, how]
	game.player.reset_to(spot + Vector3.FORWARD * 30.0)
	var machine := _machine(offset, arm)
	await _ticks(4)
	# The lifted machine waits in the slab under the ball.
	game.player.reset_to(spot)
	await _ticks(6)
	var before: float = game.player.state.velocity.length()
	move.call(machine)
	var fastest := 0.0
	for i in 30:
		await physics_frame
		fastest = maxf(fastest, game.player.state.velocity.length())
	t.check(running, before <= SLACK and fastest <= SLACK, "%.2f m/s before, at most %.2f after" % [before, fastest])
	machine.free()
	await _ticks(2)


# The ball comes in at speed. The machine jumps in each step around the contact, one pass for each.
func _struck(hz: int, kind: String, from: Vector3, velocity: Vector3) -> void:
	running = "%d Hz %s: the machine is found standing" % [hz, kind]
	var met := await _pass(kind, from, velocity, -1)
	if not t.check(running, met > 0, "struck after %d steps" % met):
		return
	for early in range(-2, 5):
		running = "%d Hz %s: a machine that jumps %d steps before the contact is still struck" % [hz, kind, early]
		var hit := await _pass(kind, from, velocity, met - early)
		t.check(running, hit > 0, "struck after %d steps, standing after %d" % [hit, met])


# Steps until the ball's strike, 0 for a ball that went through.
func _pass(kind: String, from: Vector3, velocity: Vector3, jump_on: int) -> int:
	var machine := _machine(Vector3.ZERO)
	game.player.reset_to(spot + from + Vector3.FORWARD * 20.0)
	await _ticks(4)
	strikes.clear()
	game.player.reset_to(spot + from, velocity)
	var met := 0
	for i in range(1, Engine.physics_ticks_per_second):
		if i == jump_on:
			machine.global_position += Vector3(PIT_JUMP.x, PIT_JUMP.y, -PIT_JUMP.z)
		await physics_frame
		if strikes.has(kind):
			met = i
			break
	machine.free()
	await _ticks(2)
	return met
