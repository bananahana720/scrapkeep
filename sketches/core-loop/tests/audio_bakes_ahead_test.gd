extends SceneTree

const Game := preload("res://src/game.gd")
const Audio := preload("res://src/presentation/audio.gd")
const MusicEngine := preload("res://src/presentation/music_engine.gd")
const MusicRows := preload("res://src/presentation/music_rows.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")
const T := preload("res://tests/support/t.gd")
# A wait for a worker is capped in frames, not time (sketch-lint L1). Headless frames run unpaced, so the cap is
# set far above any bake seen; the smoke runner's own timeout stops a hang first.
const WAIT_FRAMES := 600000

# A drawn game bakes its band and warms its stingers on workers whether or not it has a sound
# device (Audio.bakes_ahead). On the dummy driver of a drawn game, the silent self-play frame
# reading among them, the band once rendered each chord, riser and stinger on the main thread
# the frame its bar first asked: 25 to 45 ms frames in stage play and 40 to 120 ms in the boss
# fight on the Mac Studio. A headless game still renders on demand, so no test waits on a worker.

var _t := T.new("audio_bakes_ahead_test")
var _game
var _saved_stem_dir := ""


# A drawn game as setup() would find it, for the one place a headless test cannot be one.
class DrawnAudio extends Audio:
	func _drawn_with_workers() -> bool:
		return true


func _initialize() -> void:
	_saved_stem_dir = MusicRows.stem_dir
	if not Array(DirAccess.get_files_at("res://assets/music_ace/spillway")).any(func(name: String) -> bool: return name.ends_with(".ogg")):
		AceStub.install()
	_t.check("BA-1 a device bakes ahead", Audio.bakes_ahead_on("CoreAudio", true), "a sound device always bakes ahead")
	_t.check("BA-1 a drawn game with no device bakes ahead", Audio.bakes_ahead_on("Dummy", false),
		"the dummy driver of a drawn game must bake on workers, not on the frame its bar asks")
	_t.check("BA-1 a headless game renders on demand", not Audio.bakes_ahead_on("Dummy", true), "a headless test must not start workers")
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await process_frame
	var audio = _game.audio()
	_t.check("BA-2 this headless game does not bake ahead", not audio.bakes_ahead and not audio.engine.warm_stingers,
		"bakes_ahead %s, warm_stingers %s" % [audio.bakes_ahead, audio.engine.warm_stingers])
	_t.check("BA-2 no band bake was started", not Audio.band_bakes()["held"], "bakes %s" % [Audio.band_bakes()])
	# setup() hands the stinger warming whatever it found for baking ahead: a drawn game warms them.
	var drawn := DrawnAudio.new()
	drawn.setup(_game.ctx)
	var drawn_ok: bool = drawn.bakes_ahead and drawn.engine.warm_stingers
	root.add_child(drawn)
	root.remove_child(drawn)
	_t.check("BA-2 setup warms the stingers of a game that bakes ahead", drawn_ok, "bakes_ahead %s, warm_stingers %s" % [drawn.bakes_ahead, drawn.engine.warm_stingers])
	drawn.free()
	# The drawn dummy-driver game: under verified ACE the sound bank finishes without baking the
	# procedural Synth band; switching music to Synth starts the band bakes on workers.
	audio.bakes_ahead = true
	audio.sound_ready = false
	for i in WAIT_FRAMES:
		if audio.sound_ready:
			break
		await process_frame
	var bank_late: bool = not audio.sound_ready
	_t.check("BA-3 under verified ACE, baking ahead finishes the bank without starting Synth band bakes",
		audio.sound_ready and audio.ace_verified() and not Audio.band_bakes()["held"]
		and int(Audio.band_bakes()["scope"]) == 0 and int(Audio.band_bakes()["want"]) == 0,
		"%sready %s, verified %s, bakes %s" % ["TIMED OUT: " if bank_late else "", audio.sound_ready, audio.ace_verified(), Audio.band_bakes()])
	_game.tuning.set_option(Tuning.MUSIC_KEY, "synth")
	await process_frame
	_t.check("BA-3 switching to synth starts the band bakes on workers",
		not audio.ace_verified() and Audio.band_bakes()["held"] and int(Audio.band_bakes()["want"]) == 2,
		"verified %s, bakes %s" % [audio.ace_verified(), Audio.band_bakes()])
	# Moss's bay line rendered 30 to 45 ms on the frame the ball rolled in: it renders on a worker
	# and sounds the frame it is done, so the frame that asks for it does no synth work.
	var line := "Pad's hot. Go on, before the clock notices."
	var cues: int = audio.cue_log_total
	var spoke: bool = audio.speak("shop_left", line, 0)
	_t.check("BA-4 a babble line is asked for without rendering it on the asking frame",
		spoke and audio.babble_state(line, 0) == "rendering" and audio.cue_log_total == cues,
		"spoke %s, state %s, cues %d -> %d" % [spoke, audio.babble_state(line, 0), cues, audio.cue_log_total])
	var late: bool = await _settle(audio, line, 0)
	var said: Array = audio.cue_log.back() if audio.cue_log_total > cues else []
	_t.check("BA-4 it sounds once its worker is done, and is kept", said.size() >= 3 and said[0] == "shop_left" and said[1] == "babble" and said[2] == "now"
		and audio.babble_state(line, 0) == "ready", "%scue %s, state %s" % ["TIMED OUT: " if late else "", said, audio.babble_state(line, 0)])
	cues = audio.cue_log_total
	audio.speak("shop_left", line, 0)
	_t.check("BA-4 a kept line sounds on the frame it is asked for", audio.cue_log_total == cues + 1, "cues %d -> %d" % [cues, audio.cue_log_total])
	# A stage change drops a line still rendering: it never sounds.
	var gone := "Back again. The Warden keeps your last shell."
	audio.speak("shop_entered", gone, 0)
	cues = audio.cue_log_total
	_game.events.stage_entered.emit(2, false)
	late = await _settle(audio, gone, 0)
	var babbled: Array = audio.cues_since(cues).filter(func(row: Array): return row[1] == "babble" and row[2] == "now")
	_t.check("BA-5 a line whose stage changed before it rendered stays silent, and is still rendered and kept",
		babbled.is_empty() and audio.babble_state(gone, 0) == "ready", "%sbabble cues after: %s, state %s" % ["TIMED OUT: " if late else "", babbled, audio.babble_state(gone, 0)])
	# A call card closing is no business of a bay line: the line plays out (call_end ends a caller only).
	var kept := "Shelf's there. Hook's not for sale."
	audio.speak("shop_entered", kept, 0)
	cues = audio.cue_log_total
	audio.call_end()
	late = await _settle(audio, kept, 0)
	babbled = audio.cues_since(cues).filter(func(row: Array): return row[1] == "babble" and row[2] == "now")
	_t.check("BA-6 a call card closing does not silence a bay line still rendering", babbled.size() == 1, "%sbabble cues after: %s" % ["TIMED OUT: " if late else "", babbled])
	root.remove_child(_game)
	_t.check("BA-3 leaving the tree lets go of them", not Audio.band_bakes()["held"], "bakes %s" % [Audio.band_bakes()])
	_game.free()
	_game = null
	MusicRows.stem_dir = _saved_stem_dir
	quit(_t.verdict())


# Frames pass until the line is rendered and kept, which is the frame it sounds; WAIT_FRAMES is the cap.
# True when the cap was hit.
func _settle(audio, text: String, beat: int) -> bool:
	for i in WAIT_FRAMES:
		if audio.babble_state(text, beat) != "rendering":
			return false
		await process_frame
	return audio.babble_state(text, beat) == "rendering"
