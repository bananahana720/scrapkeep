extends SceneTree

# Verifies the real directional spatial pool with a Camera3D in the tree on the Dummy driver:
# 1. Lower-priority crate pops never steal a higher-priority boss warning slot.
# 2. Planted fault: blind oldest-first stealing DOES steal the boss warning (guard has teeth).
# 3. Danger/telegraph distance attenuation is capped at <= 4.0 dB even at 60+ m.
# 4. Weather beds are >= 24 s plain loops baked off the main thread, with >= 3 non-repeating variants.

const Game := preload("res://src/game.gd")
const Audio := preload("res://src/presentation/audio.gd")
const WeatherAudio := preload("res://src/presentation/weather_audio.gd")

var _game
var _cam: Camera3D
var _done := false
var _failures := 0


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_cam = Camera3D.new()
	_cam.current = true
	root.add_child(_cam)


func _check(label: String, ok: bool, detail := "") -> void:
	if not ok:
		_failures += 1
	print("[%s] %s -> %s" % [label, detail, "PASS" if ok else "FAIL"])


func _physics_process(_delta: float) -> bool:
	if _done or _game.flow == null or _game.presentation == null:
		return false
	_done = true
	_test_priority_selector_and_planted_fault()
	_test_live_spatial_pool_with_camera()
	_test_danger_distance_cap()
	_test_weather_beds_and_variants()
	_finish()
	return false


func _test_priority_selector_and_planted_fault() -> void:
	# Slot 0 is an old priority-2 boss warning; slots 1..7 are newer priority-0 crate pops.
	var slots := []
	slots.append({"playing": true, "priority": 2, "seq": 1})
	for i in range(1, 8):
		slots.append({"playing": true, "priority": 0, "seq": 10 + i})
	# Production rule: incoming priority-0 pop refuses to steal priority-2 warning (picks slot 1).
	var got := Audio.pick_spatial_slot(slots, 0, false)
	_check("selector spares higher-priority warning", got == 1, "picked slot %d" % got)
	# Planted fault: blind stealing picks oldest slot 0 (clobbers boss warning).
	var blind := Audio.pick_spatial_slot(slots, 0, true)
	_check("planted fault: blind steal would kill boss warning", blind == 0, "blind picked %d" % blind)
	# All 8 slots priority-2 warnings: incoming priority-0 pop is dropped (-1).
	var all_high := []
	for i in 8:
		all_high.append({"playing": true, "priority": 2, "seq": i + 1})
	_check("selector drops low-priority sound when all slots are warnings", Audio.pick_spatial_slot(all_high, 0, false) == -1)


func _test_live_spatial_pool_with_camera() -> void:
	var audio = _game.presentation.audio
	audio.sound_ready = true
	audio.allow_spatial_without_live_output = true
	audio.clear_sound_gap()
	audio.cue_log.clear()
	var ok_warn: bool = audio.play_at("boss_attack_telegraphed", Vector3(30.0, 0.0, 0.0), 0.0, 1.0, "SFX", "boss_telegraph")
	_check("spatial warning starts with camera on Dummy driver", ok_warn and audio.spatial_pool_size() == Audio.SPATIAL_POOL_SIZE, "pool=%d" % audio.spatial_pool_size())
	var slots: Array = audio.spatial_slots()
	var warn_slot := -1
	for i in slots.size():
		if String(slots[i]["sound"]) == "boss_telegraph":
			warn_slot = i
			break
	_check("warning recorded in spatial slot with priority >= 2", warn_slot >= 0 and int(slots[warn_slot]["priority"]) >= 2)
	# Fill remaining slots with low-priority sounds and assert the warning slot is never overwritten.
	if warn_slot >= 0:
		for s in slots:
			s["playing"] = true
			if String(s["sound"]) != "boss_telegraph":
				s["priority"] = 0
				s["sound"] = "destructible_wood"
		var warn_seq := int(slots[warn_slot]["seq"])
		for i in 12:
			audio.clear_sound_gap()
			audio.play_at("destructible_shatter", Vector3(-15.0, 0.0, float(i)), 0.0, 1.0, "SFX", "destructible_wood")
		_check("flooding crate pops does not steal boss warning slot", String(slots[warn_slot]["sound"]) == "boss_telegraph" and int(slots[warn_slot]["seq"]) == warn_seq)
	audio.allow_spatial_without_live_output = false


func _test_danger_distance_cap() -> void:
	_check("danger capped at -4 dB from -12 dB raw", is_equal_approx(Audio.danger_distance_db(-12.0, true), -4.0))
	_check("danger keeps closer attenuation (-2 dB)", is_equal_approx(Audio.danger_distance_db(-2.0, true), -2.0))
	_check("non-danger keeps full distance attenuation (-12 dB)", is_equal_approx(Audio.danger_distance_db(-12.0, false), -12.0))
	var audio = _game.presentation.audio
	audio.sound_ready = true
	audio.allow_spatial_without_live_output = true
	audio.clear_sound_gap()
	audio.play_at("boss_attack_telegraphed", Vector3(60.0, 0.0, 0.0), 0.0, 1.0, "SFX", "boss_telegraph")
	var far_player: AudioStreamPlayer3D = null
	for s in audio.spatial_slots():
		if String(s["sound"]) == "boss_telegraph":
			far_player = s["player"]
			break
	_check("danger player disables extra 3D distance rolloff", far_player != null and far_player.attenuation_model == AudioStreamPlayer3D.ATTENUATION_DISABLED)
	audio.allow_spatial_without_live_output = false


func _test_weather_beds_and_variants() -> void:
	WeatherAudio.reset_for_tests()
	var bundle := WeatherAudio.bake_bundle("monsoon_far_thunder")
	var bed: AudioStreamWAV = bundle.get("bed", null)
	var secs := float(bed.data.size() / 2) / float(bed.mix_rate) if bed != null else 0.0
	_check("monsoon plain bed is >= 24 s", secs >= 23.9, "%.2f s" % secs)
	var evts: Array = bundle.get("events", [])
	_check("monsoon thunder has >= 3 variants", evts.size() >= 3, "variants=%d" % evts.size())
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var last := -1
	var repeated := false
	for i in 40:
		var nxt := WeatherAudio.pick_variant(rng, evts.size(), last)
		if nxt == last:
			repeated = true
		last = nxt
	_check("weather variants never repeat back-to-back", not repeated)
	_check("thunder gap range is irregular 12-40 s", float(WeatherAudio.event_spec("monsoon_far_thunder")["min_s"]) == 12.0 and float(WeatherAudio.event_spec("monsoon_far_thunder")["max_s"]) == 40.0)


func _finish() -> void:
	_cam.queue_free()
	_game.free()
	print("spatial_audio_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d)" % _failures))
	quit(0 if _failures == 0 else 1)
