# smoke: timeout=240s
# PLANT --plant=loud_borrowed -> [the creak of the pump's line stays 1 dB under the hard blow], [the pump's rising flood stays 1 dB under the hard blow]
# PLANT --plant=lost_borrowed -> [the creak of the pump's line is no more than 6 dB under it], [the pump's rising flood is no more than 6 dB under it]
extends "res://tests/warning_under_blow_test.gd"

# Rule: a sound that is harmless elsewhere and warns here (audio.gd `warn_at`) keeps the rule of every warning: at its
# loudest place it is at least 1 dB quieter than the ball's own hard blow. It is also never lost under it. Measured as
# warning_under_blow_test does, in the mix of a fight, each alone.
const Pump := preload("res://src/presentation/flume_pump.gd")
const Winch := preload("res://src/presentation/dam_winch.gd")
const LEAST_DB := 6.0
# The pump's and the gate's warnings, as they play them: sound, pitch, level, and how long each is listened to. All are
# told beside the ball here, where a warning is loudest.
const BORROWED := {
	"the creak of the pump's line": ["guard_creak", 1.0, Pump.CREAK_DB, 1.0],
	"the pump's rising flood": ["sluice_gush_roar", 0.8, Pump.FLOOD_DB, 1.5],
	"the first call of the gate's count": ["quick_sync_horn", 0.8, Winch.CALL_DB["quick_sync_horn"], 1.2],
	"the second call of the gate's count": ["sluice_gush_roar", 0.92, Winch.CALL_DB["sluice_gush_roar"], 1.5],
	"the third call of the gate's count": ["sluice_gush_roar", 1.04, Winch.CALL_DB["sluice_gush_roar"], 1.5],
}


func _run() -> void:
	_t = T.new("borrowed_warnings_test")
	_game = Game.new()
	_game.test_mode = true
	_game.table = "slice"
	root.add_child(_game)
	while _game.flow == null or _game.presentation == null:
		await physics_frame
	_audio = _game.presentation.audio
	_audio.live_output = true
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(1)
	_audio.bake_now()
	_rate = int(AudioServer.get_mix_rate())
	_tap.buffer_length = 4.0
	AudioServer.add_bus_effect(0, _tap)
	_game.player.body().freeze = true
	var ball: Vector3 = _game.player.shown_position()
	var struck: Node3D
	for i in 4:
		var enemy = _game.combat.spawn_enemy("plated_brute" if i == 0 else "chaser", _game.ctx.terrain.drop_point(ball.x + 4.0 + i * 6.0, ball.z + i * 3.0, 1.5))
		enemy.max_hp = 99999.0
		enemy.hp = 99999.0
		enemy.set_physics_process(false)
		if i == 0:
			struck = enemy
	_audio.set_volume("Music", 0.0)
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Ambient"), true)
	AudioServer.set_bus_mute(AudioServer.get_bus_index("StingerMusic"), true)
	await _take(3.0)
	for i in TRIES:
		if _level(await _take(1.0)) < QUIET_BELOW_DB:
			break
	_t.check("the mix is that of a fight", _audio.mix_state() in MixRows.FIGHT_STATES and _audio.fight_room() == 1.0, _audio.mix_state())
	_strayed = 0
	var blow := await _loudest("the hard blow", func() -> void: _game.events.enemy_struck.emit(struck, "ram", MixRows.HARD_BLOW_FORCE + 5.0), 0.8, ["ball_blow", "womp"])
	for name: String in BORROWED:
		var row: Array = BORROWED[name]
		var say := func() -> void:
			_audio.clear_sound_gap()
			_audio.warn_at(row[0], ball, row[2], row[1])
			if _plant == "loud_borrowed":
				_shift_all(PLANT_DB)
			elif _plant == "lost_borrowed":
				_shift_all(-PLANT_DB)
		var level := await _loudest(name, say, row[3], [row[0]])
		print("%s: %+.1f dB against the hard blow" % [name, level - blow])
		_t.check("%s stays %.0f dB under the hard blow" % [name, UNDER_DB], level <= blow - UNDER_DB, "%+.1f dB" % (level - blow))
		_t.check("%s is no more than %.0f dB under it" % [name, LEAST_DB], level >= blow - LEAST_DB, "%+.1f dB" % (level - blow))
	_t.check("the mix is held through every take", _strayed == 0, "%d steps outside it" % _strayed)
	AudioServer.remove_bus_effect(0, AudioServer.get_bus_effect_count(0) - 1)
	quit(_t.verdict())
