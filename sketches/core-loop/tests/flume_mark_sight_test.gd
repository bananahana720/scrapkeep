# smoke: solo timeout=180s fixed-fps=90 (stands in the pump's drum behind a plate and before a moving gate leaf)
extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Augments := preload("res://src/movement/augments.gd")
const Pressure := preload("res://src/combat/flume_pressure.gd")
const T := preload("res://tests/support/t.gd")
# Two marks fit in this time.
const WATCH := 2.0 * Pressure.ROLLS_EVERY + 0.5
var t := T.new("flume_mark_sight_test")
var game
var driver
var plate: StaticBody3D


func _initialize() -> void:
	_run.call_deferred()


func _seconds(s: float) -> void:
	for tick in roundi(s * Engine.physics_ticks_per_second):
		await physics_frame


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	await _seconds(0.1)
	game.flow.enter_stage(2, Vector3.ZERO, false)
	await _seconds(0.1)
	game.ctx.spawner.strike(game.flow.warden, "ram", 400.0)
	driver = game.flow.warden.mount_driver
	plate = StaticBody3D.new()
	plate.collision_layer = 0
	plate.collision_mask = 0
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(4.0, 4.0, 0.1)
	plate.add_child(shape)
	game.add_child(plate)
	game.player.reset_to(driver.pressure.origin + Vector3(-20, 1.05, 12))
	await _seconds(4.0)
	t.check("the leaves stand", driver.gate.shut())
	var open := await _marks(Vector3.RIGHT)
	t.check("marks come in plain sight", open.laid >= 2 and open.hidden == 0, str(open))
	var behind := await _marks(Vector3.RIGHT, true)
	t.check("no mark begins while the ball is hidden", behind.hidden > WATCH * 80.0 and behind.laid == 0, str(behind))
	var moving := await _marks(Vector3.RIGHT, false, true)
	t.check("no mark begins while a leaf moves in the picture", moving.laid == 0, str(moving))
	var away := await _marks(Vector3.LEFT, false, true)
	t.check("a leaf that moves behind the player holds nothing up", away.laid >= 2, str(away))
	game.free()
	await physics_frame
	quit(t.verdict())


func _marks(look: Vector3, covered := false, leaf_moves := false) -> Dictionary:
	game.run.hp = game.run.max_hp
	game.player.reset_to(driver.pressure.origin + Vector3(-20, 1.05, 12))
	game.camera.snap(look)
	while driver.pressure.warning > 0.0:
		await physics_frame
	var seen := {"laid": 0, "hidden": 0}
	for tick in roundi(WATCH * Engine.physics_ticks_per_second):
		var ball: Vector3 = game.player.shown_position()
		var lens: Vector3 = game.camera.cam.global_position
		plate.collision_layer = Augments.WORLD_MASK if covered else 0
		plate.look_at_from_position(ball + (lens - ball).normalized() * 1.6, lens)
		if leaf_moves:
			driver.gate.flaps[2].up = 0.5
		var before: float = driver.pressure.warning
		await physics_frame
		if _hidden():
			seen.hidden += 1
		if before == 0.0 and driver.pressure.warning > 0.0:
			seen.laid += 1
	plate.collision_layer = 0
	driver.gate.flaps[2].up = 1.0
	return seen


func _hidden() -> bool:
	var sight := PhysicsRayQueryParameters3D.create(game.camera.cam.global_position, game.player.shown_position(), Augments.WORLD_MASK)
	return not game.player.body().get_world_3d().direct_space_state.intersect_ray(sight).is_empty()
