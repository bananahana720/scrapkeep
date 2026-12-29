extends SceneTree

# PLANT --plant-noisy-headless -> [Dummy headless driver disables live audio bake-ahead]
# PLANT --plant-hot-ceiling -> [Master and SFX bus hard limiters stay below 0 dB]
# PLANT --plant-stuck-warning -> [WarningQueue cancels freed attack marks and clears cleanly]

const T := preload("res://tests/support/t.gd")
const Audio := preload("res://src/presentation/audio.gd")
const Context := preload("res://src/core/context.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
const StopWarning := preload("res://src/presentation/stop_warning.gd")
const WarningQueue := preload("res://src/presentation/warning_queue.gd")

const REQUIRED_BUSES: Array[String] = ["Music", "SFX", "UI", "Ambient"]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t := T.new("audio_bus_silence_contract_test")
	var before_orphans: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var saved_layout: AudioBusLayout = AudioServer.generate_bus_layout()

	var probe_driver: String = "PulseAudio" if T.plant_active("--plant-noisy-headless") else "Dummy"
	var dummy_headless: bool = Audio.bakes_ahead_on(probe_driver, true)
	var _ok: bool = t.check("Dummy headless driver disables live audio bake-ahead",
		(not dummy_headless) and Audio.bakes_ahead_on("PulseAudio", false) and Audio.bakes_ahead_on("Dummy", false),
		"driver=%s dummy_headless=%s" % [probe_driver, str(dummy_headless)],
	)

	var events := GameEvents.new()
	var ctx := Context.new()
	ctx.events = events
	var audio := Audio.new()
	root.add_child(audio)
	audio.setup(ctx)

	var buses_valid: bool = (Audio.BUSES == MixRows.BUS_DB) and (not audio.live_output) and (not audio.bakes_ahead)
	for bus_name: String in REQUIRED_BUSES:
		if not MixRows.BUS_DB.has(bus_name):
			buses_valid = false
		var idx: int = AudioServer.get_bus_index(bus_name)
		if idx < 0 or AudioServer.get_bus_send(idx) != "Master":
			buses_valid = false
	for bus_key: Variant in MixRows.BUS_DB.keys():
		var db_val: float = float(MixRows.BUS_DB[bus_key])
		if is_nan(db_val) or is_inf(db_val) or db_val > 0.0:
			buses_valid = false
	_ok = t.check("Audio.setup builds MixRows buses with non-positive gains and silent Dummy state",
		buses_valid,
		"live_output=%s bakes_ahead=%s buses=%s" % [str(audio.live_output), str(audio.bakes_ahead), str(MixRows.BUS_DB)],
	)

	var master_limiter: AudioEffectHardLimiter = MixRows.effect_of("Master", "AudioEffectHardLimiter") as AudioEffectHardLimiter
	var sfx_limiter: AudioEffectHardLimiter = MixRows.effect_of("SFX", "AudioEffectHardLimiter") as AudioEffectHardLimiter
	if T.plant_active("--plant-hot-ceiling") and master_limiter != null:
		master_limiter.ceiling_db = 0.5
	var limiters_ok: bool = (master_limiter != null) and (sfx_limiter != null) \
		and (master_limiter.ceiling_db < 0.0) and (sfx_limiter.ceiling_db < 0.0) \
		and (MixRows.MASTER_CEILING_DB < 0.0) and (MixRows.SFX_CEILING_DB < 0.0)
	_ok = t.check("Master and SFX bus hard limiters stay below 0 dB",
		limiters_ok,
		"master=%.2f sfx=%.2f" % [
			master_limiter.ceiling_db if master_limiter != null else 999.0,
			sfx_limiter.ceiling_db if sfx_limiter != null else 999.0,
		],
	)

	var master_idx: int = AudioServer.get_bus_index("Master")
	var music_idx: int = AudioServer.get_bus_index("Music")
	var sfx_idx: int = AudioServer.get_bus_index("SFX")
	var ui_idx: int = AudioServer.get_bus_index("UI")
	var ambient_idx: int = AudioServer.get_bus_index("Ambient")

	audio.set_muted(true)
	var all_muted: bool = audio.muted and AudioServer.is_bus_mute(master_idx)
	for bus_name: String in REQUIRED_BUSES:
		if not AudioServer.is_bus_mute(AudioServer.get_bus_index(bus_name)):
			all_muted = false
	audio.set_muted(false)
	var all_unmuted: bool = (not audio.muted) and (not AudioServer.is_bus_mute(master_idx))
	for bus_name: String in REQUIRED_BUSES:
		if AudioServer.is_bus_mute(AudioServer.get_bus_index(bus_name)):
			all_unmuted = false

	audio.set_radio_silenced(true)
	var radio_ok: bool = AudioServer.is_bus_mute(music_idx) and (not AudioServer.is_bus_mute(sfx_idx))
	audio.set_radio_silenced(false)
	radio_ok = radio_ok and (not AudioServer.is_bus_mute(music_idx))

	audio.set_stillness(true)
	var stillness_ok: bool = AudioServer.is_bus_mute(music_idx) and AudioServer.is_bus_mute(ambient_idx) \
		and (not AudioServer.is_bus_mute(sfx_idx)) and (not AudioServer.is_bus_mute(ui_idx))
	audio.set_stillness(false)
	stillness_ok = stillness_ok and (not AudioServer.is_bus_mute(music_idx)) and (not AudioServer.is_bus_mute(ambient_idx))

	audio.set_volume("SFX", 0.4)
	audio.set_volume("Music", 1.8)
	var vol_ok: bool = is_equal_approx(float(audio.volumes["SFX"]), 0.4) \
		and is_equal_approx(float(audio.volumes["UI"]), 0.4) \
		and is_equal_approx(float(audio.volumes["Music"]), 1.0)
	_ok = t.check("Audio silence, radio mute, stillness, and volume controls drive AudioServer buses",
		all_muted and all_unmuted and radio_ok and stillness_ok and vol_ok,
		"muted=%s unmuted=%s radio=%s stillness=%s vol=%s" % [
			str(all_muted), str(all_unmuted), str(radio_ok), str(stillness_ok), str(vol_ok),
		],
	)

	root.remove_child(audio)
	audio.free()
	events.free()
	Audio.reset_for_tests()
	AudioServer.set_bus_layout(saved_layout)

	StopWarning.cut_arrows = false
	StopWarning.reset_for_tests()
	_ok = t.eq("StopWarning.reset_for_tests restores cut_arrows", StopWarning.cut_arrows, true)

	var queue := WarningQueue.new()
	var mark := Node3D.new()
	root.add_child(mark)
	var atk: Dictionary = WarningQueue.attack(mark, Vector3(6.0, 0.0, 0.0), 1.0, 1.2)
	var _voice: Dictionary = queue.open("threat_tick", Vector3(6.0, 0.0, 0.0), atk, 1.0)
	var live_cancelled: Array[Dictionary] = queue.called_off(1.1)
	if not T.plant_active("--plant-stuck-warning"):
		root.remove_child(mark)
		mark.free()
		mark = null
	var cancelled: Array[Dictionary] = queue.called_off(1.2)
	var emptied_voice: Dictionary = {}
	for one: Dictionary in cancelled:
		var empty: Dictionary = queue.leave(one)
		if not empty.is_empty():
			emptied_voice = empty
	var _broken: Array[Dictionary] = queue.order(1.5, Vector3.ZERO, Vector3.ZERO, func(_v: Dictionary) -> bool: return true)
	_ok = t.check("WarningQueue cancels freed attack marks and clears cleanly",
		live_cancelled.is_empty() and (cancelled.size() == 1) and (not emptied_voice.is_empty()) and queue.voices().is_empty(),
		"live_cancelled=%d cancelled=%d remaining_voices=%d" % [live_cancelled.size(), cancelled.size(), queue.voices().size()],
	)
	if mark != null:
		root.remove_child(mark)
		mark.free()
	queue.clear()

	var after_orphans: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	_ok = t.check("Audio and WarningQueue teardown leaves zero orphan nodes",
		after_orphans == before_orphans,
		"before=%d after=%d" % [before_orphans, after_orphans],
	)
	quit(t.verdict())
