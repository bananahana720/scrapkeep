extends SceneTree

const Game := preload("res://src/game.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const Ace := preload("res://src/presentation/ace_sequencer.gd")
const Rows := preload("res://src/presentation/music_rows.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")
const Flight := preload("res://tests/support/band_flight.gd")
const T := preload("res://tests/support/t.gd")

# The live game plays the recorded band through its own players, on the audio device's clock. A
# paused game stops the ball while that music plays on: the drums hold the level they had when
# the pause began and follow the ball again once play resumes. That holds when the pause began
# while an ultimate's flight had turned the band off and the band came back before play resumed.
#
# A stand-in device steps the music clock at 60, 90 and 120 Hz, one physics tick at a time, so the
# live path runs headless. The Oggs are gitignored, so a cloud checkout plays the stub tone tree:
# this proves levels and timing, never how the drums sound.

const ROLLING := 0.6
const BUMPED := 0.1
const BUMP_S := 0.1
const PAUSE_EXTRA_STEPS := 3

var t := T.new("music_native_pause_test")


func _initialize() -> void:
	if not Array(DirAccess.get_files_at("res://assets/music_ace/spillway")).any(func(name): return name.ends_with(".ogg")):
		AceStub.install()
		print("ACE stems: stub tone tree (no Oggs in this checkout)")
	_run.call_deferred()


func _run() -> void:
	for hz in [60, 90, 120]:
		await _pause_on_live_path(hz)
		await _pause_while_band_off(hz)
	quit(t.verdict())


func _boot(label: String) -> Game:
	var game := Game.new()
	game.table = "park"
	game.test_mode = true
	root.add_child(game)
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(0)
	game.player.set_frozen(true)
	var audio = game.presentation.audio
	audio.bake_now()
	audio.set_process(false)
	audio.advance_music(0)
	if not t.check("%s: the recorded band plays the level" % label, Rows.pack_on_disk(audio.ace_manifest) and audio.ace_playing()):
		game.queue_free()
		return null
	audio.stand_in_device()
	return game


# Runs the stand-in device one physics tick at a time until the music clock has moved on by frames,
# with the ball rolling at fraction of full speed when fraction is not negative.
func _roll(game: Game, hz: int, full: float, fraction: float, frames: int) -> void:
	var audio = game.presentation.audio
	var until: int = audio.engine.clock + frames
	var ticks := 0
	while audio.engine.clock < until and ticks < frames:
		if fraction >= 0.0:
			game.player.state.velocity = Vector3(full * fraction, 0.0, 0.0)
		audio.advance_device(1000000 / hz)
		ticks += 1


func _live(audio) -> bool:
	return bool(audio.pump_telemetry()["native_ace"]) and audio.engine.band_muted and audio.ace_playing()


func _pause_on_live_path(hz: int) -> void:
	var label := "%d Hz, a pause on the live path" % hz
	var game := _boot(label)
	if game == null:
		await process_frame
		return
	var audio = game.presentation.audio
	var engine = audio.engine
	var ace: Ace = audio.ace
	var bar: int = engine.step_len * Harmony.STEPS_PER_BAR
	var phrase: int = bar * Harmony.PHRASE_BARS
	var full := _full_speed(game)
	_roll(game, hz, full, ROLLING, phrase * 2 + bar * 2)
	_roll(game, hz, full, BUMPED, roundi(Harmony.RATE * BUMP_S))
	t.check("%s: the band plays through its own players" % label, _live(audio), "telemetry %s, band muted %s" % [audio.pump_telemetry(), engine.band_muted])
	var before := ace.parameter_gain("drums")
	t.check("%s: the drums play before the pause" % label, before >= 0.9, "drums %.2f" % before)
	game.toggle_pause()
	_roll(game, hz, full, -1.0, phrase * 2 + engine.step_len * PAUSE_EXTRA_STEPS)
	var through := ace.parameter_gain("drums")
	t.check("%s: the drums hold through the pause" % label, through == before and _live(audio),
		"drums %.2f before, %.2f under the pause; live path %s" % [before, through, _live(audio)])
	game.toggle_pause()
	_roll(game, hz, full, 0.0, phrase + bar)
	t.check("%s: after the pause the drums follow the ball again" % label, ace.parameter_gain("drums") == 0.0, "drums %.2f" % ace.parameter_gain("drums"))
	game.queue_free()
	await process_frame


func _pause_while_band_off(hz: int) -> void:
	var label := "%d Hz, a pause taken while a flight turned the band off" % hz
	var game := _boot(label)
	if game == null:
		await process_frame
		return
	var audio = game.presentation.audio
	var engine = audio.engine
	var bar: int = engine.step_len * Harmony.STEPS_PER_BAR
	var phrase: int = bar * Harmony.PHRASE_BARS
	var full := _full_speed(game)
	_roll(game, hz, full, ROLLING, phrase * 2 + bar * 2)
	Flight.take_off(game)
	_roll(game, hz, full, ROLLING, bar)
	t.check("%s: the flight turns the band off" % label, not audio.ace_playing() and not engine.band_muted,
		"band %s, synth muted %s" % [audio.ace_playing(), engine.band_muted])
	game.toggle_pause()
	_roll(game, hz, full, -1.0, bar)
	# The pause menu puts on a record that plays on the stage's band: the band comes back while the
	# game is still paused.
	audio.radio_play("event-surge-run", "event-surge-run", true)
	_roll(game, hz, full, -1.0, phrase)
	t.check("%s: the band is back on the live path before play resumes" % label, _live(audio),
		"telemetry %s, band muted %s, band %s" % [audio.pump_telemetry(), engine.band_muted, audio.ace_playing()])
	game.toggle_pause()
	_roll(game, hz, full, 0.0, phrase + bar)
	var ace: Ace = audio.ace
	t.check("%s: after the pause the drums follow the stopped ball" % label, ace.parameter_gain("drums") == 0.0, "drums %.2f" % ace.parameter_gain("drums"))
	game.queue_free()
	await process_frame


# The ball's speed as a fraction of the fastest tier, which speed_fraction() reads linearly.
func _full_speed(game: Game) -> float:
	var lo := 0.0
	var hi := 1000.0
	for i in 40:
		var mid := (lo + hi) * 0.5
		game.player.state.velocity = Vector3(mid, 0.0, 0.0)
		if game.player.speed_fraction() >= 1.0:
			hi = mid
		else:
			lo = mid
	return hi
