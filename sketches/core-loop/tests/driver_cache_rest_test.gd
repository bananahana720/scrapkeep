extends SceneTree

# Rule: the engine may not write its file of built pipelines while the ball rolls (it stops the picture for 40 ms and
# more), nor through a win, and may write it again under a cover, on the title, on the last card, and once the game is gone.
# A pause changes nothing, because the game itself stands then.

const DriverCache := preload("res://src/core/driver_cache.gd")
const Game := preload("res://src/game.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("driver_cache_rest_test")
var _game


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_run.call_deferred()


func _writes_after() -> float:
	_game._process(0.0)
	return float(ProjectSettings.get_setting(DriverCache.GROWTH))


func _run() -> void:
	await process_frame
	var usual := 3.0
	_t.check("the engine knows the setting", ProjectSettings.has_setting(DriverCache.GROWTH))
	_t.check("on the title it writes as usual", _writes_after() == usual)
	_game.flow.press_start()
	_game.flow.choose_class(0)
	for i in 5:
		await process_frame
	_t.check("the ball rolls in a park", _game.flow.state_name() == "stage", _game.flow.state_name())
	_t.check("there it does not write", _writes_after() == DriverCache.NEVER_MB)
	_t.check("nor a picture later", _writes_after() == DriverCache.NEVER_MB)
	var idle: int = _game.launch_take.phase
	_game.launch_take.phase = _game.launch_take.HOLD
	_t.check("under a cover it writes", _writes_after() == usual)
	_game.launch_take.phase = idle
	_t.check("not once the cover is off", _writes_after() == DriverCache.NEVER_MB)
	paused = true
	for i in 5:
		await process_frame
	_t.check("a pause changes nothing", DriverCache.holds_writing())
	paused = false
	var stood: int = _game.flow.state
	for state in [_game.flow.BEACON, _game.flow.GATES, _game.flow.LAUNCH, _game.flow.BOSS, _game.flow.VICTORY, _game.flow.LAP]:
		_game.flow.state = state
		_t.check("%s: it does not write" % _game.flow.state_name(), _writes_after() == DriverCache.NEVER_MB)
	for state in [_game.flow.SUMMARY, _game.flow.DEAD]:
		_game.flow.state = state
		_t.check("%s: it writes" % _game.flow.state_name(), _writes_after() == usual)
	_game.flow.state = stood
	_t.check("the ball rolls again", _writes_after() == DriverCache.NEVER_MB)
	_game.queue_free()
	await process_frame
	await process_frame
	_t.check("the next game starts as usual", float(ProjectSettings.get_setting(DriverCache.GROWTH)) == usual)
	quit(_t.verdict())
