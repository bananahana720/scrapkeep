# smoke: fixed-fps=60 timeout=600s

extends SceneTree

# Between the second and the third park the run rolls through Camp.
#   - The ball comes in rolling and is never slower than the player lets it be; straight on it is through in 15 s.
#   - Whoever stops there is left alone, and rides on later.
#   - Whoever quits there continues at its entrance, with the same run, and gets from there into the third park.
#   - No other way between two parks goes through Camp.
# Plant: --plant-no-camp takes the stop out.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

const DIR := "user://camp_stop_test/"
const WIN_S := 60.0
const THROUGH_S := 15.0
const STAYS_S := 40.0

var _t := T.new("camp_stop_test")
var _game
var _source := Intent.Scripted.new()


func _initialize() -> void:
	if not _t.refused:
		_run.call_deferred()


func _run() -> void:
	seed(1)
	DirAccess.make_dir_recursive_absolute(DIR)
	_clean()
	await _open_anew()
	await _wins(2)
	_t.eq("after the second park the ball is in Camp", _game.flow.state_name(), "camp")
	var slowest := [INF]
	_source.hold = {"move": Vector2(0.0, 1.0)}
	var took := await _until(THROUGH_S + 5.0, func() -> bool:
		if _game.flow.state_name() == "camp" and _game.camp_hub.passing:
			slowest[0] = minf(slowest[0], _game.player.planar_velocity().length())
		return _game.run.stage == 3)
	_t.check("straight on it is through in %.0f s" % THROUGH_S, took >= 0.0 and took <= THROUGH_S, "%.1f s" % took)
	_t.check("and never slow on the way", slowest[0] > 12.0 and slowest[0] < INF, "%.1f m/s" % slowest[0])
	_t.eq("it plays the third park", _game.flow.state_name(), "stage")
	_t.check("and Camp is shut", not _game.camp_hub.walking and not _game.camp_hub.root.visible)
	await _wins(4)
	_t.eq("after the fourth park nothing comes between", _game.run.stage, 5)

	_game.free()
	_clean()
	await _open_anew()
	await _wins(2)
	var scrap: int = _game.run.scrap
	_source.hold = {"brake_held": true}
	await _until(STAYS_S, func() -> bool: return _game.run.stage != 2)
	_t.eq("who stays is left alone", [_game.flow.state_name(), _game.run.stage], ["camp", 2])
	_game.free()
	await _open()
	_t.check("the run waits after a quit in Camp", _game.flow.resume_run(), "%s %s %s" % [_game.flow.saved_run_cause, _game.flow.saved_run_why, DirAccess.get_files_at(DIR)])
	await _until(3.0, func() -> bool: return _game.camp_hub.passing)
	_t.eq("Continue is in Camp again", [_game.flow.state_name(), _game.run.stage, _game.run.scrap], ["camp", 2, scrap])
	var from: Vector3 = _game.camp_hub.to_local_point(_game.player.ball_position())
	_t.check("at its entrance", from.distance_to(_game.camp_hub.to_local_point(_game.camp_hub.to_global_spawn())) < 12.0, str(from))
	_source.hold = {"move": Vector2(0.0, 1.0)}
	_t.check("and goes on to the third park", await _until(THROUGH_S + 5.0, func() -> bool: return _game.run.stage == 3) >= 0.0)
	_game.free()
	_clean()
	DirAccess.remove_absolute(DIR)
	quit(_t.verdict())


func _open_anew() -> void:
	await _open()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.add_scrap(40, Vector3.ZERO)


func _open() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = Game.LAUNCH_TABLE
	_game.run_store_path = DIR + "run.json"
	root.add_child(_game)
	for i in 2:
		await process_frame
	_game.ctx.calm = true
	_source.hold = {}
	_game.player.source = _source
	_game.menu_modules()
	if T.plant_active("--plant-no-camp"):
		_game.flow.by_camp = Callable()


# The boss behind this park is beaten and the win is over, up to where the ball is next.
func _wins(stage: int) -> void:
	_source.hold = {}
	if _game.run.stage != stage:
		_game.flow.enter_stage(stage, Vector3.FORWARD * 16.0, false)
		await _until(20.0, func() -> bool: return _game.ctx.terrain.is_ready(stage))
	_game.events.stage_cleared.emit(stage)
	_game.flow.enter_boss(Vector3.FORWARD * 16.0)
	await _until(1.0, func() -> bool: return false)
	_game.events.boss_defeated.emit()
	_game.flow.end_play_out(true)
	await _until(WIN_S, func() -> bool:
		if _game.workshop().pick.is_open():
			_game.workshop().choose(0)
		return _game.run.stage == stage + 1 or _game.flow.state_name() == "camp" and _game.camp_hub.passing)


# How long it took, or -1.
func _until(seconds: float, met: Callable) -> float:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame
		if met.call():
			return float(i + 1) / Engine.physics_ticks_per_second
	return -1.0


func _clean() -> void:
	for file in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + file)
