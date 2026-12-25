extends SceneTree
# smoke: timeout=300s fixed-fps=90
# A ball stands on a height at the Dam that nobody can walk up. A lobber 46 m off and 24 m below aims at it for 40 seconds,
# and its shells have to arrive.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
const HZ := 90
const SECONDS := 40
const HEIGHT := Vector2(128.0, -498.0)
const LOBBER := Vector2(143.8, -533.5)

var t: T
var game


func _initialize() -> void:
	_run.call_deferred()


func _on(at: Vector2, over: float) -> Vector3:
	return Vector3(at.x, game.combat.ground.height(at.x, at.y) + over, at.y)


func _run() -> void:
	t = T.new("dam_shells_test")
	seed(20261224)
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	game.ground_behind_menu = false
	root.add_child(game)
	while game.flow == null:
		await process_frame
	game.ctx.calm = true
	game.flow.force_warden = false
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.flow.enter_stage(1, Vector3.ZERO, false)
	for i in 3000:
		if game.ctx.terrain.rows_ready(1) and game.ctx.terrain.is_ready(1) and game.flow.state_name() == "stage":
			break
		await process_frame
	Engine.physics_ticks_per_second = HZ
	for i in 60:
		await physics_frame
	game.run.set_max_hp(999999.0)
	var spot := _on(HEIGHT, 1.0)
	game.player.reset_to(spot)
	game.player.source.hold = {"brake_held": true}
	await physics_frame
	var lobber = game.combat.spawn_enemy("lobber", _on(LOBBER, 1.0))
	var known := {}
	var ends := []
	for tick in SECONDS * HZ:
		await physics_frame
		game.run.hp = 999999.0
		if game.player.ball_position().distance_to(spot) > 5.0:
			game.player.reset_to(spot)
		for shell in get_nodes_in_group("enemy_shot"):
			if known.has(shell.get_instance_id()) or not shell.has_signal("exploded"):
				continue
			known[shell.get_instance_id()] = true
			var landing: Vector3 = shell.landing
			var from: Vector3 = shell.origin
			var ball: Vector3 = game.player.ball_position()
			shell.exploded.connect(func(at: Vector3, _radius: float, hit: bool) -> void:
				ends.append(hit)
				print("shell from %s, aimed %.1f m beside the ball, burst at %s, %.1f m before its landing, hit %s" % [
					from.snapped(Vector3.ONE * 0.1), Vector2(landing.x - ball.x, landing.z - ball.z).length(), at.snapped(Vector3.ONE * 0.1), at.distance_to(landing), hit]))
	t.check("the lobber lives and shoots", is_instance_valid(lobber) and not lobber.is_dead() and ends.size() >= 5, "%d shells" % ends.size())
	t.check("most of its shells reach the ball", ends.count(true) * 2 > ends.size(), "%d of %d" % [ends.count(true), ends.size()])
	quit(t.verdict())
