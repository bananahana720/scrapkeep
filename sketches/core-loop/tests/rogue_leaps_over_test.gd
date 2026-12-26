# smoke: timeout=240s
extends SceneTree

# The crane on its way home leaps over a wall that is low enough and past one that is not, at 60, 90 and 120 Hz: it never
# flies into what is built. Seen before the leap, that is: the plant sets the wall up once the crane is in the air.
# PLANT --plant-late-wall -> [60 Hz, over a wall of 22 m: it does not fly into it]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const OPEN_GROUND := Vector2(0.0, 420.0)
const HOME_M := 140.0
const WALL_M := 35.0
# How it gets by -> how high and how wide the wall is.
const WALLS := {"over a wall of 22 m": Vector2(22.0, 60.0), "past a wall of 70 m": Vector2(70.0, 24.0)}
const BESIDE_M := 24.0
const LEAPS_WITHIN_S := 8.0

var t := T.new("rogue_leaps_over_test")
var game
var late: bool = T.plant_active("--plant-late-wall")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(1)
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	Engine.max_physics_steps_per_frame = 8
	game.flow.enter_stage(1, Vector3.ZERO, false)
	for i in 3000:
		await physics_frame
		if i > 5 and game.ctx.terrain.rows_ready(1) and game.ctx.terrain.is_ready(1) and game.flow.in_play():
			break
	var usual := Engine.physics_ticks_per_second
	for hz in RATES:
		Engine.physics_ticks_per_second = hz
		for how in WALLS:
			await _leaps(hz, how)
	Engine.physics_ticks_per_second = usual
	game.free()
	quit(t.verdict())


func _wall(tall: float, wide: float) -> StaticBody3D:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(wide, tall * 2.0, 4.0)
	shape.shape = box
	wall.add_child(shape)
	root.add_child(wall)
	wall.global_position = game.ctx.terrain.drop_point(OPEN_GROUND.x, OPEN_GROUND.y - WALL_M, 0.0)
	return wall


func _leaps(hz: int, how: String) -> void:
	var says := "%d Hz, %s: " % [hz, how]
	game.player.reset_to(game.ctx.terrain.drop_point(OPEN_GROUND.x, OPEN_GROUND.y + BESIDE_M, Tuning.RADIUS + 0.05))
	game.camera.snap(Vector3.FORWARD)
	var wall: StaticBody3D = null if late else _wall(WALLS[how].x, WALLS[how].y)
	var rogue: Node3D = game.ctx.spawner.spawn_enemy("rogue_crane", game.ctx.terrain.drop_point(OPEN_GROUND.x, OPEN_GROUND.y, 2.4))
	rogue.take_place({"at": [OPEN_GROUND.x, OPEN_GROUND.y - HOME_M]})
	rogue.begin_act(rogue.Act.OPEN)
	for i in hz:
		await physics_frame
	var stood := rogue.global_position
	rogue.go_home()
	var flew := false
	var into := 0
	var far := 0.0
	for i in roundi(LEAPS_WITHIN_S * hz):
		await physics_frame
		if not is_instance_valid(rogue) or (flew and not rogue.in_flight()):
			break
		far = maxf(far, rogue.global_position.distance_to(stood))
		if rogue.in_flight():
			if wall == null:
				wall = _wall(WALLS[how].x, WALLS[how].y)
			flew = true
			for k in rogue.get_slide_collision_count():
				into += int(rogue.get_slide_collision(k).get_collider() == wall)
	t.check(says + "it leaps", flew)
	t.check(says + "it does not fly into it", into == 0, "%d ticks" % into)
	t.check(says + "it gets on its way", far > WALL_M, "%.0f m" % far)
	if is_instance_valid(rogue):
		rogue.queue_free()
	wall.queue_free()
	await physics_frame
	await physics_frame
