# When a record gives the music back, what play queued stays: the ultimate's lift and the heft lift
# queued for the next bar, across the radio turned off and across a Warden's engage; and a gameplay
# stinger, across the radio turned off in a boss arena from the title record and from the boss's own
# record. Boots and pumping live in warden_radio_queued_test.gd.
extends "res://tests/warden_radio_queued_test.gd"


func _cases() -> Array:
	return [_lifts_across_the_cancel, _stinger_across_an_arena_release]


func _suite() -> String:
	return "radio_cancel_keeps_play_test"


func _lifts_across_the_cancel(hz: int) -> void:
	var game := _boot()
	var audio = game.presentation.audio
	var engine = audio.engine
	var frame := int(44100.0 / hz)
	_pump(audio, frame, 2.0)
	for how in ["the radio turned off", "the Warden's engage"]:
		var label := "%d Hz, %s" % [hz, how]
		var lift: bool = not engine.ultimate_lift
		var heft: int = engine.heft_lift + 1
		t.check("%s: the record plays" % label, audio.radio_play("roam-1-2", "roam-1-2", false))
		_pump(audio, frame, 0.5)
		engine.set_ultimate_lift(lift)
		engine.set_heft_lift(heft)
		if how == "the Warden's engage":
			game.events.warden_engaged.emit(1)
		else:
			audio.radio_release()
		_pump(audio, frame, 3.0)
		t.check("%s: the lifts play queued still apply" % label, engine.ultimate_lift == lift and engine.heft_lift == heft,
			"ultimate lift %s (want %s), heft lift %d (want %d), radio %s" % [engine.ultimate_lift, lift, engine.heft_lift, heft, audio.radio_hold])
	game.queue_free()
	await process_frame


func _stinger_across_an_arena_release(hz: int) -> void:
	var game := _boot()
	var audio = game.presentation.audio
	var engine = audio.engine
	var frame := int(44100.0 / hz)
	game.flow.enter_stage(2, Vector3.ZERO, false)
	game.player.set_frozen(true)
	audio.advance_music(0)
	game.flow.enter_boss(Vector3.ZERO)
	game.player.set_frozen(true)
	audio.advance_music(0)
	_pump(audio, frame, 2.0)
	var boss: String = engine.track
	for record in ["title", "boss-brindle"]:
		var label := "%d Hz, the %s record turned off in a boss arena" % [hz, record]
		t.check("%s: the record plays" % label, audio.radio_play(record, record, false))
		_pump(audio, frame, 0.5)
		var due: int = engine.schedule_stinger("stage_entered")
		audio.radio_release()
		_pump(audio, frame, 2.0)
		t.check("%s: the stinger still plays" % label, engine.stinger_starts.any(func(s): return s[0] == "stage_entered" and int(s[1]) >= due),
			"due at %d; stingers since: %s" % [due, engine.stinger_starts.filter(func(s): return int(s[1]) >= due)])
		t.check("%s: the boss's music is back" % label, audio.radio_hold == "" and engine.mode == MusicEngine.PLAY and engine.track == boss,
			"radio %s, mode %s, track %s (boss %s)" % [audio.radio_hold, MusicEngine.MODE_NAMES[engine.mode], engine.track, boss])
	game.queue_free()
	await process_frame
