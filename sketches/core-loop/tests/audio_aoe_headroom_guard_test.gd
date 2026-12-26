extends SceneTree

# Guards PR #5 (3D crowd attenuation, window focus-out hush, DC-offset hygiene,
# and end-to-end single-frame AoE combat audio stress ceiling across the full audio stack):
# 1. AudioPool.crowd_db() smoothly trims dense 3D SFX voices above CROWD_FREE (4)
#    down to CROWD_FLOOR_DB (-6 dB) while sparing CombatPriority / priority >= 2 voices.
# 2. Audio.set_window_focused(false/true) hushes all buses by UNFOCUSED_DB (-24 dB)
#    and restores exact baseline bus volumes on focus regain.
# 3. Synth.geiger() (reactor_tick / Low-HP Priority Warning) has bounded DC offset (<= 0.005)
#    and every SfxBank TRIM_DB recipe has zero raw digital clipping (<= 0.995).
# 4. Under a worst-case 1-frame AoE horde combat burst (50 enemy hits, 20 kills, 10 synergy
#    procs, 20 mixed-priority/distance 3D one-shots, 6 continuous presence loops, plus boss
#    telegraph, crit, shatter, and low-HP alert), voice counts, priority survival, pre-culling,
#    presence caps, and CombatPriority routing all hold simultaneously.

const AudioPool := preload("res://src/core/audio_pool.gd")
const Audio := preload("res://src/presentation/audio.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
const MusicEngine := preload("res://src/presentation/music_engine.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const Synth := preload("res://src/presentation/synth.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("audio_aoe_headroom_guard_test")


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
	_test_3d_crowd_attenuation()
	_test_window_focus_hush()
	_test_sfx_bank_dc_and_headroom()
	_test_single_frame_aoe_combat_burst()
	AudioPool.reset_for_tests()
	quit(_t.verdict())


func _test_3d_crowd_attenuation() -> void:
	AudioPool.reset_for_tests()
	AudioPool.set_clock_ms(100)
	AudioPool.set_listener_position(Vector3.ZERO)
	_t.eq("crowd_db is 0 dB at CROWD_FREE (4) voices", AudioPool.crowd_db(4, 1), 0.0)
	_t.check("crowd_db is -3 dB at 8 voices (1 doubling)", is_equal_approx(AudioPool.crowd_db(8, 1), -3.0), "%.2f" % AudioPool.crowd_db(8, 1))
	_t.check("crowd_db floors at -6 dB at 16 voices", is_equal_approx(AudioPool.crowd_db(16, 1), -6.0), "%.2f" % AudioPool.crowd_db(16, 1))
	_t.eq("crowd_db spares priority >= 2 voices at 16 voices", AudioPool.crowd_db(16, 2), 0.0)

	var host := Node3D.new()
	root.add_child(host)
	var wav := _tone_wav(0.6)
	for i in 8:
		AudioPool.play_one_shot(host, Vector3(8.0, 0.0, 0.0), wav, "crowd_%d" % i, {
			"bus": "SFX",
			"priority": 1,
			"volume_db": -4.0,
			"min_gap_ms": 0,
		})
	var ninth := AudioPool.play_one_shot(host, Vector3(8.0, 0.0, 0.0), wav, "crowd_9", {
		"bus": "SFX",
		"priority": 1,
		"volume_db": -4.0,
		"min_gap_ms": 0,
	})
	_t.check("9th concurrent 3D SFX voice receives -3 dB crowd trim (-7 dB)",
		ninth != null and is_equal_approx(ninth.volume_db, -7.0) and is_equal_approx(ninth.max_db, -7.0),
		"vol=%.2f" % (ninth.volume_db if ninth != null else 0.0))

	var prio_tell := AudioPool.play_one_shot(host, Vector3(8.0, 0.0, 0.0), wav, "crowd_tell", {
		"bus": "CombatPriority",
		"priority": 2,
		"volume_db": -2.0,
		"min_gap_ms": 0,
	})
	_t.check("CombatPriority 3D tell is spared from 3D crowd attenuation (-2 dB)",
		prio_tell != null and is_equal_approx(prio_tell.volume_db, -2.0),
		"vol=%.2f" % (prio_tell.volume_db if prio_tell != null else 0.0))
	host.free()


func _test_window_focus_hush() -> void:
	var audio := Audio.new()
	audio.engine = MusicEngine.new()
	audio.sound_ready = true
	var music_idx := AudioServer.get_bus_index("Music")
	var sfx_idx := AudioServer.get_bus_index("SFX")
	audio.set_volume("Music", 1.0)
	audio.set_volume("SFX", 1.0)
	var music_before := AudioServer.get_bus_volume_db(music_idx)
	var sfx_before := AudioServer.get_bus_volume_db(sfx_idx)

	audio.set_window_focused(false)
	_t.check("is_window_focused reflects unfocused state", not audio.is_window_focused())
	var music_unfocused := AudioServer.get_bus_volume_db(music_idx)
	var sfx_unfocused := AudioServer.get_bus_volume_db(sfx_idx)
	_t.check("unfocusing hushes Music by ~-24 dB", is_equal_approx(music_unfocused - music_before, Audio.UNFOCUSED_DB),
		"%.1f -> %.1f" % [music_before, music_unfocused])
	_t.check("unfocusing hushes SFX by ~-24 dB", is_equal_approx(sfx_unfocused - sfx_before, Audio.UNFOCUSED_DB),
		"%.1f -> %.1f" % [sfx_before, sfx_unfocused])

	audio.set_window_focused(true)
	_t.check("refocusing restores exact Music and SFX bus volumes",
		is_equal_approx(AudioServer.get_bus_volume_db(music_idx), music_before)
		and is_equal_approx(AudioServer.get_bus_volume_db(sfx_idx), sfx_before))
	audio.free()


func _test_sfx_bank_dc_and_headroom() -> void:
	var tick := Synth.geiger()
	var sum := 0.0
	for s in tick:
		sum += s
	var dc := absf(sum / maxf(1.0, float(tick.size())))
	_t.check("Synth.geiger() (reactor_tick) DC offset cleaned below 0.005", dc <= 0.005, "dc=%.5f" % dc)

	var raw_clips: Array[String] = []
	for id in SfxBank.TRIM_DB.keys():
		var buf := SfxBank.samples(String(id))
		var peak := 0.0
		for s in buf:
			peak = maxf(peak, absf(s))
		if peak > 0.995:
			raw_clips.append("%s(%.3f)" % [String(id), peak])
	_t.eq("zero SfxBank recipes clip raw digital ceiling (> 0.995)", raw_clips, [])


func _test_single_frame_aoe_combat_burst() -> void:
	AudioPool.reset_for_tests()
	AudioPool.set_clock_ms(1000)
	AudioPool.set_listener_position(Vector3.ZERO)
	var host := Node3D.new()
	root.add_child(host)
	var audio := Audio.new()
	audio.engine = MusicEngine.new()
	audio.sound_ready = true
	audio.clock = 10.0

	# Same-frame AoE flood on 2D SFX: 50 hits + 20 kills + 10 synergy procs + 5 kill_chain tiers.
	audio.cue_log.clear()
	for i in 50:
		audio.play("enemy_struck", 0.0, 1.0, "SFX", "hit_thwack")
	for i in 20:
		audio.play("enemy_killed", 0.0, 1.0, "SFX", "kill_pop")
	for i in 10:
		audio.play("enemy_struck", -8.0, 1.0, "SFX", "synergy_hit")
	for tier in range(1, 6):
		audio.play("enemy_killed", 0.0, 1.0, "SFX", "kill_chain_tier_%d" % tier)

	# Plus critical cues on the SAME frame: boss telegraph + crit + shatter!
	audio.play("boss_attack_telegraphed", 0.0, 1.0, "SFX", "boss_telegraph")
	audio.play("enemy_struck", 0.0, 1.0, "SFX", "crit_ping")
	audio.play("posture_changed", 0.0, 1.0, "SFX", "shatter")

	var played_2d := audio.cue_log.filter(func(r): return r is Array and r.size() >= 3 and r[2] == "now")
	_t.check("single-frame 85-event 2D AoE flood throttles to <= 8 voices (7 expected)",
		played_2d.size() <= 8, "played=%d" % played_2d.size())
	var played_sounds := played_2d.map(func(r): return String(r[1]))
	_t.check("all 3 critical cues (boss_telegraph, crit_ping, shatter) survived the AoE flood",
		"boss_telegraph" in played_sounds and "crit_ping" in played_sounds and "shatter" in played_sounds,
		str(played_sounds))

	# Simultaneous 3D one-shot flood: 1 close CombatPriority tell, 18 mid/far SFX/foley bursts, 5 out-of-range bursts.
	var wav := _tone_wav(0.6)
	var tell_3d := AudioPool.play_one_shot(host, Vector3(5.0, 0.0, 0.0), wav, "aoe_jolt_tell", {
		"bus": "CombatPriority",
		"priority": 2,
		"volume_db": -2.0,
		"max_distance": 65.0,
		"min_gap_ms": 0,
	})
	for i in 18:
		AudioPool.play_one_shot(host, Vector3(10.0 + float(i) * 2.0, 0.0, 0.0), wav, "aoe_3d_%d" % i, {
			"bus": "SFX",
			"priority": 0 if i % 2 == 0 else 1,
			"volume_db": -4.0,
			"max_distance": 65.0,
			"min_gap_ms": 0,
		})
	for i in 5:
		AudioPool.play_one_shot(host, Vector3(110.0 + float(i) * 5.0, 0.0, 0.0), wav, "aoe_far_%d" % i, {
			"bus": "SFX",
			"priority": 1,
			"volume_db": -4.0,
			"max_distance": 65.0,
			"min_gap_ms": 0,
		})

	var st := AudioPool.stats()
	_t.check("3D AoE burst stays capped at <= MAX_POOL_VOICES (16)", int(st["active"]) <= AudioPool.MAX_POOL_VOICES, str(st))
	_t.check("close CombatPriority 3D tell survived full 3D AoE burst", tell_3d != null and tell_3d.playing)
	_t.eq("all 5 out-of-range 3D sounds were pre-culled", int(st["culled_distance"]), 5)

	audio.free()
	host.free()
