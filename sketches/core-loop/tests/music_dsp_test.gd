extends SceneTree

const Audio := preload("res://src/presentation/audio.gd")
const AceSequencer := preload("res://src/presentation/ace_sequencer.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const MusicDsp := preload("res://src/presentation/music_dsp.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
const MusicRows := preload("res://src/presentation/music_rows.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")
const T := preload("res://tests/support/t.gd")

class FakeFlow extends RefCounted:
	var state := "stage"
	var sealed := false

	func in_play() -> bool:
		return state in ["stage", "beacon", "gates", "launch", "boss"]

	func state_name() -> String:
		return state

class FakeRun extends RefCounted:
	var stage := 1
	var armor_mode := false
	var run_id := "dsp_test"
	var mass := 100.0
	var max_hp := 100.0
	var hp := 100.0

	func took_last_health() -> bool:
		return hp <= 0.0

class FakeCtx extends RefCounted:
	var events: Node
	var flow: FakeFlow
	var run: FakeRun
	var tuning: Tuning
	var player = null
	var spawner = null
	var stages = null
	var boss = null
	var terrain = null
	var build = null
	var root = null
	var dev := false
	var calm := true

var _t := T.new("music_dsp_test")
var _prev_stem_dir := ""


func _initialize() -> void:
	_prev_stem_dir = MusicRows.stem_dir
	AceStub.install()
	_test_bus_setup_and_idempotency()
	_test_warning_shelves()
	_test_lpf_low_hull_slowmo_and_sweep()
	_test_falling_to_low_health()
	_test_low_health_has_two_thresholds()
	_test_thin_armour_leaves_the_music_open()
	_test_hurt_leaves_the_music_open()
	_test_hpf_build_tension_and_release()
	_test_pack_swap_smooth_crossfade()
	MusicRows.stem_dir = _prev_stem_dir
	quit(_t.verdict())


func _make_audio() -> Dictionary:
	var events := GameEvents.new()
	var ctx := FakeCtx.new()
	ctx.events = events
	ctx.flow = FakeFlow.new()
	ctx.run = FakeRun.new()
	ctx.tuning = Tuning.new()
	ctx.tuning.set_option(Tuning.MUSIC_KEY, "ace")
	var audio := Audio.new()
	audio.setup(ctx)
	audio.bake_now()
	return {"events": events, "ctx": ctx, "audio": audio}


func _free_audio(rig: Dictionary) -> void:
	var audio: Audio = rig["audio"]
	audio.music_dsp.reset()
	audio.free()
	(rig["events"] as Node).free()


func _test_bus_setup_and_idempotency() -> void:
	var rig := _make_audio()
	var audio: Audio = rig["audio"]
	var music_idx := AudioServer.get_bus_index(MusicDsp.MUSIC_BUS)
	var before_count := AudioServer.get_bus_effect_count(music_idx)
	audio.music_dsp.setup()
	var after_count := AudioServer.get_bus_effect_count(music_idx)
	_t.eq("repeated setup does not stack duplicate Music bus effects", after_count, before_count)
	var snap := audio.music_dsp.snapshot()
	_t.check("resting Music bus effects are bypassed or change nothing", _warning_db(snap) == [0.0, 0.0, 0.0] and snap["gap_db"] == [0.0, 0.0] and not snap["lpf_enabled"] and not snap["hpf_enabled"], str(snap))
	_t.eq("StingerMusic bus sends to SFX", snap["stinger_send"], "SFX")
	_t.check("StingerMusic carries room reverb", snap["stinger_reverb"])
	_t.eq("stinger player routes through StingerMusic", audio._stinger_player.bus, MusicDsp.STINGER_BUS)
	_free_audio(rig)


func _warning_db(snap: Dictionary) -> Array:
	return snap["warning_db"].map(func(db): return snappedf(db, 0.05))


# How the music sounds in a warning, and that it comes and goes without a step, is measured in music_warning_step_test.
func _test_warning_shelves() -> void:
	var rig := _make_audio()
	var audio: Audio = rig["audio"]
	audio._focus()
	for i in 6:
		audio._tend_mix(0.05)
	var active := audio.music_dsp.snapshot()
	var full: Array = MusicDsp.WARNING_SHELVES.values().map(func(row): return snappedf(row["db"], 0.05))
	_t.eq("a warning turns its shelves all the way", _warning_db(active), full)
	audio.clock += 2.0
	for i in 20:
		audio._tend_mix(0.05)
	var recovered := audio.music_dsp.snapshot()
	_t.eq("and after it they change nothing", _warning_db(recovered), [0.0, 0.0, 0.0])
	_free_audio(rig)


func _test_lpf_low_hull_slowmo_and_sweep() -> void:
	var rig := _make_audio()
	var audio: Audio = rig["audio"]
	audio.slowed(true)
	for i in 8:
		audio._tend_mix(0.05)
	var slow := audio.music_dsp.snapshot()
	_t.check("slow motion engages Music LPF around 2500 Hz",
		slow["lpf_enabled"] and float(slow["lpf_hz"]) <= 2700.0 and float(slow["lpf_hz"]) >= 2300.0,
		str(slow))
	audio.slowed(false)
	for i in 30:
		audio.music_dsp.step(0.05, {})
	var clean := audio.music_dsp.snapshot()
	_t.check("LPF recovers to transparent and bypasses at rest",
		not clean["lpf_enabled"] and float(clean["lpf_hz"]) >= 20400.0,
		str(clean))
	_free_audio(rig)


# As in a crowded fight: the moments are stepped every frame, the rest of the mix every tenth.
func _hz_after(audio: Audio, seconds: float, state: Dictionary) -> float:
	audio.music_dsp.step(0.0, state)
	for i in range(1, roundi(seconds * 60.0) + 1):
		audio.music_dsp.step_moments(1.0 / 60.0)
		if i % 10 == 0:
			audio.music_dsp.step(10.0 / 60.0, state)
	return float(audio.music_dsp.snapshot()["lpf_hz"])


# The same down the path the game uses: the mix reads what happened and the filter follows.
func _hz_in_play(audio: Audio, seconds: float) -> float:
	audio._tend_mix(0.05)
	audio.music_dsp.step_moments(seconds)
	return float(audio.music_dsp.snapshot()["lpf_hz"])


# Health can stay low for half a minute, so the closed music is a moment.
func _test_falling_to_low_health() -> void:
	var rig := _make_audio()
	var audio: Audio = rig["audio"]
	var low := {"low_hull": true}
	var fell := _hz_after(audio, 0.2, low)
	_t.check("falling to low health closes the music to 900 Hz or less", fell <= 900.0, str(fell))
	fell = _hz_after(audio, 1.2, low)
	_t.check("and holds it there for a moment", fell <= 900.0, str(fell))
	_hz_after(audio, 1.3, low)
	_t.check("then the music is whole again though health stays low", not audio.music_dsp.snapshot()["lpf_enabled"], str(audio.music_dsp.snapshot()))
	_hz_after(audio, 0.4, {})
	var again := _hz_after(audio, 0.2, low)
	_t.check("falling again soon does not close it a second time", again >= 20000.0, str(again))
	_hz_after(audio, 5.0, {})
	_hz_after(audio, 0.2, low)
	_hz_after(audio, 0.4, {})
	_t.check("health back above the line opens it within a beat", not audio.music_dsp.snapshot()["lpf_enabled"], str(audio.music_dsp.snapshot()))
	_free_audio(rig)


func _test_low_health_has_two_thresholds() -> void:
	var rig := _make_audio()
	var audio: Audio = rig["audio"]
	var run: FakeRun = (rig["ctx"] as FakeCtx).run
	var heard := []
	for hp in [100.0, 26.0, 24.0, 26.0, 34.0, 24.0, 36.0, 26.0]:
		run.hp = hp
		audio._tend_mix(0.05)
		heard.append(audio._dsp_state()["low_hull"])
	_t.eq("health low below 25 %, over from 35 % on, nothing in between", heard, [false, false, true, true, true, true, false, false])
	_free_audio(rig)


# Thin armour can last for minutes; the band leaves out its lead for it, the filter stays open.
func _test_thin_armour_leaves_the_music_open() -> void:
	var rig := _make_audio()
	var audio: Audio = rig["audio"]
	var run: FakeRun = (rig["ctx"] as FakeCtx).run
	audio.pack_available = func(_id: String) -> bool: return true
	audio.tune_available = func(_id: String) -> bool: return true
	run.armor_mode = true
	run.mass = 0.0
	(rig["events"] as GameEvents).run_started.emit("sable")
	audio._remixes = {}
	(rig["events"] as GameEvents).stage_entered.emit(1, false)
	audio._flush_flow()
	audio._hull_seen = 12.0
	audio.ace.parameters["armour"] = 0.2
	for i in 10:
		audio._tend_mix(0.05)
		audio.music_dsp.step_moments(0.05)
	_t.check("thin armour on a hurt hull leaves the music open", not audio.music_dsp.snapshot()["lpf_enabled"], str(audio.music_dsp.snapshot()))
	_t.check("the band leaves out its lead for thin armour", audio.ace._armour_thin())
	audio.ace.parameters["armour"] = 0.8
	run.hp = 20.0
	var hz := _hz_in_play(audio, 0.1)
	_t.check("low health closes it whatever the armour", hz <= 900.0, str(hz))
	_free_audio(rig)


func _test_hurt_leaves_the_music_open() -> void:
	var rig := _make_audio()
	var audio: Audio = rig["audio"]
	audio.clock = 100.0
	(rig["events"] as GameEvents).player_hit.emit(60.0, "test")
	var hz := _hz_in_play(audio, 0.07)
	_t.check("being hurt a lot leaves the filter open", hz >= 20000.0, str(hz))
	_free_audio(rig)


func _test_hpf_build_tension_and_release() -> void:
	var rig := _make_audio()
	var audio: Audio = rig["audio"]
	audio._launch_armed = true
	for i in 20:
		audio._tend_mix(0.05)
	var building := audio.music_dsp.snapshot()
	_t.check("launch build engages Music HPF sweep above 250 Hz",
		building["hpf_enabled"] and float(building["hpf_hz"]) >= 250.0,
		str(building))
	audio._launch_armed = false
	for i in 12:
		audio._tend_mix(0.05)
	var dropped := audio.music_dsp.snapshot()
	_t.check("drop releases HPF back to 20 Hz and bypasses",
		not dropped["hpf_enabled"] and float(dropped["hpf_hz"]) <= 25.0,
		str(dropped))
	_free_audio(rig)


func _test_pack_swap_smooth_crossfade() -> void:
	var rig := _make_audio()
	var events: GameEvents = rig["events"]
	var audio: Audio = rig["audio"]
	audio.pack_available = func(_id: String) -> bool: return true
	audio.tune_available = func(_id: String) -> bool: return true
	events.run_started.emit("sable")
	audio._remixes = {}
	events.stage_entered.emit(1, false)
	audio._flush_flow()
	var until: int = audio.engine.clock + audio.engine.bar_len() * 2
	while audio.engine.clock < until:
		audio._pump(mini(4096, until - audio.engine.clock))
	var old_beat: int = audio.ace.grid_beat
	var old_voices: int = audio.ace.voices.size()
	var swap_at: int = audio.engine.next_bar()
	audio._ace_named("champion-hype", swap_at, true)
	var expected_ramp: int = clampi(old_beat / 2, AceSequencer.STOP_RAMP, int(AceSequencer.RATE * 0.25))
	_t.check("pack swap carries fading tails with beat-scaled crossfade (> 10 ms STOP_RAMP)",
		old_voices > 0 and expected_ramp > AceSequencer.STOP_RAMP and not audio.ace.fading.is_empty(),
		"old_voices=%d expected_ramp=%d fading=%d" % [old_voices, expected_ramp, audio.ace.fading.size()])
	# The drums and the bass make room on the join by design (song_handover_test); the tune is what rings on.
	var tunes := audio.ace.fading.filter(func(held: AceSequencer.Voice) -> bool: return held.stem not in AceSequencer.RHYTHM)
	_t.check("the old pack's tune is among its fading tails", not tunes.is_empty())
	if not tunes.is_empty():
		var v: AceSequencer.Voice = tunes[0]
		# The old pack sounds until the new pack enters on the swap bar, then fades out.
		var faded_by: int = swap_at + audio.engine.bar_len()
		while audio.engine.clock < faded_by:
			audio.advance_music(mini(4096, faded_by - audio.engine.clock))
		_t.check("the old tune's ramp step is smoother than hard 10 ms cut",
			v.target == 0.0 and v.step < 1.0 / float(AceSequencer.STOP_RAMP),
			"target=%.2f step=%f stop_step=%f" % [v.target, v.step, 1.0 / float(AceSequencer.STOP_RAMP)])
	_free_audio(rig)
