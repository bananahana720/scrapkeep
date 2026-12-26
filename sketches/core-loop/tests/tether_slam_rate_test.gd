extends SceneTree
# smoke: timeout=120s fixed-fps=90
# PLANT --plant-tick-push -> [the slam gives a ball the same speed at 60, 90 and 120 Hz]

# The tether slam throws the ball once towards the middle of its line. The throw is the one it has at 90 Hz, also at
# 60 and 120 Hz: two thirds of the way from the ball's own speed to the slam's.

const Combat := preload("res://src/combat/combat.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const HIGH := Vector3(0.0, 400.0, 0.0)
const ROLL := Vector3(0.0, 0.0, 9.0)
# The slam's own speed for a slower ball.
const SLAM := 24.0
const TICKS := 5

var t := T.new("tether_slam_rate_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	_game.run.parts.append("grapple_mut:tether_slam")
	_game.combat.active_grapple_mutations()
	t.check("the ball has the slam", _game.combat.has_grapple_mutation("tether_slam"))
	var original := Engine.physics_ticks_per_second
	var gains := []
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		while not is_equal_approx(root.get_physics_process_delta_time(), 1.0 / hz):
			await physics_frame
		gains.append(await _thrown(hz))
	Engine.physics_ticks_per_second = original
	print("tether_slam_rate_test: thrown by %s" % [gains])
	t.check("the slam gives a ball the same speed at 60, 90 and 120 Hz", gains.all(func(gain): return gain.distance_to(gains[1]) < 0.3), str(gains))
	var want: Vector3 = (Vector3.RIGHT * SLAM - ROLL) * 2.0 / 3.0
	t.check("and it is the one it had at 90 Hz", gains[1].distance_to(want) < 0.3, "%s, want %s" % [gains[1], want])
	_game.free()
	quit(t.verdict())


# What the slam adds to the level speed of a ball in the air, hooked to a place far to the right.
func _thrown(hz: int) -> Vector3:
	var free := await _fly(false, hz)
	return (await _fly(true, hz) - free).snapped(Vector3.ONE * 0.01)


func _fly(slam: bool, hz: int) -> Vector3:
	var player = _game.player
	player.reset_to(HIGH)
	await physics_frame
	player.body().set_velocity_now(ROLL)
	await physics_frame
	await physics_frame
	if slam:
		var was: Vector3 = player.kit.anchor
		player.kit.hooked = true
		player.kit.anchor = player.ball_position() + Vector3.RIGHT * 30.0
		_game.combat.trigger_tether_slam()
		if T.plant_active("--plant-tick-push"):
			var to: Vector3 = Vector3.RIGHT * SLAM - player.state.velocity
			player.add_external_accel(to * (60.0 - Combat.TETHER_SLAM_SHARE * hz))
		player.kit.hooked = false
		player.kit.anchor = was
	for i in TICKS:
		await physics_frame
	return player.planar_velocity()
