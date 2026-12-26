# PLANT --plant=same -> [never the same twice in a row]
# PLANT --plant=vary_warning -> [is always the same]
extends SceneTree

# Rule: a hit that repeats is never the same twice in a row, and stays within a small range of its recording. A sound that
# tells the player something, a pitch the game asks for and a hard blow of the ball are played exactly.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const T := preload("res://tests/support/t.gd")

const TIMES := 24
const EXACT := {"threat_instant": ["threat_tick", "threat_whistle", "warn_tether", "leave_spot"], "enemy_struck": ["armor_gives", "armor_holds", "boss_weak_hit"]}

var _t := T.new("hits_vary_test")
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
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_audio.bake_now()
	var ball: Vector3 = _game.player.shown_position()
	_enemy = _game.combat.spawn_enemy("plated_brute", _game.ctx.terrain.drop_point(ball.x + 6.0, ball.z, 1.5))
	_enemy.set_physics_process(false)
	_audio.held_pressure = 1.0
	for i in 200:
		await process_frame
		if _audio.fight_room() == 1.0:
			break
	# The world stands still, so nothing else sounds between the starts.
	paused = true
	var sounds: Array = MixRows.VARY["sounds"]
	for sound: String in sounds:
		var heard := await _starts(func(): _audio.play("enemy_killed", 0.0, 1.0, "SFX", sound), sound)
		var steps := range(1, heard.size()).map(func(i): return absf(_cents(heard[i][4]) - _cents(heard[i - 1][4])))
		_t.check("%s is never the same twice in a row" % sound, heard.size() == TIMES and steps.min() >= MixRows.VARY["apart_cents"] - 0.1, "%d starts" % heard.size())
		_t.check("%s stays near its recording" % sound, heard.all(func(cue): return absf(_cents(cue[4])) <= MixRows.VARY["cents"] + 0.1))
		var levels: Array = heard.map(func(cue): return cue[5])
		_t.check("%s varies in level by no more than its row" % sound, levels.max() - levels.min() > 0.0 and levels.max() - levels.min() <= -MixRows.VARY["db"])
	for kind: String in EXACT:
		for sound: String in EXACT[kind]:
			var pitch := 1.01 if _plant == "vary_warning" else 1.0
			var heard := await _starts(func(): _audio.play(kind, 0.0, pitch, "SFX", sound), sound)
			_t.check("%s is always the same" % sound, heard.size() == TIMES and heard.all(func(cue): return cue[4] == 1.0), "%d starts" % heard.size())
	_t.check("no varied sound is a warning or a tuned one", sounds.all(func(sound): return not sound in SfxBank.DANGER_SOUNDS and not sound in SfxBank.KEYED_SOUNDS and not sound in SfxBank.KEST_SOUNDS))
	var climbing := await _starts(func(): _audio.play("enemy_struck", 0.0, 1.5, "SFX", "ball_blow"), "ball_blow")
	_t.check("a pitch the game asks for is played exactly", climbing.size() == TIMES and climbing.all(func(cue): return cue[4] == 1.5))
	var hard := await _starts(func(): _game.ctx.events.enemy_struck.emit(_enemy, "ram", MixRows.HARD_BLOW_FORCE + 5.0), "ball_blow")
	_t.check("a hard blow is played exactly", hard.size() == TIMES and hard.all(func(cue): return cue[4] == 1.0), "%d starts" % hard.size())
	quit(_t.verdict())


func _starts(sound: Callable, id: String) -> Array:
	var out := []
	for i in TIMES:
		await process_frame
		_audio.clock += 1.0
		_audio.clear_sound_gap()
		_audio.cue_log.clear()
		sound.call()
		out.append_array(_audio.cue_log.filter(func(cue): return cue[1] == id and cue[2] == "now"))
	if _plant == "same":
		for cue in out:
			cue[4] = 1.0
	return out


func _cents(pitch: float) -> float:
	return 1200.0 * log(pitch) / log(2.0)
