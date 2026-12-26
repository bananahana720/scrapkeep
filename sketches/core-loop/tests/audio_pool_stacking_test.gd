extends SceneTree

# Guards PR #1 (AudioPool + anti-stacking):
# 1. AudioPool enforces MAX_POOL_VOICES ceiling, per-sound cooldown throttling, and per-sound
#    concurrent voice caps across 60 / 90 / 120 Hz step clocks.
# 2. Spatial players configured via AudioPool / FoleyAudio / WorldFxSound clamp max_db <= volume_db,
#    enforce finite max_distance (except ATTENUATION_DISABLED), and set max_polyphony == 1.
# 3. Nearest-N presence loop capping (AudioPool.tend_presence) keeps only the closest CAP voices
#    playing with deterministic tie-breaking.
# 4. Audio.play() blocks same-frame phase-locked duplicates across unlisted cues and groups
#    kill_chain_tier_1..5 under one voice cap and cooldown.
# 5. AudioPool.reset_for_tests() restores clean state for --shuffle determinism.

const AudioPool := preload("res://src/core/audio_pool.gd")
const Audio := preload("res://src/presentation/audio.gd")
const FoleyAudio := preload("res://src/presentation/foley_audio.gd")
const JoltAudio := preload("res://src/presentation/jolt_layer_audio.gd")
const WorldSound := preload("res://src/presentation/world_fx/world_fx_sound.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
const MusicEngine := preload("res://src/presentation/music_engine.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("audio_pool_stacking_test")


static func _tone_wav(seconds := 0.25) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 22050
	wav.stereo = false
	var samples := int(seconds * float(wav.mix_rate))
	var bytes := PackedByteArray()
	bytes.resize(samples * 2)
	for i in samples:
		var v := int(round(sin(TAU * 440.0 * float(i) / float(wav.mix_rate)) * 8000.0))
		bytes.encode_s16(i * 2, v)
	wav.data = bytes
	return wav


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	AudioPool.reset_for_tests()
	_test_spatial_configuration_guards()
	_test_pool_throttling_and_caps()
	_test_presence_loop_cap()
	_test_clock_rates()
	_test_same_frame_and_kill_chain_caps()
	_test_reset_for_tests()
	AudioPool.reset_for_tests()
	quit(_t.verdict())


func _test_spatial_configuration_guards() -> void:
	var wav := _tone_wav(0.1)
	var p := AudioStreamPlayer3D.new()
	AudioPool.configure_spatial_player(p, wav, "SFX", -14.0, 12.0, 0.0)
	_t.check("configure_spatial_player clamps max_db to volume_db (no +3 dB spike)",
		is_equal_approx(p.max_db, -14.0), "max_db=%.1f" % p.max_db)
	_t.check("configure_spatial_player forbids infinite max_distance=0 on inverse-distance",
		p.max_distance >= 1.0, "max_distance=%.1f" % p.max_distance)
	_t.eq("configure_spatial_player sets max_polyphony to 1", p.max_polyphony, 1)
	p.free()

	var host := Node3D.new()
	root.add_child(host)
	var fp := FoleyAudio.spatial_player("Foley_probe", wav, "SFX", -16.0, 10.0, 45.0, host)
	_t.check("FoleyAudio.spatial_player clamps max_db to volume_db",
		fp != null and is_equal_approx(fp.max_db, -16.0) and fp.max_polyphony == 1)
	host.free()


func _test_pool_throttling_and_caps() -> void:
	AudioPool.reset_for_tests()
	AudioPool.set_clock_ms(1000)
	var host := Node3D.new()
	root.add_child(host)
	var wav := _tone_wav(0.5)

	# 1. Rapid burst of the same sound on one frame is throttled to 1.
	var admitted := 0
	for i in 10:
		var p := AudioPool.play_one_shot(host, Vector3(float(i), 0.0, 0.0), wav, "aoe_spark", {
			"volume_db": -6.0,
			"min_gap_ms": 50,
			"max_voices": 2,
		})
		if p != null:
			admitted += 1
	_t.eq("10 identical one-shots on the same frame throttle to 1", admitted, 1)
	var st := AudioPool.stats()
	_t.eq("9 throttled calls recorded in stats", int(st["throttled"]), 9)

	# 2. Planted fault check: advancing below min_gap_ms still blocks; advancing past allows.
	AudioPool.advance_clock_ms(49)
	_t.check("49 ms < 50 ms min_gap_ms remains throttled",
		AudioPool.play_one_shot(host, Vector3.ZERO, wav, "aoe_spark", {"volume_db": -6.0, "min_gap_ms": 50, "max_voices": 2}) == null)
	AudioPool.advance_clock_ms(2)
	var second := AudioPool.play_one_shot(host, Vector3.ZERO, wav, "aoe_spark", {"volume_db": -6.0, "min_gap_ms": 50, "max_voices": 2})
	_t.check("51 ms >= 50 ms admits second voice", second != null)
	_t.check("max_db stays clamped on pooled one-shots", second != null and is_equal_approx(second.max_db, -6.0))

	# 3. Silent sounds below SILENT_DB are culled before touching the pool.
	var culled := AudioPool.play_one_shot(host, Vector3.ZERO, wav, "far_splash", {"volume_db": -80.0})
	_t.check("silent one-shot (<= -60 dB) is culled without playing", culled == null and int(AudioPool.stats()["culled"]) == 1)

	# 4. Flood of 32 distinct sounds stays strictly bounded by MAX_POOL_VOICES (16).
	for i in 32:
		AudioPool.play_one_shot(host, Vector3(float(i), 0.0, 0.0), wav, "distinct_%d" % i, {
			"volume_db": -4.0,
			"min_gap_ms": 20,
			"max_voices": 2,
		})
	_t.check("distinct one-shot flood respects MAX_POOL_VOICES ceiling",
		AudioPool.active_count() <= AudioPool.MAX_POOL_VOICES and AudioPool.pool_size() <= AudioPool.MAX_POOL_VOICES,
		"active=%d pool=%d max=%d" % [AudioPool.active_count(), AudioPool.pool_size(), AudioPool.MAX_POOL_VOICES])

	host.free()
	AudioPool.reset_for_tests()


func _test_presence_loop_cap() -> void:
	AudioPool.reset_for_tests()
	var host := Node3D.new()
	root.add_child(host)
	var wav := _tone_wav(0.5)
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	var players: Array[AudioStreamPlayer3D] = []
	for dist in [5.0, 12.0, 20.0, 35.0, 50.0]:
		var p := AudioStreamPlayer3D.new()
		AudioPool.configure_spatial_player(p, wav, "SFX", -14.0, 12.0, 70.0)
		host.add_child(p)
		p.global_position = Vector3(dist, 0.0, 0.0)
		AudioPool.register_presence("test_presence", p)
		players.append(p)
	var active := AudioPool.tend_presence("test_presence", Vector3.ZERO, 2)
	_t.eq("tend_presence activates exactly 2 nearest loops", active, 2)
	_t.check("nearest 2 presence loops play and distant 3 stop",
		players[0].playing and players[1].playing and not players[2].playing and not players[3].playing and not players[4].playing)
	host.free()
	AudioPool.reset_for_tests()


func _test_clock_rates() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var wav := _tone_wav(0.1)
	var rates := [60.0, 90.0, 120.0]
	for hz in rates:
		AudioPool.reset_for_tests()
		AudioPool.set_clock_ms(0)
		var step_ms := int(round(1000.0 / hz))
		var steps := int(round(0.25 * hz))
		var plays := 0
		for i in steps:
			if AudioPool.play_one_shot(host, Vector3.ZERO, wav, "rate_probe", {"volume_db": -6.0, "min_gap_ms": 50, "max_voices": 2}) != null:
				plays += 1
			AudioPool.advance_clock_ms(step_ms)
		# Over 250 ms with 50 ms cooldown, at most 6 triggers can legally fire at any frame rate.
		_t.check("cooldown stays bounded at %.0f Hz (%d plays in 250 ms)" % [hz, plays], plays >= 4 and plays <= 6, "plays=%d" % plays)
	host.free()
	AudioPool.reset_for_tests()


func _test_same_frame_and_kill_chain_caps() -> void:
	var audio := Audio.new()
	audio.engine = MusicEngine.new()
	audio.sound_ready = true
	audio.clock = 5.0
	audio.clear_sound_gap()

	# 1. Rapid AoE/proc cues in MixRows now have explicit MIN_GAP_MS and VOICE_LIMIT.
	for id in ["synergy_hit", "breach_crack", "zap_hum", "shatter", "kest_kick_thump",
		"crit_ping", "active_cutting_torch_heat", "panel_ratchet", "armor_shed",
		"destructible_wood", "kill_chain_tier_1", "kill_chain_tier_5"]:
		_t.check("%s has explicit MIN_GAP_MS > 0" % id, int(MixRows.MIN_GAP_MS.get(id, 0)) > 0)
		_t.check("%s has explicit VOICE_LIMIT <= 2" % id, int(MixRows.VOICE_LIMIT.get(id, 99)) <= 2)
	_t.check("armor_reclaim is capped at VOICE_LIMIT <= 2 and in CROWD_SOUNDS",
		int(MixRows.VOICE_LIMIT.get("armor_reclaim", 99)) <= 2 and "armor_reclaim" in MixRows.CROWD_SOUNDS)

	# 2. Same-frame duplicate of an unlisted sound is deduplicated (no +9.5 dB phase-locked stack).
	var first_unlisted := audio.play("enemy_struck", 0.0, 1.0, "SFX", "boss_weak_hit")
	var second_unlisted := audio.play("enemy_struck", 0.0, 1.0, "SFX", "boss_weak_hit")
	_t.check("unlisted cue admits first call and blocks same-frame phase-locked duplicate",
		first_unlisted and not second_unlisted)
	audio.clock += 0.016
	_t.check("unlisted cue admits again on next frame",
		audio.play("enemy_struck", 0.0, 1.0, "SFX", "boss_weak_hit"))

	# 3. kill_chain_tier_1..5 share one group cooldown so multi-kill frames cannot fire 5 tiers at once.
	audio.clear_sound_gap()
	var k1 := audio.play("enemy_killed", 0.0, 1.0, "SFX", "kill_chain_tier_1")
	var k2 := audio.play("enemy_killed", 0.0, 1.0, "SFX", "kill_chain_tier_2")
	var k5 := audio.play("enemy_killed", 0.0, 1.0, "SFX", "kill_chain_tier_5")
	_t.check("kill_chain_tier_1..5 share group cooldown on same frame", k1 and not k2 and not k5)
	audio.clock += 0.07
	_t.check("kill_chain_tier admits next rung after 60 ms cooldown",
		audio.play("enemy_killed", 0.0, 1.0, "SFX", "kill_chain_tier_3"))

	# 4. POLYPHONY has headroom over SfxBudget's 32 slots for line_hum.
	_t.check("Audio.POLYPHONY leaves headroom over 32 SfxBudget slots", Audio.POLYPHONY > 32, "POLYPHONY=%d" % Audio.POLYPHONY)

	audio.free()


func _test_reset_for_tests() -> void:
	var host := Node3D.new()
	root.add_child(host)
	AudioPool.set_clock_ms(500)
	AudioPool.play_one_shot(host, Vector3.ZERO, _tone_wav(0.2), "reset_probe", {"volume_db": -6.0})
	_t.check("pool tracks active voice before reset", AudioPool.active_count() == 1)
	AudioPool.reset_for_tests()
	var st := AudioPool.stats()
	_t.check("reset_for_tests clears slots, stats, and cooldowns",
		AudioPool.active_count() == 0 and AudioPool.pool_size() == 0 and int(st["played"]) == 0)
	host.free()
