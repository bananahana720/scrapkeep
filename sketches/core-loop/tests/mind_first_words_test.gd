extends SceneTree

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Intent := preload("res://src/movement/intent.gd")
const WhyCallout := preload("res://src/ui/why_callout.gd")
const Director := preload("res://src/core/line_director.gd")
const T := preload("res://tests/support/t.gd")

# The Foreman's first phase is announced as the fight is entered, so it has its first words there, and new ones when the
# fight is entered again after a fall.
#
# Evidence limit: the ball stands where the arena puts it and nobody drives it. Headless.

const WAIT_S := 40.0

var _t := T.new("mind_first_words_test")
var _game
var _phases: Array = []
var _lines: Array = []
var _over_warning := 0


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.flow.victory_lap = false
	Harness.boot(_game)
	_game.ctx.events.boss_phase_changed.connect(func(phase: int, _name: String): _phases.append(phase))
	_game.ctx.lines.director.picked.connect(func(id: String, _moment: String):
		if id.begins_with("mind."):
			_lines.append(id)
			_over_warning += int(WhyCallout.threat_live(self)))
	# A launch reaches the arena out of a stage that has been played, past the quiet a new place keeps.
	_game.flow.enter_stage(_game.ctx.stages.last_of(3), Vector3.ZERO, false)
	await _wait(Director.PLACE_QUIET + 1.0)
	_game.flow.enter_boss(Vector3.ZERO)
	_game.run.set_max_hp(100000.0)
	var first := await _first_words()
	_game.flow.retry_stage()
	_game.run.set_max_hp(100000.0)
	var again := await _first_words()
	_t.eq("each entry announces the first phase once", _phases, [1, 1])
	_t.check("the fight begins with first-phase words", first.begins_with("mind.boss_beat.10"), str(_lines))
	_t.check("the fight entered again begins with other words", again != first and (again == "" or again.begins_with("mind.boss_beat.10")), str(_lines))
	_t.check("no line is said twice", _lines.all(func(id): return _lines.count(id) == 1), str(_lines))
	_t.eq("lines chosen over a warning", _over_warning, 0)
	_game.free()
	quit(_t.verdict())


# The first line of the boss chosen from here on, or "" when none comes in time.
func _first_words() -> String:
	var had := _lines.size()
	for tick in int(WAIT_S * Engine.physics_ticks_per_second):
		await physics_frame
		if _lines.size() > had:
			return _lines[had]
	return ""


func _wait(seconds: float) -> void:
	for tick in int(seconds * Engine.physics_ticks_per_second):
		await physics_frame
