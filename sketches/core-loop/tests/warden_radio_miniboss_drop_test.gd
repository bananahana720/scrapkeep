# A miniboss killed while its record plays queues a drop that ends by switching the music back to the
# stage's track. When the Warden engages before that drop ends, the record gives the music back and
# the drop goes with it, still queued or already playing: the fight keeps the Warden's track and tempo
# through to the Warden's break, and the break plays its unseal drop and the beacon's stingers.
# Boots and pumping live in warden_radio_queued_test.gd.
extends "res://tests/warden_radio_queued_test.gd"

const Harmony := preload("res://src/presentation/harmony.gd")
const AudioRows := preload("res://src/presentation/rows.gd")


func _cases() -> Array:
	return [_drop_queued_at_engage, _drop_playing_at_engage]


func _suite() -> String:
	return "warden_radio_miniboss_drop_test"


func _drop_queued_at_engage(hz: int) -> void:
	await _kill_then_engage(hz, 0.0, "%d Hz, the miniboss record's kill drop still queued at the engage" % hz)


func _drop_playing_at_engage(hz: int) -> void:
	await _kill_then_engage(hz, 0.6, "%d Hz, the miniboss record's kill drop playing at the engage" % hz)


func _kill_then_engage(hz: int, before_engage: float, label: String) -> void:
	var game := _boot()
	var audio = game.presentation.audio
	var engine = audio.engine
	var frame := int(44100.0 / hz)
	_pump(audio, frame, 3.0)
	t.check("%s: the record plays" % label, audio.radio_play("miniboss", "miniboss", false))
	_pump(audio, frame, 1.5)
	game.events.enemy_killed.emit("miniboss", Vector3.ZERO, 0)
	if before_engage > 0.0:
		_pump(audio, frame, before_engage)
		t.check("%s: the drop is playing" % label, engine.in_drop(), "track %s" % engine.track)
	game.events.warden_engaged.emit(1)
	var fight_from := -1
	var slip := ""
	var until: int = engine.clock + 44100 * 14
	while engine.clock < until:
		audio.advance_music(mini(frame, until - engine.clock))
		if fight_from < 0 and engine.track == "warden":
			fight_from = engine.clock
		elif fight_from >= 0 and slip == "" and (engine.track != "warden" or engine.step_len != Harmony.BOSS_STEP):
			slip = "%s at step %d from frame %d" % [engine.track, engine.step_len, engine.clock]
	t.check("%s: the fight keeps the Warden's track and tempo" % label, fight_from >= 0 and slip == "",
		"fight from frame %d; %s" % [fight_from, slip if slip != "" else "held"])
	var broke: int = engine.clock
	game.events.beacon_unsealed.emit(1)
	audio.advance_music(0)
	_pump(audio, frame, 2.0)
	var stinger := AudioRows.sound("beacon_unsealed")
	t.check("%s: the Warden's break plays its unseal drop" % label,
		engine.events_log.any(func(e): return e[0] == "drop" and int(e[1]) >= broke and is_equal_approx(float(e[2]), 1.0)),
		"track %s, section %s" % [engine.track, engine.section])
	t.check("%s: the Warden's break plays the beacon's stingers" % label,
		engine.stinger_starts.any(func(s): return s[0] == stinger and int(s[1]) >= broke) and audio.cue_log.any(func(c): return c[0] == "beacon_open"),
		"stingers since the break: %s" % [engine.stinger_starts.filter(func(s): return int(s[1]) >= broke)])
	game.queue_free()
	await process_frame
