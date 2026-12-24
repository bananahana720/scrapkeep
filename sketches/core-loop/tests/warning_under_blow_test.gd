# PLANT --plant=loud -> [the warning at its hit stays]
# PLANT --plant=mute -> [the hard blow is heard]
extends SceneTree

# Rule: "leave this spot" at the moment of its hit is at least 1 dB quieter than the ball's own hard blow. Each is
# played alone, in the mix of a fight, and measured where the game's sound leaves it: ear-weighted, its loudest 0.1 s.
# The blow is its strike and its womp, without the clap that a blow on the beat adds, so the rule holds off the beat too.
# This compares two sounds. It does not promise how they stand to each other in a real fight.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
const T := preload("res://tests/support/t.gd")

const UNDER_DB := 1.0
const TIMES := 3
const TRIES := 12
const CLAP := "onbeat_clap"
# Known exception: the whistle that a plain mark in the air gives is as loud as the blow (measured 0.24 dB over it). It
# may not grow louder than this, 0.1 dB for the takes included. A sound that keeps the rule leaves this table.
const KNOWN_OVER_DB := {"threat_whistle": 0.35}
const QUIET_DB := 15.0
const QUIET_BELOW_DB := -60.0
const PLANT_DB := 14.0
const SILENCE_DB := -120.0

var _t := T.new("warning_under_blow_test")
var _game
var _audio
var _tap := AudioEffectCapture.new()
var _rate := 0
var _plant := ""


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--plant="):
			_plant = arg.trim_prefix("--plant=")
	_run.call_deferred()


func _run() -> void:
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
	# A mute of these buses is undone at the next change of the mix.
	for bus in ["Music", "Ambient"]:
		_audio.set_volume(bus, 0.0)
	AudioServer.set_bus_mute(AudioServer.get_bus_index("StingerMusic"), true)
	# What the enemies say on their arrival has to be over.
	await _take(3.0)
	for i in TRIES:
		if _level(await _take(1.0)) < QUIET_BELOW_DB:
			break
	_t.check("the mix is that of a fight", _audio.mix_state() in MixRows.FIGHT_STATES, _audio.mix_state())
	var hard := func() -> void:
		if _plant != "mute":
			_game.events.enemy_struck.emit(struck, "ram", MixRows.HARD_BLOW_FORCE + 5.0)
	var warn := func(sound: String) -> void:
		_audio.play_at("threat_projectile", ball + Vector3(8.0, 0.0, 0.0), PLANT_DB if _plant == "loud" else 0.0, 1.0, "SFX", sound, 2)
	var blow := await _loudest("the hard blow", hard, 0.8, ["ball_blow", "womp"])
	var warning := await _loudest("the warning", warn.bind("leave_spot"), 2.2, ["leave_spot"])
	_t.check("the warning at its hit stays %.0f dB under the hard blow" % UNDER_DB, warning <= blow - UNDER_DB,
		"warning %.1f dB, blow %.1f dB" % [warning, blow])
	for sound in KNOWN_OVER_DB:
		var level := await _loudest(sound, warn.bind(sound), 1.2, [sound])
		print("known exception: %s is %+.1f dB against the hard blow" % [sound, level - blow])
		if _plant != "loud":
			_t.check("%s, a known exception, is no louder than it was" % sound, level - blow <= KNOWN_OVER_DB[sound], "%+.1f dB" % (level - blow))
	AudioServer.remove_bus_effect(0, AudioServer.get_bus_effect_count(0) - 1)
	quit(_t.verdict())


# The middle one of three takes, each after a silence of its own. A take with the clap in it does not count.
func _loudest(name: String, sound: Callable, seconds: float, wanted: Array) -> float:
	var takes: Array[float] = []
	var before := SILENCE_DB
	var played := true
	for i in TRIES:
		if takes.size() == TIMES:
			break
		await _take(1.2)
		before = maxf(before, _level(await _take(0.3)))
		_audio.cue_log.clear()
		sound.call()
		var frames := await _take(seconds)
		var cues: Array = _audio.cue_log.filter(func(cue): return cue[2] == "now").map(func(cue): return cue[1])
		if CLAP in cues:
			continue
		takes.append(_level(frames))
		played = played and wanted.all(func(one): return one in cues)
	takes.sort()
	_t.check("%s is heard, alone" % name, takes.size() == TIMES and played and takes[0] > before + QUIET_DB, "%s dB, %.1f dB before it" % [takes, before])
	return takes[takes.size() / 2] if not takes.is_empty() else SILENCE_DB


# What the game puts out in the next `seconds` of sound. The sound's own clock counts, not the game's.
func _take(seconds: float) -> PackedVector2Array:
	_tap.clear_buffer()
	var out := PackedVector2Array()
	var wanted := int(seconds * _rate)
	for i in 6000:
		await physics_frame
		out.append_array(_tap.get_buffer(_tap.get_frames_available()))
		if out.size() >= wanted:
			return out.slice(0, wanted)
	_t.check("the sound runs", false, "%d of %d frames came" % [out.size(), wanted])
	return out


# Loudest 0.1 s in LUFS (ITU-R BS.1770), in steps of 10 ms.
func _level(frames: PackedVector2Array) -> float:
	var shelf := _biquad(1681.974450955533, 0.7071752369554196, 3.999843853973347)
	var high := _biquad(38.13547087602444, 0.5003270373238773)
	var step := _rate / 100
	var sums: Array[float] = []
	var sum := 0.0
	var a1 := Vector2.ZERO
	var a2 := Vector2.ZERO
	var b1 := Vector2.ZERO
	var b2 := Vector2.ZERO
	for i in frames.size():
		var x := frames[i]
		var y := x * shelf[0] + a1
		a1 = x * shelf[1] - y * shelf[3] + a2
		a2 = x * shelf[2] - y * shelf[4]
		var z := y * high[0] + b1
		b1 = y * high[1] - z * high[3] + b2
		b2 = y * high[2] - z * high[4]
		sum += z.length_squared()
		if i % step == step - 1:
			sums.append(sum / step)
			sum = 0.0
	var best := 0.0
	for i in maxi(0, sums.size() - 9):
		best = maxf(best, sums.slice(i, i + 10).reduce(func(a, b): return a + b) / 10.0)
	return maxf(SILENCE_DB, -0.691 + 10.0 * log(best + 1e-13) / log(10.0))


# The two filters of BS.1770 at any rate: a high shelf of `db`, or without it a high pass. As b0, b1, b2, a1, a2.
func _biquad(hz: float, q: float, db := 0.0) -> Array[float]:
	var k := tan(PI * hz / _rate)
	var a0 := 1.0 + k / q + k * k
	var back: Array[float] = [2.0 * (k * k - 1.0) / a0, (1.0 - k / q + k * k) / a0]
	if db == 0.0:
		return [1.0, -2.0, 1.0, back[0], back[1]]
	var top := pow(10.0, db / 20.0)
	var mid := pow(top, 0.4996667741545416)
	return [(top + mid * k / q + k * k) / a0, 2.0 * (k * k - top) / a0, (top - mid * k / q + k * k) / a0, back[0], back[1]]
