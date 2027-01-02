# smoke: fixed-fps=60
# PLANT --plant-skip-teardown -> [teardown removes and frees the game cleanly]
extends SceneTree

const Game := preload("res://src/game.gd")
const GameFixture := preload("res://tests/support/game_fixture.gd")
const T := preload("res://tests/support/t.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t := T.new("game_fixture_test")
	var game := await GameFixture.spawn(self, {
		"table": Game.LAUNCH_TABLE,
		"settle_frames": 2,
		"calm": true,
	})
	t.check("spawn attaches a booted Game node with flow and ctx", is_instance_valid(game) and game.flow != null and game.ctx != null)
	t.eq("spawn applies table and calm options", [game.test_mode, game.table, game.ctx.calm], [true, Game.LAUNCH_TABLE, true])

	await GameFixture.start_run(self, game, 0, true)
	t.check("start_run enters play with a live run and player", game.flow.in_play() and game.run != null and game.player != null)

	var before := Engine.get_process_frames()
	await GameFixture.step_frames(self, 3)
	t.check("step_frames advances process frames", Engine.get_process_frames() >= before + 3)

	if not T.plant_active("--plant-skip-teardown"):
		await GameFixture.teardown(self, game)
	t.check("teardown removes and frees the game cleanly", not is_instance_valid(game))
	if is_instance_valid(game):
		await GameFixture.teardown(self, game)
	quit(t.verdict())
