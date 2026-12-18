extends SceneTree

const Game := preload("res://src/game.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const Ace := preload("res://src/presentation/ace_sequencer.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")
const T := preload("res://tests/support/t.gd")

# Quitting to the title opens the title's band with its lead: the title reads no play, so the band
# takes none of the last attempt's reads, thin armour included, and its lead fades in with its drums,
# read in the first block past the middle of their ramp. Three ways out of play: a hurt attempt
# retried and quit in the same frame, hurt play, and healthy play. The music steps in frame-sized
# blocks at 60, 90 and 120 Hz, the quit a third of a beat off the beat. The Oggs are gitignored, so a
# cloud checkout plays the stub tone tree: this proves the band's gains, never how it sounds.

const OPEN := 0.99
const TOGETHER := 0.05

var t := T.new("title_band_lead_after_play_test")


func _initialize() -> void:
	if not Array(DirAccess.get_files_at("res://assets/music_ace/spillway")).any(func(name): return name.ends_with(".ogg")):
		AceStub.install()
		print("ACE stems: stub tone tree (no Oggs in this checkout)")
	_run.call_deferred()


func _run() -> void:
	for hz in [60, 90, 120]:
		for way in ["a hurt attempt retried", "hurt play", "healthy play"]:
			await _quit_to_title(hz, way)
	quit(t.verdict())


func _quit_to_title(hz: int, way: String) -> void:
	var label := "%d Hz, quitting to the title from %s" % [hz, way]
	var block: int = Harmony.RATE / hz
	var game := _boot()
	var audio = game.presentation.audio
	var engine = audio.engine
	var phrase: int = engine.step_len * Harmony.STEPS_PER_BAR * Harmony.PHRASE_BARS
	game.run.mass = 600.0
	_play(audio, phrase * 2, block)
	if way != "healthy play":
		game.run.mass = 20.0
	if way == "a hurt attempt retried":
		game.flow.enter_stage(2, Vector3.ZERO, false)
		game.player.set_frozen(true)
		audio.advance_music(0)
		game.events.player_died.emit()
		audio.advance_music(0)
		_play(audio, phrase, block)
		game.flow.retry_stage()
		game.player.set_frozen(true)
		audio.advance_music(0)
	else:
		_play(audio, phrase, block)
	_play(audio, engine.beat_len() / 3, block)
	game.flow.show_title()
	audio.advance_music(0)
	var opens_at: int = audio.ace.sound_from()
	t.check("%s: the title's band is due" % label, audio.ace.mode == "menu" and opens_at >= engine.clock, "band %s, sounds from %d, music at %d" % [audio.ace.mode, opens_at, engine.clock])
	t.check("%s: the title's band opens with its lead" % label, audio.ace.parameter_gain("other") >= OPEN,
		"lead %.2f, the band reads %s" % [audio.ace.parameter_gain("other"), audio.ace.parameters])
	while engine.clock < opens_at + Ace.STOP_RAMP / 2:
		audio.advance_music(block)
	var lead := _stem_gain(audio, "other")
	var drums := _stem_gain(audio, "drums")
	t.check("%s: the lead fades in with the drums" % label, drums > 0.0 and absf(lead - drums) <= TOGETHER,
		"%.1f ms in, lead %.3f, drums %.3f" % [(engine.clock - opens_at) * 1000.0 / Harmony.RATE, lead, drums])
	game.queue_free()
	await process_frame


func _stem_gain(audio, stem: String) -> float:
	for v in audio.ace.voices:
		if v.stem == stem:
			return v.gain
	return -1.0


func _boot() -> Game:
	var game := Game.new()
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
	return game


func _play(audio, frames: int, block: int) -> void:
	var until: int = audio.engine.clock + frames
	while audio.engine.clock < until:
		audio.advance_music(mini(block, until - audio.engine.clock))
