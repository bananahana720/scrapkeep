extends SceneTree

const Game := preload("res://src/game.gd")
const T := preload("res://tests/support/t.gd")

# Rule: the game sounds the same on a sound device with a low mix rate, such as a headset in a call. A filter that stands
# above half the rate makes the sound grow until it is no number any more, and its bus is silent from then on.
# The rate is fixed when the engine starts, so each rate is a game of its own, in a folder that links to this project and
# has its own project file. The filters close and open once, a tone plays on every bus, and each bus is as loud as at 44.1 kHz.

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
# The part of the tone that is measured, by the sound device's own clock.
const MEASURED_S := [1.0, 1.5]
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
	quit(t.verdict())


func _levels_at(rate: int) -> Dictionary:
	var here := ProjectSettings.globalize_path("res://").trim_suffix("/")
	var there := ProjectSettings.globalize_path("user://low_rate_%d_%d" % [rate, OS.get_process_id()])
	DirAccess.make_dir_recursive_absolute(there)
	var dir := DirAccess.open(there)
	var project := FileAccess.open(there + "/project.godot", FileAccess.WRITE)
	project.store_string(FileAccess.get_file_as_string(here + "/project.godot") + "\n[audio]\n\ndriver/mix_rate=%d\n" % rate)
	project.close()
	var links := []
	var from := DirAccess.open(here)
	from.include_hidden = true
	for name in Array(from.get_directories()) + Array(from.get_files()):
		if name != "project.godot" and dir.create_link(here.path_join(name), there.path_join(name)) == OK:
			links.append(name)
	var out := []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--audio-driver", "Dummy", "--path", there,
		"-s", "res://tests/sound_low_rate_test.gd", "--", RATE_ARG + str(rate)], out, true)
	for name: String in links + ["project.godot"]:
		dir.remove(name)
	t.eq("the folder of the game at %d Hz is gone again" % rate, DirAccess.remove_absolute(there), OK)
	var said := String(out[0]) if not out.is_empty() else ""
	t.check("the game at %d Hz runs without a script error" % rate, code == 0 and not "SCRIPT ERROR" in said, "exit %d: %s" % [code, said.right(600)])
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
		for i in HZ:
			audio.step_stem_filters(1.0 / HZ)
			audio.music_dsp.step_moments(1.0 / HZ)
	audio.set_muted(false)
	var player: AudioStreamPlayer
	for i in AudioServer.bus_count:
		player = AudioStreamPlayer.new()
		player.stream = _tone()
		player.bus = AudioServer.get_bus_name(i)
		root.add_child(player)
		player.play()
	var levels := {}
	while player.get_playback_position() < MEASURED_S[1]:
		await process_frame
		if player.get_playback_position() < MEASURED_S[0]:
			continue
		for i in AudioServer.bus_count:
			var bus := AudioServer.get_bus_name(i)
			levels[bus] = maxf(levels.get(bus, -200.0), AudioServer.get_bus_peak_volume_left_db(i, 0))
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
