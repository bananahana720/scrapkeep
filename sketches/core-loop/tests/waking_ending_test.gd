extends SceneTree

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Finale := preload("res://src/boss/waking_finale.gd")
const Floors := preload("res://src/boss/waking_floors.gd")
const T := preload("res://tests/support/t.gd")

# The last scene as the player's own camera sees it. Whoever only lets the ball roll on, slow or
# fast, along the look or while turning it, keeps the hammer and the last bolt in the picture
# until the bolt is home. --plant-still-machine leaves both where they first stood.
#
# Evidence limit: points on the screen, headless. Whether something stands before them is for the film.

const EDGE := 0.02

var t := T.new("waking_ending_test")
var game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	for ride: Vector2 in [Vector2(15.0, 0.0), Vector2(26.0, 0.0), Vector2(15.0, 0.35), Vector2(12.0, -0.8)]:
		await _roll_on(ride.x, ride.y)
	game.free()
	quit(t.verdict())


func _roll_on(speed: float, turn: float) -> void:
	Harness.boot(game)
	Harness.enter_world(game, 2)
	var boss = Harness.module(game, 2)
	boss.jump_to_phase(4)
	for i in 60:
		await physics_frame
	var f: Floors = boss.floors
	var way := f.ramp_at(5.1) - f.ramp_at(5.0)
	game.player.reset_to(boss.arena_center() + f.ramp_at(5.0) + Vector3.UP, way.normalized() * speed)
	game.ctx.camera.snap((way * Vector3(1, 0, 1)).normalized())
	boss.seat_bolt()
	var eye := root.get_camera_3d()
	var size := root.get_visible_rect().size
	var ticks := [0, 0]
	var lost := [0, 0]
	var worst := ["", ""]
	var most := [0.0, 0.0]
	var stood: Array[Vector3] = []
	while boss.active() and boss.seating() < Finale.PLACE:
		await physics_frame
		game.ctx.camera.yaw += turn / Engine.physics_ticks_per_second
		if boss.seating() < 0.8:
			continue
		var props: Array[Vector3] = boss.finale_props()
		if T.plant_active("--plant-still-machine"):
			if stood.is_empty():
				stood.append(props[0])
			props.fill(stood[0])
		for i in props.size():
			ticks[i] += 1
			var at := eye.unproject_position(props[i]) / size
			var out := maxf(absf(at.x - 0.5), absf(at.y - 0.5)) - 0.5 + EDGE
			if eye.is_position_behind(props[i]):
				out = 9.0
			if out > 0.0:
				lost[i] += 1
			if out > most[i]:
				most[i] = out
				var ball: Vector3 = game.player.shown_position() - boss.arena_center()
				worst[i] = "worst at %.1f s: %s, ball %.0f m out" % [boss.seating(), at.snapped(Vector2.ONE * 0.01), Vector2(ball.x, ball.z).length()]
	for i in 2:
		t.check("%s stays in the picture at %.0f m/s, look turning %.2f" % [["the hammer", "the last bolt"][i], speed, turn],
			ticks[i] > 60 and lost[i] == 0, "out for %d of %d ticks, %s" % [lost[i], ticks[i], worst[i]])
