extends SceneTree

# Beside more than 24 machines the screen refreshes in turns. The red wedge does not: it closes in on the ball as the
# blow lands, so one that is held jumps, and stops short.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const T := preload("res://tests/support/t.gd")
const MACHINES := 30
const WARN_S := 0.9

var _t := T.new("danger_mark_crowd_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	while not game.ctx.terrain.is_ready(1):
		await physics_frame
	game.world.director.paused = true
	var spawn: Vector3 = game.ctx.terrain.spawn_point(1)
	var ball: Vector3 = game.ctx.terrain.drop_point(spawn.x, spawn.z, 1.05)
	for i in MACHINES:
		var off := Vector3.RIGHT.rotated(Vector3.UP, i * TAU / MACHINES) * 30.0
		var machine = game.combat.spawn_enemy("chaser", game.ctx.terrain.drop_point(ball.x + off.x, ball.z + off.z, 1.2))
		machine._rest = 1000.0
	var usual := Engine.physics_ticks_per_second
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		for i in hz / 2:
			game.player.reset_to(ball)
			await process_frame
		var ring: Node3D = Telegraph.ring(game.ctx.root, game.ctx.terrain, Threat.Type.INSTANT, ball + Vector3(3.0, 0.0, -2.0), 6.0)
		var pictures := 0
		var behind := 0
		var worst := 0.0
		var want := -1.0
		var clock := 0.0
		while clock < WARN_S:
			game.player.reset_to(ball)
			await process_frame
			# The screen has drawn the last picture by now, not this one.
			if want >= 0.0:
				pictures += 1
				var gap: float = want - maxf(game.hud.danger_mark.run, 0.0)
				worst = maxf(worst, gap)
				behind += int(gap > 0.001)
			want = game.combat.near_miss.standing_in()
			clock += root.get_process_delta_time()
			ring.set_progress(clock / WARN_S)
		_t.check("%d Hz: the red wedge keeps up with the warning in every picture" % hz, pictures > 30 and behind == 0,
			"%d machines; behind in %d of %d pictures, by up to %.0f %% of the warning" % [game.combat.spatial_hash.size(), behind, pictures, worst * 100.0])
		ring.free()
	Engine.physics_ticks_per_second = usual
	quit(_t.verdict())
