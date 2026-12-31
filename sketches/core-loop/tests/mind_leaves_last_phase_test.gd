# smoke: timeout=120s (the live Mind, headless)
extends SceneTree

# The fight may be left while the machine walks. The Warden still steps once after its room is gone: it stays where it
# stood and nothing breaks, whether it was on its round or on its way to a ball that lies still, at three tick rates.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Intent := preload("res://src/movement/intent.gd")
const Mind := preload("res://src/boss/mind.gd")

const WALKS_FOR := 1.0
const EDGE_R := 35.5
# The break before a phase, in which the machine does not look for the ball.
const BREAK_FOR := 3.5
const WEIGHTS_HANG_WITHIN := 8.0


class Errors extends Logger:
	var seen: Array[String] = []

	func _log_error(function: String, _file: String, line: int, _code: String, rationale: String, _notify: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
		if type == ERROR_TYPE_SCRIPT:
			seen.append("%s:%d %s" % [function, line, rationale])


var _t := T.new("mind_leaves_last_phase_test")
var _errors := Errors.new()
var _game


func _initialize() -> void:
	OS.add_logger(_errors)
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.flow.victory_lap = false
	Harness.boot(_game)
	var usual := Engine.physics_ticks_per_second
	for hz: int in [60, 90, 120]:
		for comes: bool in [false, true]:
			await _leave(hz, comes)
	Engine.physics_ticks_per_second = usual
	OS.remove_logger(_errors)
	_game.free()
	quit(_t.verdict())


func _leave(hz: int, comes: bool) -> void:
	Engine.physics_ticks_per_second = hz
	Harness.enter_world(_game, 3)
	_game.run.set_max_hp(100000.0)
	var mind = Harness.module(_game, 3)
	mind.jump_to_phase(3)
	for tick in roundi(WEIGHTS_HANG_WITHIN * hz):
		if not mind.room.weights.is_empty():
			break
		await physics_frame
	mind.jump_to_phase(Mind.LAST_PHASE)
	var edge: Vector3 = mind.pad.global_position + Vector3.RIGHT * EDGE_R
	edge.y = mind.room.surface(edge.x, edge.z) + _game.tuning.RADIUS
	for tick in roundi((WALKS_FOR + (BREAK_FOR + Mind.COMES_AFTER if comes else 0.0)) * hz):
		if comes:
			_game.player.reset_to(edge)
		await physics_frame
	var label := "%s at %d Hz" % ["on its way to the ball" if comes else "on its round", hz]
	var warden = mind.warden
	_t.check("%s: the machine walks among the weights" % label, not mind.room.weights.is_empty() and mind.mount_offset(warden, 0.0).length() > 0.5)
	var stood: Vector3 = warden.stand_point()
	_errors.seen.clear()
	mind.exit_arena()
	_t.eq("%s: it stays where it stood" % label, warden.stand_point(), stood)
	await physics_frame
	await physics_frame
	_t.check("%s: nothing breaks after the room is gone" % label, _errors.seen.is_empty(), str(_errors.seen))
