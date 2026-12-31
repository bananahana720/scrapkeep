# smoke: solo fixed-fps=60 timeout=360s (a game for each death)
extends SceneTree
# guards: src/boss/waking.gd _hurt _cue

# A death to a world's boss logs no script error. The blow that takes the last health ends the run inside the hit itself,
# and the arena is taken down before the hit returns, so whatever the boss does next must not reach for it. The boss does
# all of it by itself: the ball stands where its blows land, in each phase, on its last health and with the run saved to
# disk as in the game. Brindle has brindle_death_test.
# PLANT --plant-goes-on -> [world 2 phase 1: no script error], the Waking's guard taken out

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Intent := preload("res://src/movement/intent.gd")
const Waking := preload("res://src/boss/waking.gd")
const T := preload("res://tests/support/t.gd")

const DIR := "user://boss_deaths_test/"
const PATH := DIR + "run.json"
const GUARD := "	if not active():\n		return\n	floors.thrown"
# World, phase, how far from the middle the ball stands.
const DEATHS := [[2, 1, 6.0], [2, 2, 8.0], [2, 3, 8.0], [3, 1, 8.0], [3, 2, 8.0], [3, 3, 8.0], [3, 4, 8.0], [4, 1, 10.0]]
const WAIT_S := 60

var _t := T.new("boss_deaths_test")
var _log := ErrorLog.new()


class ErrorLog:
	extends Logger
	var errors: Array[String] = []

	func _log_error(_function: String, file: String, line: int, code: String,
			rationale: String, _editor_notify: bool, error_type: int,
			_script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == Logger.ERROR_TYPE_SCRIPT:
			errors.append("%s:%d %s %s" % [file, line, code, rationale])


func _initialize() -> void:
	if T.plant_active("--plant-goes-on"):
		var script: GDScript = Waking
		_t.check("the plant finds its place", script.source_code.count(GUARD) == 1)
		script.source_code = script.source_code.replace(GUARD, "	floors.thrown")
		script.reload()
	DirAccess.make_dir_recursive_absolute(DIR)
	OS.add_logger(_log)
	_run.call_deferred()


func _run() -> void:
	for death: Array in DEATHS:
		await _die(death[0], death[1], death[2])
	DirAccess.remove_absolute(PATH)
	OS.remove_logger(_log)
	quit(_t.verdict())


func _die(world: int, phase: int, out: float) -> void:
	var what := "world %d phase %d" % [world, phase]
	var game := Game.new()
	game.test_mode = true
	game.run_store_path = PATH
	if world == 4:
		game.table = "beyond"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	await physics_frame
	game.player.source = Intent.Scripted.new()
	Harness.boot(game)
	Harness.enter_world(game, world)
	await physics_frame
	var boss := Harness.module(game, world)
	if _t.check("%s: the boss is up" % what, boss != null and boss.active()):
		# The last boss has no fixed place: the ball stands in the way of its stone.
		var stone: Vector3 = boss.fight.stone_at() if world == 4 else Vector3.ZERO
		var middle: Vector3 = boss.warden.global_position if world < 4 else Vector3.ZERO
		if phase > 1:
			boss.jump_to_phase(phase)
		game.ctx.calm = false
		game.run.armor_mode = false
		game.run.death_save_spent = true
		_log.errors.clear()
		for tick in WAIT_S * Engine.physics_ticks_per_second:
			if not game.flow.in_play():
				break
			# A new phase heals.
			game.run.hp = 1.0
			if world == 4:
				var now: Vector3 = boss.fight.stone_at()
				if now.distance_to(stone) > 0.01:
					game.player.reset_to(now + stone.direction_to(now) * out)
				stone = now
			else:
				_hold(game.player, middle + Vector3.RIGHT * out)
			await physics_frame
		await physics_frame
		await physics_frame
		_t.eq("%s: the run is over" % what, game.flow.state_name(), "summary")
		_t.check("%s: the arena is gone" % what, not boss.active(), game.flow.death_cause)
		_t.check("%s: no script error" % what, _log.errors.is_empty(), " | ".join(_log.errors.slice(0, 3)))
	game.free()
	await physics_frame


# Off to one side of the boss, on whatever floor is there.
func _hold(ball: Node, spot: Vector3) -> void:
	var at: Vector3 = ball.shown_position()
	if Vector2(at.x - spot.x, at.z - spot.z).length() > 1.0:
		ball.reset_to(Vector3(spot.x, at.y + 0.2, spot.z))
