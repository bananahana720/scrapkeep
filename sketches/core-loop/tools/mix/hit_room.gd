extends SceneTree

# Records how the player's own hits stand in the music, for hit_room.py, which measures it. Three scenes of one park:
# a calm road, a crowded fight and the drop of the table's peak. Headless; the sound is made in real time and goes to files.
#
#   godot --headless --path . --script res://tools/mix/hit_room.gd -- --out=<absolute folder> [--stage=6] [--stub=1]
#
# --stub=1 plays test tones where the recordings are missing: it proves that the tool runs and nothing about the sound.

const AceStub := preload("res://tools/support/ace_stub.gd")
const AudioDirector := preload("res://src/presentation/audio.gd")
const Game := preload("res://src/game.gd")
const Recording := preload("res://src/presentation/recording.gd")
const TableRules := preload("res://src/world/table_rules.gd")
# Taken before a hit makes its room, behind the filter that is always first on these buses.
const BEFORE := {"drums_before": "AceDrums", "bass_before": "AceBass", "tune_before": "AceOther"}
const TAPS := {"drums": "AceDrums", "bass": "AceBass", "tune": "AceOther", "music": "Music", "hits": "SfxHits", "sfx": "SFX", "all": "Master"}
# What lands in every scene, one after the other: the kind of blow and its force. The last is a machine thrown on the beat.
const BLOWS := [["ram", 30.0], ["ram", 50.0], ["ram", 90.0], ["ram", 160.0], ["pin", 90.0]]
const EVERY_S := 1.37
const SCENE_S := 43.0
# Blow after blow, as in a crowd.
const FLURRY := {"from_s": 37.0, "every_s": 0.25, "count": 16, "force": 60.0}

var _out := ""
var _stage := 6
var _taps := {}
var _game: Game
var _audio: AudioDirector
var _log := {"scenes": [], "hits": []}


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg.begins_with("--stage="):
			_stage = int(arg.trim_prefix("--stage="))
		elif arg == "--stub=1":
			var _dir := AceStub.install()
	if not _out.is_absolute_path():
		printerr("hit_room: needs -- --out=<absolute folder>")
		quit(2)
		return
	if not Recording.may_start(true):
		quit(Recording.REFUSED)
		return
	_run.call_deferred()


@warning_ignore_start("unsafe_method_access", "unsafe_property_access")
func _run() -> void:
	var _e := DirAccess.make_dir_recursive_absolute(_out)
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
	await create_timer(1.0).timeout
	for scene: String in ["calm", "busy", "drop"]:
		await _scene(scene)
	var file := FileAccess.open(_out.path_join("hit_room.json"), FileAccess.WRITE)
	var _ok := file.store_string(JSON.stringify(_log, "  "))
	file.close()
	print("hit_room: done, %s" % _out)
	quit()


func _scene(scene: String) -> void:
	var audio := _audio
	audio.held_pressure = 0.0
	_game.flow.enter_stage(_stage, Vector3.ZERO, false)
	var machine := Node3D.new()
	root.add_child(machine)
	var until := Time.get_ticks_msec() + 60000
	while Time.get_ticks_msec() < until and not (audio.sound_ready and audio.ace_playing() and audio.band_on_players()):
		await process_frame
	await create_timer(6.0).timeout
	_tap(true)
	if scene != "calm":
		audio.held_pressure = 1.0
	if scene == "drop":
		_game.events.table_phase.emit(TableRules.MODE)
		await create_timer(4.0).timeout
		_game.events.table_phase.emit(TableRules.PEAK)
	await create_timer(4.0).timeout
	# All from the same block of the mixer on, so that they can be added and compared.
	AudioServer.lock()
	for tap: String in _taps:
		_taps[tap].set_recording_active(true)
	AudioServer.unlock()
	var from := Time.get_ticks_usec()
	var at := 0.0
	var due := 1.0
	var blow := 0
	var struck := 0
	var shot := 0.0
	var warned := 0.0
	while at < SCENE_S:
		at = (Time.get_ticks_usec() - from) / 1e6
		if at >= due and due < FLURRY["from_s"] - 1.0:
			_hit(machine, scene, at, BLOWS[blow % BLOWS.size()], "single")
			blow += 1
			due += EVERY_S
		if struck < FLURRY["count"] and at >= FLURRY["from_s"] + struck * FLURRY["every_s"]:
			_hit(machine, scene, at, ["ram", FLURRY["force"]], "flurry")
			struck += 1
		if scene == "busy" and at >= shot:
			_game.events.enemy_struck.emit(machine, "runner", 6.0)
			shot += 0.13
		if scene == "busy" and at >= warned:
			var _w: bool = audio.play("threat_instant", 0.0, 1.0, "SFX", "threat_whistle", 3)
			warned += 0.9
		await process_frame
	var faders := {}
	AudioServer.lock()
	for tap: String in _taps:
		_taps[tap].set_recording_active(false)
	AudioServer.unlock()
	for tap: String in _taps:
		var bus := AudioServer.get_bus_index(TAPS.get(tap, BEFORE.get(tap, "")))
		_taps[tap].get_recording().save_to_wav(_out.path_join("%s_%s.wav" % [scene, tap]))
		faders[tap] = AudioServer.get_bus_volume_db(bus)
	_log["scenes"].append({"scene": scene, "pack": audio.music_state().get("pack", ""), "section": audio.ace.section, "state": audio.mix_state(),
		"native": audio.band_on_players(), "beat_s": audio.ace.grid_beat / 44100.0, "faders": faders, "seconds": at, "missing": audio.ace_missing})
	print("hit_room: ", _log["scenes"].back())
	_tap(false)
	machine.queue_free()
	_game.events.table_phase.emit("")


func _hit(machine: Node3D, scene: String, at: float, blow: Array, run: String) -> void:
	_game.events.enemy_struck.emit(machine, blow[0], blow[1])
	_log["hits"].append({"scene": scene, "at": at, "kind": blow[0], "force": blow[1], "run": run})


func _tap(on: bool) -> void:
	var all := TAPS.merged(BEFORE)
	for tap: String in all:
		var bus := AudioServer.get_bus_index(all[tap])
		if bus < 0:
			continue
		if on:
			_taps[tap] = AudioEffectRecord.new()
			AudioServer.add_bus_effect(bus, _taps[tap], 1 if tap in BEFORE else -1)
		else:
			for i in range(AudioServer.get_bus_effect_count(bus) - 1, -1, -1):
				if AudioServer.get_bus_effect(bus, i) == _taps[tap]:
					AudioServer.remove_bus_effect(bus, i)
	if not on:
		_taps.clear()
