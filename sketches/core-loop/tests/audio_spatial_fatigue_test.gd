extends SceneTree

# Guards PR #3 (anti-fatigue randomization + player-anchored AudioListener3D + spatial curve fixes):
# 1. Unkeyed repetitive combat/movement/destructible/foley/pool cues vary pitch & volume
#    deterministically across repeats and reproduce identically after reset.
# 2. KEYED_SOUNDS, KEST_SOUNDS, kill_pop, and posture-pitched hit_thwack never detune pitch.
# 3. ChaseCamera installs an active AudioListener3D anchored near PlayerBall.shown_position()
#    (not 7.5-12 m behind on the spring arm), inheriting camera yaw.
# 4. _hardware 3D unit_size is tightened (<= 14 m) and play_at() / _warn_threat() roll off
#    smoothly and cull beyond 85 m without hijacking _focus() or _make_room().
# 5. MenuSounds.tactile_pitch() varies menu_move / menu_confirm / menu_back pitch.

const AudioPool := preload("res://src/core/audio_pool.gd")
const Audio := preload("res://src/presentation/audio.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const MenuSounds := preload("res://src/presentation/menu_sounds.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
const MusicEngine := preload("res://src/presentation/music_engine.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("audio_spatial_fatigue_test")


class FakeBall extends Node3D:
	var shown := Vector3.ZERO

	func shown_position() -> Vector3:
		return shown


class FakeCtx extends RefCounted:
	var player: FakeBall = FakeBall.new()


class FakeThreat extends Node3D:
	var where := Vector3.ZERO
	var t_kind := "threat_projectile"

	func threat_kind() -> String:
		return t_kind

	func threat_at() -> Vector3:
		return where


static func _tone_wav(seconds := 0.15) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 22050
	wav.stereo = false
	var samples := int(seconds * float(wav.mix_rate))
	var bytes := PackedByteArray()
	bytes.resize(samples * 2)
	for i in samples:
		bytes.encode_s16(i * 2, int(round(sin(TAU * 440.0 * float(i) / float(wav.mix_rate)) * 8000.0)))
	wav.data = bytes
	return wav


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	AudioPool.reset_for_tests()
	_test_deterministic_combat_jitter_and_pitch_locks()
	_test_pool_jitter_determinism()
	_test_player_anchored_audio_listener()
	await _test_spatial_rolloff_and_distant_culling()
	_test_menu_tactile_pitch()
	AudioPool.reset_for_tests()
	quit(_t.verdict())


func _test_deterministic_combat_jitter_and_pitch_locks() -> void:
	var audio := Audio.new()
	audio.engine = MusicEngine.new()
	audio.sound_ready = true
	audio.clock = 1.0

	# 1. Repeated unkeyed hit_thwack produces distinct pitch & gain variations (anti machine-gun).
	var run1_pitches: Array[float] = []
	var run1_dbs: Array[float] = []
	for i in 5:
		audio.clear_sound_gap()
		audio.play("enemy_struck", 0.0, 1.0, "SFX", "hit_thwack")
		var v := audio.last_played_variation()
		run1_pitches.append(snappedf(float(v["pitch_scale"]), 0.0001))
		run1_dbs.append(snappedf(float(v["jitter_db"]), 0.0001))
	var distinct_p := {}
	var distinct_db := {}
	for p in run1_pitches:
		distinct_p[p] = true
	for d in run1_dbs:
		distinct_db[d] = true
	_t.check("hit_thwack varies pitch across repeats (no machine-gun lock)", distinct_p.size() >= 3, str(run1_pitches))
	_t.check("hit_thwack varies volume across repeats", distinct_db.size() >= 3, str(run1_dbs))

	# 2. Determinism check: resetting jitter RNG yields identical sequence for --shuffle runs.
	audio.reset_jitter_for_tests()
	var run2_pitches: Array[float] = []
	for i in 5:
		audio.clear_sound_gap()
		audio.play("enemy_struck", 0.0, 1.0, "SFX", "hit_thwack")
		run2_pitches.append(snappedf(float(audio.last_played_variation()["pitch_scale"]), 0.0001))
	_t.eq("reset_jitter_for_tests reproduces identical pitch sequence", run2_pitches, run1_pitches)

	# 3. Pitch-lock invariants: KEYED_SOUNDS, KEST_SOUNDS, kill_pop, and posture-pitched hit_thwack NEVER detune.
	for id in ["kill_pop", "shell_spring", "core_slam", "scrap_tick", "panel_note", "bat_return_clang"]:
		audio.clear_sound_gap()
		audio.play("enemy_killed", 0.0, 1.0, "SFX", id)
		var v := audio.last_played_variation()
		_t.check("%s keeps jitter_mult == 1.0 (no pitch detune)" % id,
			is_equal_approx(float(v["jitter_mult"]), 1.0), "mult=%.5f" % float(v["jitter_mult"]))
	# Posture-pitched hit_thwack (non-1.0, non-1.15) keeps exact harmonic tuning.
	audio.clear_sound_gap()
	audio.play("enemy_struck", 0.0, 1.2599, "SFX", "hit_thwack")
	_t.check("posture-pitched hit_thwack keeps jitter_mult == 1.0",
		is_equal_approx(float(audio.last_played_variation()["jitter_mult"]), 1.0))

	# 4. Every KEYED_SOUNDS & KEST_SOUNDS entry in MixRows.JITTER has 0.0 cents configured.
	var bad_keyed: Array[String] = []
	for id in MixRows.JITTER:
		if (id in SfxBank.KEYED_SOUNDS or id in SfxBank.KEST_SOUNDS or id == "kill_pop") and float(MixRows.JITTER[id][0]) != 0.0:
			bad_keyed.append(id)
	_t.eq("MixRows.JITTER never assigns non-zero cents to keyed/pitch-locked sounds", bad_keyed, [])

	audio.free()


func _test_pool_jitter_determinism() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var wav := _tone_wav(0.1)
	var seq1: Array[float] = []
	AudioPool.reset_for_tests()
	AudioPool.set_clock_ms(100)
	for i in 4:
		var p := AudioPool.play_one_shot(host, Vector3.ZERO, wav, "foley_jitter", {
			"volume_db": -4.0,
			"jitter_cents": 50.0,
			"jitter_db": 1.2,
			"min_gap_ms": 10,
		})
		seq1.append(snappedf(p.pitch_scale, 0.0001) if p != null else -1.0)
		AudioPool.advance_clock_ms(20)
	var unique := {}
	for v in seq1:
		unique[v] = true
	_t.check("AudioPool jitter varies pooled 3D one-shot pitch", unique.size() >= 3, str(seq1))

	var seq2: Array[float] = []
	AudioPool.reset_for_tests()
	AudioPool.set_clock_ms(100)
	for i in 4:
		var p := AudioPool.play_one_shot(host, Vector3.ZERO, wav, "foley_jitter", {
			"volume_db": -4.0,
			"jitter_cents": 50.0,
			"jitter_db": 1.2,
			"min_gap_ms": 10,
		})
		seq2.append(snappedf(p.pitch_scale, 0.0001) if p != null else -1.0)
		AudioPool.advance_clock_ms(20)
	_t.eq("AudioPool.reset_for_tests reproduces identical jitter sequence", seq2, seq1)
	host.free()


func _test_player_anchored_audio_listener() -> void:
	var ball := FakeBall.new()
	ball.shown = Vector3(15.0, 2.0, -20.0)
	root.add_child(ball)
	var rig := ChaseCamera.new()
	root.add_child(rig)
	rig.setup(ball, Tuning.new())
	_t.check("ChaseCamera creates AudioListener3D", rig.audio_listener != null and rig.audio_listener is AudioListener3D)
	_t.check("BallAudioListener is current active listener", rig.audio_listener != null and rig.audio_listener.is_current())
	var dist_to_ball := rig.audio_listener.global_position.distance_to(ball.shown_position())
	_t.check("AudioListener3D sits near PlayerBall (<= 2.5 m), not 7.5-12 m behind on spring arm",
		dist_to_ball <= 2.5, "dist=%.2f m" % dist_to_ball)
	_t.check("AudioListener3D is child of ChaseCamera pivot (inherits yaw, skips spring-arm pumping)",
		rig.audio_listener.get_parent() == rig)
	rig.free()
	ball.free()


func _test_spatial_rolloff_and_distant_culling() -> void:
	var audio := Audio.new()
	audio.engine = MusicEngine.new()
	var ctx := FakeCtx.new()
	ctx.player.shown = Vector3.ZERO
	audio.ctx = ctx
	audio.sound_ready = true
	audio.clock = 4.0

	_t.check("HARDWARE_UNIT_SIZE tightened to <= 14 m", Audio.HARDWARE_UNIT_SIZE <= 14.0, "%.1f m" % Audio.HARDWARE_UNIT_SIZE)

	# spatial_distance_db rolls off smoothly beyond 45 m and culls at >= 85 m.
	var d_near := audio.spatial_distance_db(Vector3(5.0, 0.0, 0.0))
	var d_45 := audio.spatial_distance_db(Vector3(45.0, 0.0, 0.0))
	var d_65 := audio.spatial_distance_db(Vector3(65.0, 0.0, 0.0))
	var d_far := audio.spatial_distance_db(Vector3(120.0, 0.0, 0.0))
	_t.check("spatial_distance_db rolls off monotonically and culls at 120 m",
		is_equal_approx(d_near, 0.0) and is_equal_approx(d_45, -12.0) and d_65 < d_45 and d_far <= AudioPool.SILENT_DB,
		"5m=%.1f 45m=%.1f 65m=%.1f 120m=%.1f" % [d_near, d_45, d_65, d_far])

	# play_at() culls distant 120 m sound completely instead of playing -12 dB mono.
	var far_ok := audio.play_at("destructible_shatter", Vector3(120.0, 0.0, 0.0), 0.0, 1.0, "SFX", "destructible_wood")
	var near_ok := audio.play_at("destructible_shatter", Vector3(12.0, 0.0, 0.0), 0.0, 1.0, "SFX", "destructible_wood")
	_t.check("play_at() culls 120 m event and admits 12 m event", not far_ok and near_ok)

	# Distant threat beyond THREAT_CULL_M (85 m) must NOT play or hijack room/focus,
	# while a near threat (15 m) plays normally through the tree node_added hook.
	root.add_child(audio)
	audio.set_process(false)
	audio.sound_ready = true
	audio.reset_room_for_tests()
	audio.cue_log.clear()
	var far_threat := FakeThreat.new()
	far_threat.where = Vector3(150.0, 0.0, 0.0)
	far_threat.add_to_group("threat")
	root.add_child(far_threat)
	await process_frame
	var far_rows: Array = audio.cue_log.filter(func(r): return r[0] == "threat_projectile" and r[2] == "now")
	_t.check("distant threat (150 m >= THREAT_CULL_M) is culled and triggers no room duck",
		far_rows.is_empty() and String(audio.room_state()["for"]) == "",
		"rows=%s room=%s" % [str(far_rows), str(audio.room_state())])
	var near_threat := FakeThreat.new()
	near_threat.where = Vector3(15.0, 0.0, 0.0)
	near_threat.add_to_group("threat")
	root.add_child(near_threat)
	await process_frame
	var near_rows: Array = audio.cue_log.filter(func(r): return r[0] == "threat_projectile" and r[2] == "now")
	_t.check("near threat (15 m < THREAT_CULL_M) plays its warning cue", not near_rows.is_empty(), str(audio.cue_log))
	_t.check("THREAT_CULL_M bounds threat warnings to <= 90 m", Audio.THREAT_CULL_M <= 90.0 and Audio.THREAT_CULL_M >= 70.0)
	near_threat.queue_free()
	far_threat.queue_free()
	audio.queue_free()
	await process_frame
	ctx.player.free()


func _test_menu_tactile_pitch() -> void:
	var m := MenuSounds.new()
	var p_confirm := m.tactile_pitch("menu_confirm")
	var p_back := m.tactile_pitch("menu_back")
	_t.check("MenuSounds.tactile_pitch differentiates confirm (>1.0) and back (<1.0)",
		p_confirm > 1.0 and p_back < 1.0, "confirm=%.2f back=%.2f" % [p_confirm, p_back])
