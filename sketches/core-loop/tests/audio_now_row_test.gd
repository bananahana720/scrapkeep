extends SceneTree

const Audio := preload("res://src/presentation/audio.gd")
const MusicEngine := preload("res://src/presentation/music_engine.gd")
const T := preload("res://tests/support/t.gd")


func _initialize() -> void:
	var t := T.new("audio_now_row_test")

	# 1. Dummy / headless caller (playback == null) still logs "now" and returns true.
	var dummy := Audio.new()
	dummy.engine = MusicEngine.new()
	dummy.sound_ready = true
	var dummy_ok := dummy.play("guard_critical")
	t.check("playback == null: play() returns true", dummy_ok)
	t.eq("playback == null: _live_sfx increments", dummy._live_sfx, 1)
	var dummy_cues := dummy.cues_since(0)
	t.check("playback == null: logs now row", dummy_cues.size() == 1 and String(dummy_cues[0][2]) == "now", str(dummy_cues))
	var hum_c0 := dummy.cue_log_total
	dummy._start_hum()
	var hum_cues := dummy.cues_since(hum_c0)
	t.check("playback == null: _start_hum sets hum_on and logs now",
		dummy.hum_on and hum_cues.size() == 1 and String(hum_cues[0][2]) == "now", str(hum_cues))
	dummy.free()

	# 2. Live polyphonic playback full (play_stream returns INVALID_ID): logs "skip", not "now",
	# returns false, and leaves _live_sfx / _focus_until / hum_on untouched.
	var poly := AudioStreamPolyphonic.new()
	poly.polyphony = 1
	var pb := poly.instantiate_playback() as AudioStreamPlaybackPolyphonic
	var occupied := AudioStreamWAV.new()
	var first_id := pb.play_stream(occupied)
	t.check("test fixture: polyphony=1 slot occupied", first_id != AudioStreamPlaybackPolyphonic.INVALID_ID)

	var audio := Audio.new()
	audio.engine = MusicEngine.new()
	audio.sound_ready = true
	audio._sfx = pb
	audio.clock = 10.0
	var focus_before := audio._focus_until
	var room_before := audio._room_for
	var frame_before := audio.last_play_frame
	var c0 := audio.cue_log_total
	var dropped_ok := audio.play("guard_critical")
	var dropped_cues := audio.cues_since(c0)
	t.check("INVALID_ID: play() returns false", not dropped_ok)
	t.eq("INVALID_ID: _live_sfx does not increment", audio._live_sfx, 0)
	t.eq("INVALID_ID: _focus_until untouched", audio._focus_until, focus_before)
	t.eq("INVALID_ID: _room_for untouched", audio._room_for, room_before)
	t.eq("INVALID_ID: last_play_frame untouched", audio.last_play_frame, frame_before)
	t.check("INVALID_ID: logs skip row and never now",
		dropped_cues.size() == 1 and String(dropped_cues[0][2]) == "skip", str(dropped_cues))

	# Telegraph / danger sound also must not bump _focus_until when dropped.
	var tel_c0 := audio.cue_log_total
	var tel_ok := audio.play("warden_telegraph", 0.0, 1.0, "SFX", "guard_creak")
	var tel_cues := audio.cues_since(tel_c0)
	t.check("INVALID_ID telegraph: play() returns false", not tel_ok)
	t.eq("INVALID_ID telegraph: _focus_until untouched", audio._focus_until, focus_before)
	t.check("INVALID_ID telegraph: logs skip row",
		tel_cues.size() == 1 and String(tel_cues[0][2]) == "skip", str(tel_cues))

	# _start_hum when _sfx returns INVALID_ID must log skip and keep hum_on false.
	var h0 := audio.cue_log_total
	audio._start_hum()
	var h_cues := audio.cues_since(h0)
	t.check("INVALID_ID _start_hum: keeps hum_on false", not audio.hum_on)
	t.check("INVALID_ID _start_hum: logs skip row and never now",
		h_cues.size() == 1 and String(h_cues[0][1]) == "line_hum" and String(h_cues[0][2]) == "skip", str(h_cues))

	audio.free()
	quit(t.verdict())
