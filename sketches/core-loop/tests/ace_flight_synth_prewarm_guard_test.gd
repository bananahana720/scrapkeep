# smoke: solo timeout=120s
extends SceneTree

# Regression guard for Stall 1 (p2 flight frame_ms.max 180-320 ms after audio merge):
# 1. Under verified ACE with bakes_ahead, title/stage-1 prewarm warms stage-scoped Synth notes
#    and Harmony.STEP stingers (including build_riser) before launch so flight handover hits zero cold keys.
# 2. Native ACE clears _stage_warm_pumps so entering flight never triggers an uncapped 16,384-frame
#    catch-up burst on frame 1; single-frame _pump() output stays bounded by WARM_PUMP_FRAME_CAP.
# 3. Flight handover unmutes the Synth band cleanly and renders audible, non-clipping audio.

const Game := preload("res://src/game.gd")
const Audio := preload("res://src/presentation/audio.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const MusicEngine := preload("res://src/presentation/music_engine.gd")
const MusicRows := preload("res://src/presentation/music_rows.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const Synth := preload("res://src/presentation/synth.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")
const T := preload("res://tests/support/t.gd")

const WAIT_FRAMES := 6000

var _t := T.new("ace_flight_synth_prewarm_guard_test")
var _saved_stem_dir := ""


func _initialize() -> void:
	_saved_stem_dir = MusicRows.stem_dir
	_run.call_deferred()


func _run() -> void:
	if not Array(DirAccess.get_files_at("res://assets/music_ace/spillway")).any(func(name: String) -> bool: return name.ends_with(".ogg")):
		AceStub.install()
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await process_frame
	game.tuning.set_option(Tuning.MUSIC_KEY, "ace")
	var audio = game.audio()

	Audio.reset_for_tests()
	Synth.clear_note_cache()
	audio.bakes_ahead = true
	audio.sound_ready = false
	var ready := await _wait_ready(audio)
	var bakes := Audio.band_bakes()
	_t.check("G1-1a verified ACE starts stage-scoped Synth band prewarm after sound_ready",
		ready and bool(audio.ace_verified()) and bool(bakes["held"]) and int(bakes["scope"]) == 1 and int(bakes["want"]) == 1,
		"ready=%s verified=%s bakes=%s" % [ready, audio.ace_verified(), bakes])

	# Settle background prewarm as happens during Stage 1 play before launch.
	Audio.reset_band_tasks()
	var stage_keys := Synth.cached_note_keys()
	var riser_warm := SfxBank.cached_at("build_riser", Harmony.STEP) \
		and SfxBank.cached_at("build_riser", Harmony.BOSS_STEP)
	var stingers_step_warm := SfxBank.cached_at("class_up", Harmony.STEP, 0) \
		and SfxBank.cached_at("synergy_fanfare", Harmony.STEP, 0) \
		and SfxBank.cached_at("boss_phase", Harmony.STEP, 0)
	_t.check("G1-1b pre-flight cache holds stage Synth band and Harmony.STEP riser/stingers",
		stage_keys.size() > 200 and riser_warm and stingers_step_warm,
		"keys=%d riser=%s stingers=%s" % [stage_keys.size(), riser_warm, stingers_step_warm])

	# Enter Stage 1 under verified ACE and run frames so native ACE settles.
	game.events.run_started.emit("runner_gunner")
	game.events.stage_entered.emit(1, false)
	for _i in 6:
		await process_frame
	var tele_stage1: Dictionary = audio.pump_telemetry()
	_t.check("G1-2 native ACE clears warm-pump backlog and pump slice caps stay bounded",
		bool(audio.ace_playing()) and int(tele_stage1["warm_pumps"]) == 0
		and Audio.PUMP_SLICE_CAP <= 2048 and Audio.WARM_PUMP_FRAME_CAP <= 4096,
		"ace_playing=%s telemetry=%s caps=%d/%d" % [
			audio.ace_playing(), tele_stage1, Audio.PUMP_SLICE_CAP, Audio.WARM_PUMP_FRAME_CAP])

	# Snapshot Synth cache right before launch handover into flight.
	var before_flight := _key_set(Synth.cached_note_keys())
	game.events.launched.emit(Vector3(0.0, 28.0, 32.0))
	await process_frame
	var tele_flight: Dictionary = audio.pump_telemetry()
	var flight_unmuted: bool = not bool(audio.engine.band_muted)
	var flight_peak := 0.0
	for _bar in 4:
		audio.engine.render(audio.engine.bar_len())
		flight_peak = maxf(flight_peak, _peak(audio.engine.out_music))
	var after_flight_cold := _new_keys(before_flight, Synth.cached_note_keys())
	_t.check("G1-3a launch flight unmutes Synth band with zero cold Synth keys and bounded pump",
		flight_unmuted and after_flight_cold.is_empty()
		and int(tele_flight["last_pumped_frames"]) <= Audio.WARM_PUMP_FRAME_CAP
		and flight_peak > 0.01 and flight_peak <= 1.0,
		"unmuted=%s cold=%s pumped=%d cap=%d peak=%.4f" % [
			flight_unmuted, after_flight_cold.slice(0, 8),
			int(tele_flight["last_pumped_frames"]), Audio.WARM_PUMP_FRAME_CAP, flight_peak])

	# Stage 2 landing drop under Synth handover must also synthesize zero cold notes.
	var before_land := _key_set(Synth.cached_note_keys())
	audio.engine.drop_now(2, 0.9, {}, 1)
	var land_peak := 0.0
	for _bar in 3:
		audio.engine.render(audio.engine.bar_len())
		land_peak = maxf(land_peak, _peak(audio.engine.out_music))
	var after_land_cold := _new_keys(before_land, Synth.cached_note_keys())
	_t.check("G1-3b Stage 2 landing drop renders audible band with zero cold Synth keys",
		after_land_cold.is_empty() and land_peak > 0.01 and land_peak <= 1.0,
		"cold=%s peak=%.4f" % [after_land_cold.slice(0, 8), land_peak])

	root.remove_child(game)
	game.free()
	MusicRows.stem_dir = _saved_stem_dir
	Audio.reset_for_tests()
	quit(_t.verdict())


func _wait_ready(audio) -> bool:
	for _i in WAIT_FRAMES:
		if audio.sound_ready:
			return true
		await process_frame
	return bool(audio.sound_ready)


func _key_set(keys: Array) -> Dictionary:
	var out := {}
	for k in keys:
		out[String(k)] = true
	return out


func _new_keys(before: Dictionary, after: Array) -> Array:
	var out: Array = []
	for k in after:
		var ks := String(k)
		if not before.has(ks):
			out.append(ks)
	return out


func _peak(buf: PackedVector2Array) -> float:
	var best := 0.0
	for s in buf:
		best = maxf(best, maxf(absf(s.x), absf(s.y)))
	return best
