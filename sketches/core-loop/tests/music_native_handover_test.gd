extends SceneTree

const Game := preload("res://src/game.gd")
const Ace := preload("res://src/presentation/ace_sequencer.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")
const Flight := preload("res://tests/support/band_flight.gd")
const T := preload("res://tests/support/t.gd")

# The hand-overs between the recorded band on its own players and the synth in the music ring, in the
# live game:
# - A death hands the music from the band to the synth. The pump whose frames cross the hand-over puts
#   the synth's first frames in the ring, silent until its fade-in and playing once the band ramps out,
#   so nothing is lost and nothing jumps in.
# - An ultimate's flight, recalled, hands the music from the synth back to the band. The synth fades
#   out under the band's first frames and is silent in the ring once its ramp has run.
# - A record let go in a stalled frame hands its song over to the band without a silence.
# - A frame that stalls as the band comes back gets a cushion; the band's players start inside it, at
#   their voices' places, before the frame draws.
#
# A stand-in device steps the music clock at 60, 90 and 120 Hz. The Oggs are gitignored, so a cloud
# checkout plays the stub tone tree: this proves timing and levels, never how it sounds.

const SILENT := 0.0001
const STALL_USEC := 300000
# Frames of music left to the bar line when the frame stalls: at least one tick at 60 Hz.
const STALL_LEAD := 1000
const MAX_SEEK_OFF_MS := 50.0
# What counts as heard, as a gain, and the longest gap between two songs that is not one.
const HEARD := 0.01
const MAX_SILENCE_MS := 50

var t := T.new("music_native_handover_test")


func _initialize() -> void:
	if not Array(DirAccess.get_files_at("res://assets/music_ace/spillway")).any(func(name): return name.ends_with(".ogg")):
		AceStub.install()
		print("ACE stems: stub tone tree (no Oggs in this checkout)")
	_run.call_deferred()


func _run() -> void:
	for hz in [60, 90, 120]:
		await _death_hands_to_the_synth(hz)
		await _flight_hands_back_to_the_band(hz)
		await _song_let_go_in_a_stall(hz)
		await _stall_as_the_band_comes_back(hz)
	quit(t.verdict())


func _death_hands_to_the_synth(hz: int) -> void:
	var label := "%d Hz, a death hands the band to the synth" % hz
	var game := _boot()
	var audio = game.presentation.audio
	var engine = audio.engine
	var tick := 1000000 / hz
	_pump(audio, tick, 3.3)
	t.check("%s: the band leads on its own players" % label, audio.ace_playing() and engine.band_muted and bool(audio.pump_telemetry()["native_ace"]))
	game.events.player_died.emit()
	var ramp_out: int = engine.next_beat()
	var queued_before := 0
	var from := 0
	for i in hz * 4:
		queued_before = int(audio.pump_telemetry()["music_queued"])
		from = engine.clock
		audio.advance_device(tick)
		if not engine.band_muted:
			break
	if not t.check("%s: the synth takes over" % label, not engine.band_muted, "synth muted %s" % engine.band_muted):
		game.queue_free()
		await process_frame
		return
	var frames: int = engine.clock - from
	var queued := int(audio.pump_telemetry()["music_queued"])
	var played := int(tick * 44100 / 1000000)
	t.check("%s: the pump that crosses the hand-over puts the synth's frames in the ring" % label,
		queued >= maxi(0, queued_before - played) + frames and audio.out_music.size() == frames,
		"ring %d frames (was %d, %d played), the pump rendered %d, its music %d frames" % [queued, queued_before, played, frames, audio.out_music.size()])
	var before := 0.0
	var after := 0.0
	for f in audio.out_music.size():
		if from + f < ramp_out - Ace.STOP_RAMP:
			before = maxf(before, audio.out_music[f].length())
		elif from + f >= ramp_out:
			after = maxf(after, audio.out_music[f].length())
	t.check("%s: the synth is silent before its fade-in and plays once the band ramps out" % label,
		audio.out_music.size() == frames and before < SILENT and (from + frames <= ramp_out or after > SILENT),
		"loudest %.4f before the fade, %.4f after it; the slice runs %d to %d, the ramp out begins at %d" % [before, after, from, from + frames, ramp_out])
	game.queue_free()
	await process_frame


func _song_let_go_in_a_stall(hz: int) -> void:
	var label := "%d Hz, a record let go in a stalled frame" % hz
	var game := _boot()
	var audio = game.presentation.audio
	var tick := 1000000 / hz
	_pump(audio, tick, 3.3)
	var stage: String = audio.music_state()["pack"]
	audio.radio_play("miniboss", "miniboss", false)
	_pump(audio, tick, 2.0)
	t.check("%s: the record plays its recorded song" % label, audio.ace_playing() and audio.music_state()["pack"] == "miniboss", str(audio.music_state()["pack"]))
	audio.radio_release()
	audio.advance_device(STALL_USEC, false)
	audio.begin_render_draw_window()
	audio.end_render_draw_window()
	var silent := 0
	var longest := 0
	var back_after := -1
	for i in hz * 6:
		audio.advance_device(tick)
		var heard: bool = (audio.ace.voices + audio.ace.fading).any(func(v): return v.effective_gain > HEARD)
		silent = 0 if heard else silent + 1
		longest = maxi(longest, silent)
		if back_after < 0 and audio.music_state()["pack"] == stage and audio.ace.voices.any(func(v): return v.effective_gain > HEARD):
			back_after = i
	print("%s: silent for %d ms at most, the band is heard after %d ms" % [label, longest * 1000 / hz, back_after * 1000 / hz])
	t.check("%s: the stage's band comes back" % label, back_after >= 0, "%s" % audio.music_state()["pack"])
	t.check("%s: and no silence comes between" % label, longest * 1000 / hz <= MAX_SILENCE_MS, "%d ms" % (longest * 1000 / hz))
	game.queue_free()
	await process_frame


func _flight_hands_back_to_the_band(hz: int) -> void:
	var label := "%d Hz, a recalled flight hands the synth back to the band" % hz
	var game := _boot()
	var audio = game.presentation.audio
	var engine = audio.engine
	var tick := 1000000 / hz
	_pump(audio, tick, 3.3)
	Flight.take_off(game)
	_pump(audio, tick, 2.0)
	t.check("%s: the synth plays through the flight" % label, not audio.ace_playing() and not engine.band_muted)
	Flight.recall(game)
	var fade_end: int = audio.ace.sound_from() + Ace.STOP_RAMP
	var tail := 0.0
	var seen := false
	for i in hz * 4:
		var from: int = engine.clock
		audio.advance_device(tick)
		if engine.band_muted:
			break
		if audio.out_music.size() != engine.clock - from:
			continue
		for f in range(maxi(0, fade_end - from), audio.out_music.size()):
			tail = maxf(tail, audio.out_music[f].length())
			seen = true
	t.check("%s: the band is due back" % label, fade_end > Ace.STOP_RAMP, "sounds from %d" % (fade_end - Ace.STOP_RAMP))
	t.check("%s: the band takes over on its own players" % label, audio.ace_playing() and engine.band_muted, "band %s, synth muted %s" % [audio.ace_playing(), engine.band_muted])
	t.check("%s: the synth is silent in the ring once its ramp has run" % label, seen and tail < SILENT,
		"a slice past the ramp seen %s, its loudest synth frame %.4f" % [seen, tail])
	game.queue_free()
	await process_frame


func _stall_as_the_band_comes_back(hz: int) -> void:
	var label := "%d Hz, a frame stalls as the band comes back" % hz
	var game := _boot()
	var audio = game.presentation.audio
	var engine = audio.engine
	var tick := 1000000 / hz
	_pump(audio, tick, 3.3)
	Flight.take_off(game)
	_pump(audio, tick, 2.0)
	Flight.recall(game)
	# The band comes back at once or on the next bar line, up to 1.4 s on. The frame just before that stalls.
	var due: int = audio.ace.sound_from()
	for i in hz * 2:
		if due - engine.clock <= STALL_LEAD:
			break
		audio.advance_device(tick)
	t.check("%s: no voice sounds before the stall" % label, due >= engine.clock and audio.ace.voices.is_empty(),
		"due at %d, music at %d, %d voices" % [due, engine.clock, audio.ace.voices.size()])
	audio.advance_device(STALL_USEC, false)
	audio.begin_render_draw_window()
	audio.end_render_draw_window()
	var started: bool = audio.ace_playing() and not audio.ace.voices.is_empty()
	var seek: Dictionary = audio.pump_telemetry()
	t.check("%s: the band's voices start inside the cushion" % label, started,
		"band %s, %d voices, music at %d" % [audio.ace_playing(), audio.ace.voices.size(), engine.clock])
	t.check("%s: the band's players start inside the cushion, at their voices' places" % label,
		int(seek["band_players"]) > 0 and float(seek["band_players_off_ms"]) <= MAX_SEEK_OFF_MS,
		"%d players, the furthest %.1f ms from its voice" % [int(seek["band_players"]), float(seek["band_players_off_ms"])])
	game.queue_free()
	await process_frame


func _boot() -> Game:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(0)
	game.player.set_frozen(true)
	game.run.mass = 100.0
	var audio = game.presentation.audio
	audio.bake_now()
	audio.set_process(false)
	audio.advance_music(0)
	audio.stand_in_device()
	return game


func _pump(audio, tick: int, seconds: float) -> void:
	for i in roundi(seconds * 1000000.0 / tick):
		audio.advance_device(tick)
