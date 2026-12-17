# A second ultimate keeps the band off for both. Started while the first is still in flight, or while
# the first's landing drop plays and the band waits for it to end, it holds the stage's band off until
# it has landed and its drop has played; then the band comes back into the fight on the engine's bar
# lines. Boots, pumping and the fight's checks live in warden_ultimate_cut_short_test.gd.
extends "res://tests/warden_ultimate_cut_short_test.gd"


# Each case boots a game per rate, so the second ultimate during the drop runs as its own slice,
# warden_ultimate_second_drop_test.gd.
func _cases() -> Array:
	return [_second_in_flight]


func _suite() -> String:
	return "warden_ultimate_second_test"


func _second_in_flight(hz: int) -> void:
	var label := "%d Hz, a second ultimate started while the first is in flight" % hz
	var game := _boot()
	var audio = game.presentation.audio
	var frame := int(44100.0 / hz)
	_pump(audio, frame, 3.3)
	game.events.ultimate_started.emit("test_ultimate", "", Vector3.ZERO, Vector3.ZERO, 2.5)
	_pump(audio, frame, 0.3)
	game.events.warden_engaged.emit(1)
	_pump(audio, frame, 1.0)
	game.events.ultimate_started.emit("test_ultimate_2", "", Vector3.ZERO, Vector3.ZERO, 2.0)
	_pump(audio, frame, 1.5)
	t.check("%s: the band stays off while the second is in flight" % label, not audio.ace_playing(), "band %s" % audio.ace_playing())
	game.events.ultimate_landed.emit("test_ultimate_2", Vector3.ZERO, 1, 100.0)
	_pump(audio, frame, 10.0)
	_band_on_the_fight(label, audio)
	game.queue_free()
	await process_frame


func _second_during_drop(hz: int) -> void:
	var label := "%d Hz, a second ultimate started during the first's landing drop" % hz
	var game := _boot()
	var audio = game.presentation.audio
	var engine = audio.engine
	var frame := int(44100.0 / hz)
	_pump(audio, frame, 3.3)
	game.events.ultimate_started.emit("test_ultimate", "", Vector3.ZERO, Vector3.ZERO, 2.5)
	_pump(audio, frame, 0.3)
	game.events.warden_engaged.emit(1)
	_pump(audio, frame, 2.2)
	game.events.ultimate_landed.emit("test_ultimate", Vector3.ZERO, 1, 100.0)
	_pump(audio, frame, 6.0)
	t.check("%s: the first's drop plays and the band waits for it" % label, engine.in_drop() and not audio.ace_playing(),
		"in drop %s, band %s" % [engine.in_drop(), audio.ace_playing()])
	game.events.ultimate_started.emit("test_ultimate_2", "", Vector3.ZERO, Vector3.ZERO, 2.5)
	_pump(audio, frame, 2.5)
	t.check("%s: the band stays off while the second is in flight" % label, not audio.ace_playing(), "band %s" % audio.ace_playing())
	game.events.ultimate_landed.emit("test_ultimate_2", Vector3.ZERO, 1, 100.0)
	_pump(audio, frame, 10.0)
	_band_on_the_fight(label, audio)
	game.queue_free()
	await process_frame
