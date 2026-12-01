extends RefCounted

const SpawnerDouble := preload("res://tools/support/boss_spawner_double.gd")


static func install(game) -> Node:
	var double := SpawnerDouble.new()
	game.add_child(double)
	double.setup(game.ctx)
	game.ctx.spawner = double
	return double


static func start_run(game) -> void:
	game.flow.press_start()
	game.flow.choose_class(0)


static func enter(game, velocity: Vector3) -> void:
	game.flow.enter_boss(velocity)


static func put_ball(game, at: Vector3, velocity := Vector3.ZERO) -> void:
	game.player.body().global_position = at
	game.player.reset_to(at, velocity)


static func ground_spot(boss, angle: float, r: float, lift := 1.0) -> Vector3:
	return boss.arena.point_at(angle, r, lift)


static func planar(game) -> float:
	return game.player.planar_velocity().length()


static func defeat(game) -> void:
	game.boss._defeat("ram", game.player.ball_position())
