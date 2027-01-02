extends SceneTree

# Records 30 seconds of the ball's blows through the game's own sound, so that an ear can judge them: eight rams from light to
# heavy, four throws, four hooks, four landings, the four in a row twice, then a crowd of rams with two warnings. Headless;
# the sound is made in real time and goes to a file.
#
#   godot --headless --path . --script res://tools/mix/steel_reel.gd -- --out=<absolute path, no ending> [--boss=2] [--hits=0] [--stub=1]
#
# --boss=2 plays them over the first boss's second theme, --hits=0 leaves the blows out. Without a boss there is no music at all:
# with --hits=0 the file must then be silent, or the tool fails.
# --stub=1 plays test tones where the recordings are missing: it proves that the tool runs and nothing about the sound.
# <out>.txt says what sounds when, in the file's own time.

const AceStub := preload("res://tools/support/ace_stub.gd")
const AudioDirector := preload("res://src/presentation/audio.gd")
const Game := preload("res://src/game.gd")
const MusicDsp := preload("res://src/presentation/music_dsp.gd")
const LONG_S := 30.0
const SILENT := 0.001
const FORCES: Array[float] = [10.0, 25.0, 40.0, 50.0, 70.0, 100.0, 130.0, 160.0]
const LANDINGS: Array[float] = [20.0, 60.0, 90.0, 140.0]
const CROWD: Array[float] = [18.0, 60.0, 30.0, 110.0]

var _out := ""
var _boss := 0
var _hits := true
var _game: Game
var _audio: AudioDirector


# Enough of a machine for what the game asks of one that was hit.
class Foe extends Node3D:
	func is_dead() -> bool:
		return false


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg.begins_with("--boss="):
			_boss = int(arg.trim_prefix("--boss="))
		elif arg == "--hits=0":
			_hits = false
		elif arg == "--stub=1":
			var _dir := AceStub.install()
	if not _out.is_absolute_path():
		printerr("steel_reel: needs -- --out=<absolute path, no ending>")
		quit(2)
		return
	_run.call_deferred()


# What is told when: [second, what, force].
func _script() -> Array:
	var plan := []
	if not _hits:
		return plan
	for i in FORCES.size():
		plan.append([0.5 + i * 0.75, "ram", FORCES[i]])
	for i in 4:
		plan.append([7.2 + i * 0.75, "throw", 0.0])
		plan.append([10.5 + i * 0.75, "hook", 0.0])
		plan.append([13.8 + i, "landing", LANDINGS[i]])
	for from: float in [18.4, 21.3]:
		plan.append_array([[from, "ram", 60.0], [from + 0.7, "hook", 0.0], [from + 1.3, "throw", 0.0], [from + 1.85, "landing", 90.0]])
	for i in 16:
		plan.append([24.6 + i * 0.25, "ram", CROWD[i % CROWD.size()]])
	plan.append_array([[25.4, "warning", 0.0], [27.0, "warning", 0.0]])
	plan.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return plan


@warning_ignore_start("unsafe_method_access", "unsafe_property_access")
func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = Game.LAUNCH_TABLE
	root.add_child(_game)
	while _game.presentation == null or _game.presentation.audio == null:
		await process_frame
	# Before it starts, or its players stay off in a headless run.
	_audio = _game.presentation.audio
	_audio.live_output = true
	_audio.engine.warm_stingers = true
	_game.ctx.calm = true
	while not _audio.sound_ready:
		await process_frame
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await create_timer(3.0).timeout
	_audio.held_pressure = 1.0
	if _boss > 0:
		_game.events.boss_arena_entered.emit()
		await create_timer(12.0).timeout
		if _boss > 1:
			_game.events.boss_phase_changed.emit(_boss, "")
	await create_timer(8.0 if _boss > 0 else 4.0).timeout
	# The park stands still, so that nothing in it sounds: no rolling ball, no crates, no voices. Only the sound goes on.
	_audio.process_mode = Node.PROCESS_MODE_ALWAYS
	_game.process_mode = Node.PROCESS_MODE_DISABLED
	_quiet()
	await create_timer(1.0).timeout
	var foe := Foe.new()
	root.add_child(foe)
	var record := AudioEffectRecord.new()
	AudioServer.add_bus_effect(0, record)
	record.set_recording_active(true)
	var told := []
	var plan := _script()
	var from := Time.get_ticks_usec()
	var at := 0.0
	while at < LONG_S:
		at = (Time.get_ticks_usec() - from) / 1e6
		while not plan.is_empty() and plan[0][0] <= at:
			var row: Array = plan.pop_front()
			told.append([at, row[1], row[2]])
			_tell(foe, row[1], row[2])
		await process_frame
	record.set_recording_active(false)
	var sound := record.get_recording()
	var _dir := DirAccess.make_dir_recursive_absolute(_out.get_base_dir())
	var _wav := sound.save_to_wav(_out + ".wav")
	# The mixer of a headless run is a little slow: the file holds fewer seconds than have passed.
	var pace := sound.get_length() / at
	var lines := told.map(func(row: Array) -> String: return "%5.1f  %s%s" % [row[0] * pace, row[1], " %d" % int(row[2]) if row[2] > 0.0 else ""])
	var list := FileAccess.open(_out + ".txt", FileAccess.WRITE)
	var _ok := list.store_string("\n".join(lines) + "\n")
	list.close()
	print("steel_reel: %.1f s in %s, pack \"%s\", mix %s, missing %s" % [sound.get_length(), _out + ".wav", _audio.music_state().get("pack", ""), _audio.mix_state(), _audio.ace_missing])
	if not _hits and _boss == 0:
		var loudest := 0.0
		for i in range(0, sound.data.size(), 2):
			loudest = maxf(loudest, absf(sound.data.decode_s16(i) / 32768.0))
		print("steel_reel: with no music and no hits the loudest sample is %.5f" % loudest)
		quit(0 if loudest < SILENT else 1)
		return
	quit()


# The game sets volume and mute of its buses from the settings again and again, and a mute set back in the next frame lets
# bursts of the band through. An effect at the end of the bus is left alone.
func _quiet() -> void:
	if _boss > 0:
		return
	for bus: String in ["Music", "AceDrums", "AceBass", "AceOther", "Ambient", MusicDsp.STINGER_BUS]:
		var closed := AudioEffectAmplify.new()
		closed.volume_db = -80.0
		AudioServer.add_bus_effect(AudioServer.get_bus_index(bus), closed)


func _tell(foe: Node3D, what: String, force: float) -> void:
	match what:
		"ram":
			_game.events.enemy_struck.emit(foe, "ram", force)
		"throw":
			_game.events.machine_thrown.emit(foe, Vector3.ZERO, Vector3.FORWARD, false)
		"hook":
			_game.events.line_state_changed.emit("latched_body", null, Vector3.ZERO, "")
		"landing":
			_game.events.enemy_pinned.emit(foe, force)
			_game.events.enemy_struck.emit(foe, "pin", force)
		"warning":
			var _heard: bool = _audio.play("threat_instant", 0.0, 1.0, "SFX", "threat_whistle", 3)
