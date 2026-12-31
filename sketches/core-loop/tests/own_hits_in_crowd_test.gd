# PLANT --plant=old_crowd -> [the ball's hit is nearly as loud among many warnings as alone]
# PLANT --plant=old_room -> [the ball's hit is nearly as loud among many warnings as alone]
extends SceneTree

# Rule: however many machines warn at once, the ball's own hit is nearly as loud as when none does. It still steps back a
# little for them, a small effect steps back further, and no warning steps back for anything.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
const T := preload("res://tests/support/t.gd")

const WARNINGS := ["threat_tick", "threat_whoosh", "threat_whistle", "warn_tether", "warn_lure", "warn_cut"]
const NEARLY_DB := 4.0
const SOFT := 20.0

var _t := T.new("own_hits_in_crowd_test")
var _game
var _audio
var _enemy
var _plant := ""


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--plant="):
			_plant = arg.trim_prefix("--plant=")
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null or _game.presentation == null:
		await physics_frame
	_audio = _game.presentation.audio
	_audio.allow_spatial_without_live_output = true
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_audio.bake_now()
	for i in 3:
		await process_frame
	var ball: Vector3 = _game.player.shown_position()
	_enemy = _game.combat.spawn_enemy("plated_brute", _game.ctx.terrain.drop_point(ball.x + 6.0, ball.z, 1.5))
	_enemy.max_hp = 99999.0
	_enemy.hp = 99999.0
	_enemy.set_physics_process(false)
	_audio.held_pressure = 1.0
	for i in 200:
		await process_frame
		if _audio.fight_room() == 1.0 and _sounding() == 0:
			break
	_t.check("the mix is that of a fight, and quiet", _audio.fight_room() == 1.0 and _sounding() == 0, "%s, %d voices" % [_audio.mix_state(), _sounding()])
	var alone := _hit_db()
	var small_alone := _level_of("scrap_collected", "scrap_tick")
	_audio.reset_room_for_tests()
	for sound: String in WARNINGS:
		_audio.play_at("threat_instant", ball + Vector3(8.0, 0.0, 0.0), 0.0, 1.0, "SFX", sound, 2)
	await process_frame
	_t.check("many warnings sound", _sounding() >= WARNINGS.size(), "%d voices" % _sounding())
	var among := _hit_db()
	var small := _level_of("scrap_collected", "scrap_tick")
	_t.check("the ball's hit is nearly as loud among many warnings as alone", among >= alone - NEARLY_DB, "%.1f dB, alone %.1f dB" % [among, alone])
	_t.check("it still steps back for them", among < alone, "%.1f dB" % (among - alone))
	_t.check("a small effect steps back further", small - small_alone < among - alone - 3.0, "%.1f dB" % (small - small_alone))
	_t.check("no warning steps back", WARNINGS.all(func(sound): return _level_of("threat_instant", sound) == 0.0))
	quit(_t.verdict())


func _sounding() -> int:
	return _audio.spatial_slots().filter(func(slot): return slot["player"].playing).size()


# The level the game starts the ball's hit at now, with the room that is held.
func _hit_db() -> float:
	_audio.clock += 1.0
	_audio.clear_sound_gap()
	_audio.cue_log.clear()
	_game.ctx.events.enemy_struck.emit(_enemy, "ram", SOFT)
	var started: Array = _audio.cue_log.filter(func(cue): return cue[1] == "ball_blow" and cue[2] == "now")
	_t.eq("the hit is told once", started.size(), 1)
	if started.is_empty():
		return -100.0
	var plant := -9.0 if _plant == "old_crowd" and _sounding() > 0 else 0.0
	var room: float = _audio.start_room_of("enemy_struck", "ball_blow") if _plant != "old_room" else _audio.start_room_of("scrap_collected", "scrap_tick")
	return float(started[0][5]) + room + plant


func _level_of(kind: String, sound: String) -> float:
	return MixRows.crowd_db(MixRows.rank_of(sound, sound in _audio.DANGER_SOUNDS), _sounding(), 0) + _audio.start_room_of(kind, sound)
