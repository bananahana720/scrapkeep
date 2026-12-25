# smoke: solo timeout=300s
extends SceneTree
# The ending's far lands are brought in while the last boss stands: not in the fight's first seconds, spread
# over the fall when the boss goes early, given back on a death, and brought again after a quit. A win
# that had them unpacks nothing on the main thread.
# PLANT: EndingPrep.QUIET_S = 0.0 -> FAIL on the quiet start
# PLANT: FarLand.start not reading _ahead -> FAIL on "unpacked nothing on the main thread"
# PLANT: EndingPrep without the player_died connection -> FAIL on "a death gives everything back"
# PLANT: EndingPrep without the boss_defeated connection -> FAIL on "a boss that falls early"
# PLANT: EndingAhead.release not releasing the far lands -> FAIL on "a quit leaves nothing"

const Game := preload("res://src/game.gd")
const StageDefs := preload("res://src/core/stage_defs.gd")
const FarLand := preload("res://src/presentation/far_land.gd")
const EndingPrep := preload("res://src/ui/ending_prep.gd")
const EndingAhead := preload("res://src/ui/ending_ahead.gd")
const T := preload("res://tests/support/t.gd")

const DIR := "user://ending_prep_test/"
const PATH := DIR + "run.json"

var _t := T.new("ending_prep_test")
var _game


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	for file in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + file)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _boot() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.run_store_path = PATH
	root.add_child(_game)
	await _frames(2)


func _prep():
	return _game.screens.get_node("EndingPrep")


func _arena() -> void:
	_game.flow.enter_stage(StageDefs.COUNT, Vector3(0.0, 0.0, 14.0), false)
	_game.flow.enter_boss(Vector3(15.0, 0.0, 0.0))
	await _frames(5)


# Seconds of the fight, without playing them.
func _fight(seconds: float) -> void:
	_prep()._physics_process(seconds)


func _all_unpacked() -> bool:
	if FarLand.brought_ahead().size() != EndingAhead.maps().size():
		return false
	return EndingAhead.maps().all(func(map: String) -> bool: return FarLand.bring_ahead(map))


# `ticks` stays below the quiet start where the fight's own clock must not be what brought them.
func _wait_for_all(ticks := 3600) -> bool:
	for i in ticks:
		if _all_unpacked():
			return true
		await physics_frame
	return false


func _start() -> void:
	await _boot()
	_game.flow.press_start()
	_game.flow.choose_class(1)
	await _frames(3)


func _run() -> void:
	await _start()
	await _arena()
	_fight(16.0)
	await _frames(120)
	_t.eq("nothing is brought in during the fight's first 18 seconds", FarLand.brought_ahead().size() + _prep().held(), 0)
	_fight(5.0)
	_t.check("after it, every far land of the ending arrives", await _wait_for_all(), str(FarLand.brought_ahead()))
	_t.eq("with the ground scans and the models", _prep().held(), EndingAhead.files().size())

	_game.events.player_died.emit()
	for i in 600:
		if FarLand.brought_ahead().is_empty() and _prep().held() == 0:
			break
		await physics_frame
	_t.eq("a death gives everything back", FarLand.brought_ahead().size() + _prep().held(), 0)

	await _arena()
	_fight(EndingPrep.QUIET_S + 1.0)
	_t.check("the second try brings them again", await _wait_for_all(), str(FarLand.brought_ahead()))
	_t.eq("and each of them once", FarLand.brought_ahead().size(), EndingAhead.maps().size())

	var in_place: int = FarLand.unpacked_in_place
	_game.events.boss_defeated.emit()
	_game.flow.physics_step(_game.flow.VICTORY_SECONDS + _game.flow.victory_veil + _game.flow.WIN_TELL_CAP + 0.01)
	var seq = _game.screens.ending_sequence
	_t.check("the win opens the ending", is_instance_valid(seq))
	_t.eq("it unpacked nothing on the main thread", FarLand.unpacked_in_place, in_place)
	_t.eq("and it holds what was brought in", FarLand.brought_ahead().size(), 0)
	for i in 600:
		if _prep().held() == 0:
			break
		await physics_frame
	_t.eq("the files asked for ahead are let go once the pictures stand", _prep().held(), 0)
	_game.free()
	await _frames(2)

	# A boss that falls inside the quiet start.
	for file in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + file)
	await _start()
	await _arena()
	_fight(2.0)
	_game.events.boss_defeated.emit()
	_t.check("a boss that falls early still has them brought during the fall", await _wait_for_all(int((EndingPrep.QUIET_S - 6.0) * Engine.physics_ticks_per_second)), str(FarLand.brought_ahead()))
	_game.free()
	await _frames(2)

	# A quit in the fight and Continue.
	for file in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + file)
	FarLand.reset_for_tests()
	await _start()
	await _arena()
	_fight(EndingPrep.QUIET_S + 1.0)
	for i in 60:
		if not FarLand.brought_ahead().is_empty():
			break
		await physics_frame
	_t.check("a quit can come while they are on their way", not FarLand.brought_ahead().is_empty())
	_game.free()
	_t.eq("a quit leaves nothing on its way", FarLand.brought_ahead().size(), 0)
	await _frames(2)
	await _boot()
	_t.check("the run continues", _game.flow.resume_run())
	await _frames(5)
	if not _game.flow.in_arena:
		_game.flow.enter_boss(Vector3(15.0, 0.0, 0.0))
		await _frames(5)
	_fight(EndingPrep.QUIET_S + 1.0)
	_t.check("after Continue the fight brings them in", await _wait_for_all(), str(FarLand.brought_ahead()))
	_game.free()
	FarLand.reset_for_tests()
	quit(_t.verdict())
