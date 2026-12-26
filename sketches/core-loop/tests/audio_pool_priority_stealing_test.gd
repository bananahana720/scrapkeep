extends SceneTree

# Guards PR #4 (priority & distance-aware 3D voice stealing, distance pre-culling,
# CacheChime/FindTell continuous presence caps, WorldFxSound listener alignment,
# and slow-motion pitch consistency on pooled 3D voices):
# 1. Attenuated 3D one-shots beyond max_distance from the listener are pre-culled
#    before touching or evicting any active pool slot.
# 2. When all MAX_POOL_VOICES (16) slots are busy:
#    - High-priority (CombatPriority / priority 2) tells evict the lowest-priority,
#      farthest-from-listener voice first (not blind oldest close combat sound).
#    - Low-priority (priority 0) foley NEVER evicts priority 1/2 voices.
#    - A strictly farther same-priority voice NEVER evicts a closer voice.
# 3. Continuous CacheChime and FindTell loops registered via AudioPool.register_presence
#    are capped to the nearest 2 voices.
# 4. WorldFxSound.tend() measures distance from the active AudioListener3D before Camera3D.
# 5. Audio.slowed(true/false) scales active pooled 3D voice pitch cleanly and restores 1.0x.

const AudioPool := preload("res://src/core/audio_pool.gd")
const Audio := preload("res://src/presentation/audio.gd")
const MusicEngine := preload("res://src/presentation/music_engine.gd")
const WorldFxSound := preload("res://src/presentation/world_fx/world_fx_sound.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("audio_pool_priority_stealing_test")


static func _tone_wav(seconds := 0.8) -> AudioStreamWAV:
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
	_test_distance_pre_culling()
	_test_priority_and_distance_stealing()
	_test_cache_and_find_presence_caps()
	_test_world_fx_uses_audio_listener()
	_test_slow_motion_scales_pooled_pitch()
	AudioPool.reset_for_tests()
	quit(_t.verdict())


func _test_distance_pre_culling() -> void:
	AudioPool.reset_for_tests()
	AudioPool.set_clock_ms(100)
	AudioPool.set_listener_position(Vector3.ZERO)
	var host := Node3D.new()
	root.add_child(host)
	var wav := _tone_wav(0.5)

	var far := AudioPool.play_one_shot(host, Vector3(95.0, 0.0, 0.0), wav, "far_hit", {
		"volume_db": -4.0,
		"max_distance": 60.0,
		"min_gap_ms": 0,
	})
	_t.check("out-of-range 3D one-shot (95 m >= 60 m) is pre-culled", far == null)
	_t.eq("distance pre-cull increments culled_distance stat", int(AudioPool.stats()["culled_distance"]), 1)
	_t.eq("pre-culled one-shot allocates zero pool slots", AudioPool.pool_size(), 0)

	var near := AudioPool.play_one_shot(host, Vector3(12.0, 0.0, 0.0), wav, "near_hit", {
		"volume_db": -4.0,
		"max_distance": 60.0,
		"min_gap_ms": 0,
	})
	_t.check("in-range 3D one-shot (12 m < 60 m) plays normally", near != null and near.playing)
	host.free()


func _test_priority_and_distance_stealing() -> void:
	AudioPool.reset_for_tests()
	AudioPool.set_clock_ms(100)
	AudioPool.set_listener_position(Vector3.ZERO)
	var host := Node3D.new()
	root.add_child(host)
	var wav := _tone_wav(0.8)

	# Fill all 16 slots: slot 0 is a close (4 m) CombatPriority (priority 2) tell,
	# slots 1..14 are mid (15 m) priority 1 hits, slot 15 is a far (48 m) priority 0 foley splash.
	var close_tell := AudioPool.play_one_shot(host, Vector3(4.0, 0.0, 0.0), wav, "tell_close", {
		"bus": "CombatPriority",
		"priority": 2,
		"volume_db": -2.0,
		"max_distance": 65.0,
		"min_gap_ms": 0,
	})
	AudioPool.advance_clock_ms(5)
	for i in range(1, AudioPool.MAX_POOL_VOICES - 1):
		AudioPool.play_one_shot(host, Vector3(15.0, 0.0, 0.0), wav, "hit_%d" % i, {
			"bus": "SFX",
			"priority": 1,
			"volume_db": -4.0,
			"max_distance": 65.0,
			"min_gap_ms": 0,
		})
		AudioPool.advance_clock_ms(5)
	var far_foley := AudioPool.play_one_shot(host, Vector3(48.0, 0.0, 0.0), wav, "foley_far", {
		"bus": "SFX",
		"priority": 0,
		"volume_db": -6.0,
		"max_distance": 65.0,
		"min_gap_ms": 0,
	})
	_t.eq("pool filled to MAX_POOL_VOICES", AudioPool.active_count(), AudioPool.MAX_POOL_VOICES)
	_t.check("close CombatPriority tell is playing", close_tell != null and close_tell.playing)
	_t.check("far foley splash is playing before pressure", far_foley != null and far_foley.playing)

	# Now a new close combat hit (priority 1, 6 m) arrives: it MUST steal far_foley (priority 0, 48 m),
	# NOT close_tell (oldest slot, priority 2, 4 m)!
	AudioPool.advance_clock_ms(5)
	var new_hit := AudioPool.play_one_shot(host, Vector3(6.0, 0.0, 0.0), wav, "hit_urgent", {
		"bus": "SFX",
		"priority": 1,
		"volume_db": -3.0,
		"max_distance": 65.0,
		"min_gap_ms": 0,
	})
	_t.check("incoming priority 1 combat hit plays", new_hit != null and new_hit.playing)
	_t.check("close CombatPriority tell survived (oldest-slot FIFO was not blindly stolen)",
		close_tell.playing and AudioPool.active_count("tell_close") == 1)
	_t.eq("far low-priority foley was the evicted victim", AudioPool.active_count("foley_far"), 0)

	# Now all 16 slots are priority >= 1 (distances <= 15 m). A priority 0 foley splash MUST be rejected!
	AudioPool.advance_clock_ms(5)
	var low_foley := AudioPool.play_one_shot(host, Vector3(2.0, 0.0, 0.0), wav, "foley_rejected", {
		"bus": "SFX",
		"priority": 0,
		"volume_db": -4.0,
		"max_distance": 65.0,
		"min_gap_ms": 0,
	})
	_t.check("priority 0 foley cannot evict priority 1/2 combat voices", low_foley == null)
	_t.check("rejected_priority stat recorded", int(AudioPool.stats()["rejected_priority"]) >= 1)

	# A strictly farther priority 1 sound (50 m) cannot evict closer (<= 15 m) priority 1 voices!
	AudioPool.advance_clock_ms(5)
	var far_hit := AudioPool.play_one_shot(host, Vector3(50.0, 0.0, 0.0), wav, "hit_too_far", {
		"bus": "SFX",
		"priority": 1,
		"volume_db": -4.0,
		"max_distance": 65.0,
		"min_gap_ms": 0,
	})
	_t.check("farther equal-priority sound (50 m) cannot evict closer (<= 15 m) voices", far_hit == null)
	_t.eq("active pool count stays bounded at MAX_POOL_VOICES", AudioPool.active_count(), AudioPool.MAX_POOL_VOICES)

	host.free()


func _test_cache_and_find_presence_caps() -> void:
	AudioPool.reset_for_tests()
	var host := Node3D.new()
	root.add_child(host)
	var wav := _tone_wav(0.5)
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	var caches: Array[AudioStreamPlayer3D] = []
	for d in [45.0, 8.0, 30.0, 4.0, 60.0]:
		var p := AudioStreamPlayer3D.new()
		AudioPool.configure_spatial_player(p, wav, "SFX", -12.0, 10.0, 70.0)
		host.add_child(p)
		p.global_position = Vector3(d, 0.0, 0.0)
		p.play()
		AudioPool.register_presence("cache_chime", p)
		caches.append(p)
	var live := AudioPool.tend_presence("cache_chime", Vector3.ZERO, AudioPool.PRESENCE_CAP)
	_t.eq("cache_chime presence capped to nearest 2 of 5", live, 2)
	_t.check("nearest 2 caches (4 m, 8 m) play while distant 3 stop",
		caches[3].playing and caches[1].playing and not caches[0].playing and not caches[2].playing and not caches[4].playing)
	host.free()


func _test_world_fx_uses_audio_listener() -> void:
	AudioPool.reset_for_tests()
	var host := Node3D.new()
	root.add_child(host)
	var cam := Camera3D.new()
	host.add_child(cam)
	cam.global_position = Vector3(0.0, 0.0, 40.0)
	cam.make_current()
	var listener := AudioListener3D.new()
	host.add_child(listener)
	listener.global_position = Vector3(0.0, 0.0, 0.0)
	listener.make_current()

	var p := AudioStreamPlayer3D.new()
	AudioPool.configure_spatial_player(p, _tone_wav(0.3), "SFX", -6.0, 8.0, 0.0, AudioStreamPlayer3D.ATTENUATION_DISABLED)
	p.set_meta("reach_m", 48.0)
	host.add_child(p)
	p.global_position = Vector3(0.0, 0.0, 4.0)

	var vol := WorldFxSound.tend(p, -6.0)
	_t.check("WorldFxSound.tend measures from active AudioListener3D (4 m -> -6 dB), not distant Camera3D (36 m)",
		is_equal_approx(vol, -6.0), "vol=%.2f dB" % vol)
	listener.clear_current()
	host.free()


func _test_slow_motion_scales_pooled_pitch() -> void:
	AudioPool.reset_for_tests()
	AudioPool.set_clock_ms(100)
	var host := Node3D.new()
	root.add_child(host)
	var audio := Audio.new()
	audio.engine = MusicEngine.new()
	audio.sound_ready = true

	var p := AudioPool.play_one_shot(host, Vector3.ZERO, _tone_wav(0.6), "slow_probe", {
		"volume_db": -4.0,
		"pitch_scale": 1.0,
		"min_gap_ms": 0,
	})
	_t.check("pooled voice starts at 1.0x pitch", p != null and is_equal_approx(p.pitch_scale, 1.0))
	audio.slowed(true)
	_t.check("Audio.slowed(true) drops active pooled 3D voice pitch to ~0.68x",
		is_equal_approx(p.pitch_scale, 0.68), "pitch=%.3f" % p.pitch_scale)
	audio.slowed(false)
	_t.check("Audio.slowed(false) restores active pooled 3D voice pitch to 1.0x",
		is_equal_approx(p.pitch_scale, 1.0), "pitch=%.3f" % p.pitch_scale)

	audio.free()
	host.free()
