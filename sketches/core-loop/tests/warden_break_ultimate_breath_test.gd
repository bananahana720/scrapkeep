# smoke: solo
extends "res://tests/warden_break_ultimate_flight_test.gd"

# A landing in the held breath before a Warden's break drop leaves the breath and the build alone: the
# drop ends both as it starts. A drop cancelled in that breath, by a record released or by a Warden
# that takes the music from a record, takes the landed ultimate's build with it.

# The held breath this long before the drop, in frames, leaves room to land in it and listen.
const BREATH_FRAMES := 14000
const LISTEN_FRAMES := 9000


func _name() -> String:
	return "warden_break_ultimate_breath_test"


func _cases(hz: int) -> void:
	await _lands_in_the_breath(hz)
	await _drop_cancelled_in_the_breath(hz, true)
	await _drop_cancelled_in_the_breath(hz, false)


# The ultimate lands in the held breath between the break and its drop.
func _lands_in_the_breath(hz: int) -> void:
	var label := "%d Hz, landing in the held breath before the break's drop" % hz
	var game := _boot()
	var audio = game.presentation.audio
	var engine = audio.engine
	var frame := int(44100.0 / hz)
	var stage_step: int = engine.step_len
	_pump(audio, frame, 3.3)
	game.events.ultimate_started.emit("test_ultimate", "", Vector3.ZERO, Vector3.ZERO, 2.5)
	_pump(audio, frame, 0.3)
	game.events.warden_engaged.emit(1)
	_pump(audio, frame, 2.0)
	var before := _peak(audio, frame, LISTEN_FRAMES)
	t.check("%s: the fight sounds before the break" % label, before > 0.1 and not engine.band_muted, "peak %.4f, band muted %s" % [before, engine.band_muted])
	while engine.next_beat() - engine.clock < BREATH_FRAMES:
		audio.advance_music(frame)
	game.events.beacon_unsealed.emit(1)
	audio.advance_music(frame)
	t.check("%s: the break holds its breath with the ultimate's build still open" % label, engine.building() and not engine.in_drop() and engine.track_drop_ahead(),
		"building %s, in a drop %s, a track-changing drop ahead %s" % [engine.building(), engine.in_drop(), engine.track_drop_ahead()])
	game.events.ultimate_landed.emit("test_ultimate", Vector3.ZERO, 1, 100.0)
	audio.advance_music(frame)
	t.check("%s: the build runs on into the drop" % label, engine.building() and not engine.in_drop(), "building %s, in a drop %s" % [engine.building(), engine.in_drop()])
	var peak := _peak(audio, frame, LISTEN_FRAMES)
	t.check("%s: the breath holds until the drop" % label, peak < 0.001 and not engine.in_drop(), "peak %.4f over %d frames, in a drop %s" % [peak, LISTEN_FRAMES, engine.in_drop()])
	_pump(audio, frame, AFTER_BREAK)
	_plays_on(label, engine, stage_step)
	game.queue_free()
	await process_frame


# The ultimate lands in the held breath before a miniboss's kill drop, and the drop is cancelled in
# that breath: a pinned record is released, or a Warden engages and takes the music from the record.
func _drop_cancelled_in_the_breath(hz: int, release: bool) -> void:
	var label := "%d Hz, a kill drop cancelled in its breath by %s" % [hz, "a record released" if release else "a Warden's engage"]
	var game := _boot()
	var audio = game.presentation.audio
	var engine = audio.engine
	var frame := int(44100.0 / hz)
	_pump(audio, frame, 2.0)
	t.check("%s: the miniboss record plays" % label, audio.radio_play("miniboss", "miniboss", release))
	_pump(audio, frame, 1.0)
	game.events.ultimate_started.emit("test_ultimate", "", Vector3.ZERO, Vector3.ZERO, 2.0)
	_pump(audio, frame, 1.0)
	while engine.next_beat() - engine.clock < BREATH_FRAMES:
		audio.advance_music(frame)
	game.events.enemy_killed.emit("miniboss", Vector3.ZERO, 0)
	audio.advance_music(frame)
	game.events.ultimate_landed.emit("test_ultimate", Vector3.ZERO, 1, 100.0)
	audio.advance_music(frame)
	t.check("%s: the landed ultimate's build waits on the kill's drop" % label, engine.building() and not engine.in_drop() and engine.track_drop_ahead(),
		"building %s, in a drop %s, a track-changing drop ahead %s" % [engine.building(), engine.in_drop(), engine.track_drop_ahead()])
	if release:
		audio.radio_release()
	else:
		game.events.warden_engaged.emit(1)
	audio.advance_music(frame)
	t.check("%s: the drop is gone" % label, not engine.track_drop_ahead() and not engine.in_drop(),
		"a track-changing drop ahead %s, in a drop %s" % [engine.track_drop_ahead(), engine.in_drop()])
	t.check("%s: the build went with it" % label, not engine.building(), "building %s, level %.2f" % [engine.building(), engine.build_level()])
	_pump(audio, frame, AFTER_KILL)
	t.check("%s: no build plays on" % label, engine.build_level() < 1.0, "building %s, level %.2f, engine %s/%s" % [engine.building(), engine.build_level(), engine.track, engine.section])
	game.queue_free()
	await process_frame


# The loudest sample the engine renders over the next frames.
func _peak(audio, frame: int, frames: int) -> float:
	var peak := 0.0
	var until: int = audio.engine.clock + frames
	while audio.engine.clock < until:
		audio.advance_music(mini(frame, until - audio.engine.clock))
		for sample: Vector2 in audio.engine.out_music:
			peak = maxf(peak, maxf(absf(sample.x), absf(sample.y)))
	return peak
