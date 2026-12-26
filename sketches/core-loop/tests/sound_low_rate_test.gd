extends SceneTree

const Game := preload("res://src/game.gd")
const LowRate := preload("res://tests/support/low_rate.gd")
const T := preload("res://tests/support/t.gd")

# Rule: the game sounds the same on a sound device with a low mix rate, such as a headset in a call. A filter that stands
# above half the rate makes the sound grow until it is no number any more, and its bus is silent from then on.
# Each rate is a game of its own (support/low_rate.gd). The filters close and open once, a bad hurt's too, a tone plays on one bus after the other, and each bus is as loud as at 44.1 kHz.

const RATE_ARG := "child_rate="
const TOLD := "BUS LEVELS "
const USUAL := 44100
const LOW := [32000, 16000, 8000]
const TONE_HZ := 440.0
const TONE := 0.1
const APART_DB := 3.0
const SILENT_DB := -60.0
const DARK_HZ := 2500.0
const HZ := 60
const HURT := {"hz": 900.0, "hold_s": 0.25, "back_s": 0.4, "gap_s": 0.7}
# The part of the tone that is measured, by the sound device's own clock.
const MEASURED_S := [0.5, 0.8]
const TONE_S := 3

var t := T.new("sound_low_rate_test")


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(RATE_ARG):
			_child.call_deferred()
			return
	_run.call_deferred()


func _run() -> void:
	var usual := _levels_at(USUAL)
	t.check("at %d Hz every bus sounds" % USUAL, usual.size() > 5 and usual.values().all(func(db): return db > SILENT_DB), str(usual))
	for rate: int in LOW:
		var levels := _levels_at(rate)
		var off := []
		for bus: String in usual:
			var db: float = levels.get(bus, -INF)
			if not absf(db - usual[bus]) <= APART_DB:
				off.append("%s %.1f, not %.1f dB" % [bus, db, usual[bus]])
		t.check("at %d Hz every bus is as loud as at %d Hz" % [rate, USUAL], levels.size() == usual.size() and off.is_empty(), "%d buses: %s" % [levels.size(), off])
	var steps := LowRate.run(LOW[0], "res://tests/sound_steps_test.gd")
	t.check("at %d Hz too no sound changes with a click (sound_steps_test)" % LOW[0], steps["code"] == 0 and not "SCRIPT ERROR" in steps["said"],
		"exit %d: %s" % [steps["code"], Array(String(steps["said"]).split("\n")).filter(func(line): return "-> FAIL" in line or "SCRIPT ERROR" in line or "_test: " in line)])
	quit(t.verdict())


func _levels_at(rate: int) -> Dictionary:
	var game := LowRate.run(rate, "res://tests/sound_low_rate_test.gd", [RATE_ARG + str(rate)])
	var said: String = game["said"]
	t.check("the game at %d Hz runs without a script error, and its folder is gone again" % rate,
		game["code"] == 0 and game["gone"] and not "SCRIPT ERROR" in said, "exit %d: %s" % [game["code"], said.right(600)])
	for line in said.split("\n"):
		if line.begins_with(TOLD):
			var told: Dictionary = JSON.parse_string(line.trim_prefix(TOLD))
			t.check("the engine mixes at %d Hz" % rate, int(told["rate"]) == rate, str(told["rate"]))
			return told["levels"]
	return {}


func _child() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "slice"
	root.add_child(game)
	var audio = game.presentation.audio
	audio.live_output = true
	audio.bake_now()
	audio.set_process(false)
	for busy: bool in [true, false]:
		for stem: String in audio.ACE_STEM_BUSES:
			audio.filter_stem(stem, DARK_HZ if busy else audio.MusicDsp.LPF_REST_HZ)
		audio.music_dsp.step(0.0, {"slowed": busy})
		if busy:
			audio.hurt_hole.open(HURT)
		for i in HZ:
			audio.step_stem_filters(1.0 / HZ)
			audio.music_dsp.step_moments(1.0 / HZ)
			audio.hurt_hole.step(1.0 / HZ)
	audio.set_muted(false)
	# The game's own sounds stay out of the measuring.
	game.process_mode = Node.PROCESS_MODE_DISABLED
	for own in game.find_children("*", "", true, false):
		if own is AudioStreamPlayer or own is AudioStreamPlayer2D or own is AudioStreamPlayer3D:
			own.stop()
	# One bus at a time: where one runs into another, their tones would add up or cancel by chance.
	var levels := {}
	for i in AudioServer.bus_count:
		var bus := AudioServer.get_bus_name(i)
		var player := AudioStreamPlayer.new()
		player.stream = _tone()
		player.bus = bus
		root.add_child(player)
		player.play()
		levels[bus] = -200.0
		while player.get_playback_position() < MEASURED_S[1]:
			await process_frame
			if player.get_playback_position() >= MEASURED_S[0]:
				levels[bus] = maxf(levels[bus], AudioServer.get_bus_peak_volume_left_db(i, 0))
		player.free()
	print(TOLD + JSON.stringify({"rate": AudioServer.get_mix_rate(), "levels": levels}))
	quit(0)


func _tone() -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = USUAL
	var data := PackedByteArray()
	data.resize(USUAL * TONE_S * 2)
	for i in USUAL * TONE_S:
		data.encode_s16(i * 2, int(sin(TAU * TONE_HZ * i / USUAL) * TONE * 32767.0))
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = USUAL * TONE_S
	return wav
