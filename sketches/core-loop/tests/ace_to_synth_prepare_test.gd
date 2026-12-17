# smoke: solo timeout=120s
extends SceneTree

const Game := preload("res://src/game.gd")
const Audio := preload("res://src/presentation/audio.gd")
const MusicEngine := preload("res://src/presentation/music_engine.gd")
const MusicRows := preload("res://src/presentation/music_rows.gd")
const Synth := preload("res://src/presentation/synth.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")
const T := preload("res://tests/support/t.gd")

const WAIT_FRAMES := 6000

var _t := T.new("ace_to_synth_prepare_test")
var _saved_stem_dir := ""


func _initialize() -> void:
	_saved_stem_dir = MusicRows.stem_dir
	_run.call_deferred()


func _run() -> void:
	if not Array(DirAccess.get_files_at("res://assets/music_ace/spillway")).any(func(name: String) -> bool: return name.ends_with(".ogg")):
		AceStub.install()
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await process_frame
	game.tuning.set_option(Tuning.MUSIC_KEY, "ace")
	var audio = game.audio()

	Audio.reset_for_tests()
	Synth.clear_note_cache()
	audio.bakes_ahead = true
	audio.sound_ready = false
	var ready := await _wait_ready(audio)
	_t.check("ACE boot finishes bank without preparing Synth engine or lead notes",
		ready and audio.ace_verified() and not MusicEngine.is_prepared() and not Synth.has_note("lead:62"),
		"ready=%s verified=%s prepared=%s lead62=%s" % [ready, audio.ace_verified(), MusicEngine.is_prepared(), Synth.has_note("lead:62")])

	game.tuning.set_option(Tuning.MUSIC_KEY, "synth")
	await process_frame
	var switched_bakes := Audio.band_bakes()
	_t.check("runtime switch to Synth starts full band bake",
		not audio.ace_verified() and bool(switched_bakes["held"]) and int(switched_bakes["want"]) == 2,
		"verified=%s bakes=%s" % [audio.ace_verified(), switched_bakes])

	Audio.reset_band_tasks()
	var after_bakes := Audio.band_bakes()
	_t.check("after ACE-to-Synth band bake completes, MusicEngine is prepared",
		int(after_bakes["scope"]) == 2 and not bool(after_bakes["running"]) and MusicEngine.is_prepared(),
		"bakes=%s remaining_prepare_jobs=%d" % [after_bakes, MusicEngine.prepare_jobs().size()])
	var missing_leads: Array[String] = []
	for midi in range(60, 87):
		var key := "lead:%d" % midi
		if not Synth.has_note(key):
			missing_leads.append(key)
	_t.check("after ACE-to-Synth band bake completes, all prepared lead notes are cached",
		missing_leads.is_empty(),
		"missing_leads=%s" % [missing_leads])

	root.remove_child(game)
	game.free()
	MusicRows.stem_dir = _saved_stem_dir
	Audio.reset_for_tests()
	quit(_t.verdict())


func _wait_ready(audio) -> bool:
	for _i in WAIT_FRAMES:
		if audio.sound_ready:
			return true
		await process_frame
	return bool(audio.sound_ready)
