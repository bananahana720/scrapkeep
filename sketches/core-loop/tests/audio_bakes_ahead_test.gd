extends SceneTree

const Game := preload("res://src/game.gd")
const Audio := preload("res://src/presentation/audio.gd")
const MusicEngine := preload("res://src/presentation/music_engine.gd")
const T := preload("res://tests/support/t.gd")
const WAIT_FRAMES := 600000

var _t := T.new("audio_bakes_ahead_test")
var _game


class DrawnAudio extends Audio:
	func _drawn_with_workers() -> bool:
		return true


func _initialize() -> void:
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
	var drawn := DrawnAudio.new()
	drawn.setup(_game.ctx)
	var drawn_ok: bool = drawn.bakes_ahead and drawn.engine.warm_stingers
	root.add_child(drawn)
	root.remove_child(drawn)
	_t.check("BA-2 setup warms the stingers of a game that bakes ahead", drawn_ok, "bakes_ahead %s, warm_stingers %s" % [drawn.bakes_ahead, drawn.engine.warm_stingers])
	drawn.free()
	audio.bakes_ahead = true
	audio.sound_ready = false
	for i in WAIT_FRAMES:
		if audio.sound_ready:
			break
		await process_frame
	var bank_late: bool = not audio.sound_ready
	_t.check("BA-3 a game that bakes ahead starts the band bakes when its bank is ready", audio.sound_ready and Audio.band_bakes()["held"],
		"%sready %s, bakes %s" % ["TIMED OUT: " if bank_late else "", audio.sound_ready, Audio.band_bakes()])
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
	var gone := "Back again. The Warden keeps your last shell."
	audio.speak("shop_entered", gone, 0)
	cues = audio.cue_log_total
	_game.events.stage_entered.emit(2, false)
	late = await _settle(audio, gone, 0)
	var babbled: Array = audio.cues_since(cues).filter(func(row: Array): return row[1] == "babble" and row[2] == "now")
	_t.check("BA-5 a line whose stage changed before it rendered stays silent, and is still rendered and kept",
		babbled.is_empty() and audio.babble_state(gone, 0) == "ready", "%sbabble cues after: %s, state %s" % ["TIMED OUT: " if late else "", babbled, audio.babble_state(gone, 0)])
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
	quit(_t.verdict())


func _settle(audio, text: String, beat: int) -> bool:
	for i in WAIT_FRAMES:
		if audio.babble_state(text, beat) != "rendering":
			return false
		await process_frame
	return audio.babble_state(text, beat) == "rendering"
