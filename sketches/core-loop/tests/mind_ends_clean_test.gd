# smoke: timeout=600s (the live Mind in the parks, fifteen times)
extends SceneTree
# guards: src/boss/mind.gd mount_offset

# The Mind's room is left in its last phase in every way there is: the run is given up, a new one starts at once, the ball
# falls, or the machine does. No script may fail at that, neither at once nor in the seconds after. The module may also be
# told to take its room down by itself, as the completeness gate does. The machine then gets one more step without a floor.
#
# Evidence limit: headless, in the parks, one place of the ball. A win strikes by the machine's own rules, not with a ball.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Intent := preload("res://src/movement/intent.gd")

const RATES := [60, 90, 120]
const HANGS_WITHIN := 20.0
const WALKS_FOR := 2.0
const AFTER := 2.0


class ScriptFaults extends Logger:
	var said: Array[String] = []

	func _log_error(function: String, file: String, line: int, _code: String, rationale: String, _editor: bool, kind: int, _traces: Array[ScriptBacktrace]) -> void:
		if kind == Logger.ERROR_TYPE_SCRIPT:
			said.append("%s:%d %s: %s" % [file.get_file(), line, function, rationale])


var _t := T.new("mind_ends_clean_test")
var _faults := ScriptFaults.new()
var _game
var _mod


func _initialize() -> void:
	OS.add_logger(_faults)
	_run()


func _run() -> void:
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		await _ends("the room alone is taken down", hz, func(): _mod.exit_arena())
		await _ends("the run is given up", hz, func(): _game.flow.show_title())
		await _ends("a new run starts at once", hz, func(): _game.flow.new_run())
		await _ends("the ball falls", hz, func(): _game.run.damage(1.0e9, "mind"))
		await _ends("the machine falls", hz, _win)
	OS.remove_logger(_faults)
	quit(_t.verdict())


func _ends(way: String, hz: int, end: Callable) -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.flow.victory_lap = false
	Harness.boot(_game)
	Harness.enter_world(_game, 3)
	_game.run.set_max_hp(100000.0)
	_mod = Harness.module(_game, 3)
	# The weights hang in the third phase and fall as the last one begins.
	_mod.jump_to_phase(3)
	for tick in roundi(HANGS_WITHIN * hz):
		if not _mod.room.weights.is_empty():
			break
		await physics_frame
	_mod.jump_to_phase(4)
	for tick in roundi(WALKS_FOR * hz):
		await physics_frame
	var label := "%s at %d Hz" % [way, hz]
	_t.check("%s: it is the last phase, with weights on the floor" % label, _mod.phase == 4 and not _mod.room.weights.is_empty(), "phase %d" % _mod.phase)
	_faults.said.clear()
	await end.call()
	for tick in roundi(AFTER * hz):
		await physics_frame
	_t.check("%s: the fight is over" % label, not _mod.active(), _game.flow.state_name())
	_t.check("%s: no script fails" % label, _faults.said.is_empty(), str(_faults.said.slice(0, 3)))
	_game.free()
	_game = null


func _win() -> void:
	await Harness.fight(_game, _mod, 60 * Engine.physics_ticks_per_second)
