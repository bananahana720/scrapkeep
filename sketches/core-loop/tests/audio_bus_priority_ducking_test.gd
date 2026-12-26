extends SceneTree

# Guards PR #2 (default_bus_layout.tres + CombatPriority bus + critical cue ducking):
# 1. default_bus_layout.tres loads cleanly and exposes the full bus graph and effect chains.
# 2. CombatPriority routes directly to Master (bypassing SFX compressor & DROP_ROOM).
# 3. Critical combat cues (telegraphs, low-HP, crits, shatters, guard_critical, special_tell)
#    route to CombatPriority and are immune to CROWD_SOUNDS and MAKE_ROOM ducking.
# 4. Rows.row() resolves EventKinds.THREAT_ROWS at priority 2 so enemy windups duck music.
# 5. Danger cues duck the live AceBass bus and restore smoothly after hold.
# 6. Urgent low-hull call_in() cuts through active focus windows while non-urgent waits.
# 7. MAKE_ROOM propagates duck/restore to active pooled AudioPool 3D SFX voices.
# 8. Low-HP priority warning fires with hysteresis (< 25% on, >= 40% rearm).

const AudioPool := preload("res://src/core/audio_pool.gd")
const Audio := preload("res://src/presentation/audio.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
const MusicEngine := preload("res://src/presentation/music_engine.gd")
const Rows := preload("res://src/presentation/rows.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("audio_bus_priority_ducking_test")


class FakeRun extends RefCounted:
	var hp := 100.0
	var max_hp := 100.0
	var armor_mode := false
	var metrics := {}


class FakeCtx extends RefCounted:
	var run: FakeRun = FakeRun.new()


static func _tone_wav(seconds := 0.4) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 22050
	wav.stereo = false
	var samples := int(seconds * float(wav.mix_rate))
	var bytes := PackedByteArray()
	bytes.resize(samples * 2)
	for i in samples:
		bytes.encode_s16(i * 2, int(round(sin(TAU * 330.0 * float(i) / float(wav.mix_rate)) * 8000.0)))
	wav.data = bytes
	return wav


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	AudioPool.reset_for_tests()
	_test_bus_layout_resource()
	_test_priority_routing_and_crowd_exemption()
	_test_threat_rows_priority()
	_test_ace_bass_duck_and_pool_room_ducking()
	_test_urgent_call_in_and_low_hp_warning()
	AudioPool.reset_for_tests()
	quit(_t.verdict())


func _test_bus_layout_resource() -> void:
	_t.check("default_bus_layout.tres exists", ResourceLoader.exists("res://default_bus_layout.tres"))
	var layout := ResourceLoader.load("res://default_bus_layout.tres") as AudioBusLayout
	_t.check("default_bus_layout.tres loads as AudioBusLayout", layout != null)
	_t.eq("project.godot points default_bus_layout to res://default_bus_layout.tres",
		String(ProjectSettings.get_setting("audio/buses/default_bus_layout", "")), "res://default_bus_layout.tres")

	for bus in ["Master", "Music", "AceDrums", "AceBass", "AceOther", "CombatPriority", "SFX", "StingerMusic", "UI", "Ambient"]:
		_t.check("bus %s present in AudioServer" % bus, AudioServer.get_bus_index(bus) >= 0)

	var prio_idx := AudioServer.get_bus_index("CombatPriority")
	var sfx_idx := AudioServer.get_bus_index("SFX")
	_t.eq("CombatPriority sends directly to Master (bypasses SFX compressor)",
		String(AudioServer.get_bus_send(prio_idx)), "Master")
	_t.check("CombatPriority base gain sits above SFX (-2 dB vs -6 dB)",
		float(MixRows.BUS_DB["CombatPriority"]) > float(MixRows.BUS_DB["SFX"]))
	_t.check("CombatPriority has a safety HardLimiter and no glue compressor",
		AudioServer.get_bus_effect_count(prio_idx) == 1 and AudioServer.get_bus_effect(prio_idx, 0) is AudioEffectHardLimiter)
	_t.check("SFX keeps compressor + limiter",
		AudioServer.get_bus_effect_count(sfx_idx) == 2 and AudioServer.get_bus_effect(sfx_idx, 0) is AudioEffectCompressor)
	_t.check("DROP_ROOM duck never ducks CombatPriority",
		not (MixRows.DROP_ROOM["duck"] as Dictionary).has("CombatPriority"))


func _test_priority_routing_and_crowd_exemption() -> void:
	_t.check("crit_ping is exempt from CROWD_SOUNDS", not ("crit_ping" in MixRows.CROWD_SOUNDS))
	_t.check("shatter is exempt from CROWD_SOUNDS", not ("shatter" in MixRows.CROWD_SOUNDS))

	for pair in [
		["boss_attack_telegraphed", "boss_telegraph", true],
		["player_hit", "hurt", true],
		["low_hp_warn", "reactor_tick", true],
		["enemy_struck", "crit_ping", false],
		["posture_changed", "shatter", false],
		["boss_weak_point_hit", "boss_weak_hit", false],
		["guard_critical", "guard_creak", false],
		["special_tell", "foreman_tell", false],
		["threat_projectile", "jolt_layer_tell", true],
	]:
		_t.eq("effective_bus routes %s/%s to CombatPriority" % [pair[0], pair[1]],
			Audio.effective_bus(String(pair[0]), String(pair[1]), "SFX", bool(pair[2])), "CombatPriority")

	for pair in [
		["shot_fired", "weapon_zap"],
		["enemy_struck", "hit_thwack"],
		["scrap_collected", "scrap_tick"],
	]:
		_t.eq("effective_bus keeps %s/%s on SFX" % [pair[0], pair[1]],
			Audio.effective_bus(String(pair[0]), String(pair[1]), "SFX", false), "SFX")

	_t.eq("effective_bus preserves UI bus", Audio.effective_bus("menu_move", "menu_move", "UI", false), "UI")


func _test_threat_rows_priority() -> void:
	for kind in EventKinds.THREAT_ROWS:
		_t.eq("Rows.priority(%s) resolves threat priority 2" % kind, Rows.priority(kind), 2)


func _test_ace_bass_duck_and_pool_room_ducking() -> void:
	var audio := Audio.new()
	audio.engine = MusicEngine.new()
	audio.sound_ready = true
	audio.clock = 2.0

	var host := Node3D.new()
	root.add_child(host)
	var p := AudioPool.play_one_shot(host, Vector3.ZERO, _tone_wav(0.6), "room_probe", {
		"bus": "SFX",
		"volume_db": -4.0,
		"min_gap_ms": 10,
	})
	_t.check("pooled SFX voice started at base -4.0 dB", p != null and is_equal_approx(p.volume_db, -4.0))

	# Firing player_hit (hurt) must duck AceBass bus AND duck pooled 3D SFX voices,
	# while protecting crit_ping, guard_creak, and foreman_tell from MAKE_ROOM suppression.
	audio.play("player_hit")
	_t.check("danger cue ducks AceBass bus below -9 dB", audio.ace_bass_duck_db() <= -9.0, "%.2f dB" % audio.ace_bass_duck_db())
	var bass_idx := AudioServer.get_bus_index("AceBass")
	_t.check("AudioServer AceBass volume reflects bass duck", AudioServer.get_bus_volume_db(bass_idx) <= -9.0)
	_t.check("MAKE_ROOM ducks active pooled 3D SFX voice by -10 dB",
		p != null and is_equal_approx(p.volume_db, -14.0) and is_equal_approx(p.max_db, -14.0),
		"vol=%.1f" % (p.volume_db if p != null else 0.0))
	_t.check("MAKE_ROOM spares crit_ping, guard_creak, and foreman_tell",
		audio.room_offset_of("crit_ping") == 0.0 and audio.room_offset_of("guard_creak") == 0.0 and audio.room_offset_of("foreman_tell") == 0.0)
	_t.check("MAKE_ROOM still ducks non-priority weapon_zap", audio.room_offset_of("weapon_zap") <= -6.0)

	# Restoring room restores pooled 3D voice back to base -4.0 dB.
	audio.reset_room_for_tests()
	_t.check("ending room restores pooled 3D SFX voice to -4.0 dB",
		p != null and is_equal_approx(p.volume_db, -4.0), "vol=%.1f" % (p.volume_db if p != null else 0.0))

	# Reset AceBass back to 0 dB for clean test teardown.
	AudioServer.set_bus_volume_db(bass_idx, 0.0)
	host.free()
	audio.free()


func _test_urgent_call_in_and_low_hp_warning() -> void:
	var audio := Audio.new()
	audio.engine = MusicEngine.new()
	audio.ctx = FakeCtx.new()
	audio.sound_ready = true
	audio.clock = 5.0

	# 1. Player hit sets focus window; non-urgent call_in is blocked, urgent call_in cuts through.
	audio.play("player_hit")
	var blocked := audio.call_in("call_in", "moss", "quiet remark", false)
	_t.eq("non-urgent call_in waits during focus window", blocked, 0.0)
	audio.clear_sound_gap("babble")
	var urgent := audio.call_in("call_in", "moss", "hull is low", true)
	_t.check("urgent low_hull call_in cuts through hurt focus window", urgent > 0.0, "%.3f s" % urgent)

	# 2. Low-HP priority warning fires below 25%, does not spam inside cooldown, and rearms >= 40%.
	audio.clear_sound_gap()
	audio.cue_log.clear()
	audio.ctx.run.hp = 60.0
	audio.play("player_hit")
	_t.eq("no low_hp_warn above 25% HP",
		audio.cue_log.filter(func(c): return c[0] == "low_hp_warn").size(), 0)

	audio.clear_sound_gap()
	audio.cue_log.clear()
	audio.ctx.run.hp = 20.0
	audio.clock += 0.2
	# Exercise via public hit path: simulate player_hit at 20% HP through Audio signal wiring.
	var ev := preload("res://src/core/game_events.gd").new()
	audio.free()
	audio = Audio.new()
	audio.engine = MusicEngine.new()
	audio.ctx = FakeCtx.new()
	audio.ctx.run.hp = 20.0
	audio.sound_ready = true
	audio.clock = 10.0
	ev.player_hit.connect(Callable(audio, "_on_player_hit"))
	ev.player_hit.emit(10.0, "test")
	var warns1 := audio.cue_log.filter(func(c): return c[0] == "low_hp_warn" and c[2] == "now")
	_t.eq("low_hp_warn fires once when HP < 25%", warns1.size(), 1)
	audio.clock += 0.5
	audio.clear_sound_gap()
	ev.player_hit.emit(2.0, "test")
	var warns2 := audio.cue_log.filter(func(c): return c[0] == "low_hp_warn" and c[2] == "now")
	_t.eq("low_hp_warn respects cooldown and does not spam", warns2.size(), 1)
	# Heal above 40% rearm threshold, then drop below 25% again -> fires cleanly.
	audio.ctx.run.hp = 50.0
	audio.clock += 0.2
	audio.clear_sound_gap()
	ev.player_hit.emit(1.0, "test")
	audio.ctx.run.hp = 18.0
	audio.clock += 0.2
	audio.clear_sound_gap()
	ev.player_hit.emit(5.0, "test")
	var warns3 := audio.cue_log.filter(func(c): return c[0] == "low_hp_warn" and c[2] == "now")
	_t.eq("low_hp_warn rearms cleanly after healing >= 40%", warns3.size(), 2)

	audio.free()
	ev.free()
