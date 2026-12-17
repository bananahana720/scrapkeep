# smoke: solo timeout=120s
extends SceneTree

# Regression guard: switching from verified ACE to Synth while setup()'s SFX-only
# bank bake is still in flight and calling bake_now() must finish MusicEngine.prepare_jobs()
# before returning, and must not strand _opening_task without prepare_jobs() if music
# toggles ACE -> Synth -> ACE during boot. Without this, Stage 1 Synth music hits cold
# lead/drum/chord synthesis (30-35 ms/frame) on the main thread and underruns at 60 Hz.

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


class DrawnAudio extends Audio:
	func _drawn_with_workers() -> bool:
		return true


var _t := T.new("audio_bake_now_synth_prepare_test")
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

	await _check_ace_to_synth_bake_now(game)
	await _check_ace_synth_ace_toggle(game)

	root.remove_child(game)
	game.free()
	MusicRows.stem_dir = _saved_stem_dir
	Audio.reset_for_tests()
	quit(_t.verdict())


func _check_ace_to_synth_bake_now(game) -> void:
	game.tuning.set_option(Tuning.MUSIC_KEY, "ace")
	Audio.reset_for_tests()
	SfxBank.reset_for_tests()
	Synth.clear_note_cache()

	# setup() under verified ACE with bakes_ahead starts a 4-worker SFX-only bank task.
	var drawn := DrawnAudio.new()
	drawn.setup(game.ctx)
	root.add_child(drawn)
	var ace_at_setup := bool(drawn.ace_verified())

	# Switch to Synth on the same frame while that SFX-only bank task is still in flight.
	game.tuning.set_option(Tuning.MUSIC_KEY, "synth")
	drawn.bake_now()

	var missing_prepare := MusicEngine.prepare_jobs().size()
	var missing_leads: Array[String] = []
	for midi in range(60, 87):
		var key := "lead:%d" % midi
		if not Synth.has_note(key):
			missing_leads.append(key)
	var missing_drums: Array[String] = []
	for drum in Synth.DRUMS:
		var key := "drum:" + String(drum)
		if not Synth.has_note(key):
			missing_drums.append(key)
	var missing_prog: Array[String] = []
	for chord in Harmony.PROGRESSION:
		var v := str(chord["voicing"])
		if not Synth.has_note("chord:" + v):
			missing_prog.append("chord:" + v)
		if not Synth.has_note("pad:" + v):
			missing_prog.append("pad:" + v)
	_t.check("bake_now after ACE-to-Synth switch prepares MusicEngine synchronously",
		ace_at_setup and drawn.sound_ready and MusicEngine.is_prepared() and missing_prepare == 0
		and missing_leads.is_empty() and missing_drums.is_empty() and missing_prog.is_empty(),
		"ace_at_setup=%s ready=%s prep_left=%d leads=%s drums=%s prog=%s" % [
			ace_at_setup, drawn.sound_ready, missing_prepare,
			missing_leads.slice(0, 6), missing_drums, missing_prog.slice(0, 4)])

	# Wait for opening/rest band tasks, then drive 8 full Stage 1 bars and verify zero cold Synth keys.
	Audio.reset_band_tasks()
	var before := _key_set(Synth.cached_note_keys())
	var engine := MusicEngine.new()
	engine.force_track("level", 0)
	engine.set_pressure(0.9)
	for _bar in 8:
		engine.render(engine.bar_len())
	var cold := _new_keys(before, Synth.cached_note_keys())
	_t.check("Stage 1 Synth band renders 8 full bars with zero cold Synth keys",
		cold.is_empty(), "cold=%s" % [cold.slice(0, 8)])

	root.remove_child(drawn)
	drawn.free()
	Audio.reset_for_tests()


func _check_ace_synth_ace_toggle(game) -> void:
	game.tuning.set_option(Tuning.MUSIC_KEY, "ace")
	Audio.reset_for_tests()
	SfxBank.reset_for_tests()
	Synth.clear_note_cache()

	var drawn := DrawnAudio.new()
	drawn.setup(game.ctx)
	root.add_child(drawn)

	# Briefly toggle to Synth while the SFX-only bank task is running, then return to ACE.
	# Two process_frame awaits ensure drawn._process() runs once while Synth is selected.
	game.tuning.set_option(Tuning.MUSIC_KEY, "synth")
	await process_frame
	await process_frame
	game.tuning.set_option(Tuning.MUSIC_KEY, "ace")
	drawn.bake_now()
	Audio.reset_band_tasks()

	_t.check("ACE->Synth->ACE boot toggle still leaves MusicEngine prepared after band tasks settle",
		drawn.sound_ready and MusicEngine.is_prepared(),
		"ready=%s prep_left=%d" % [drawn.sound_ready, MusicEngine.prepare_jobs().size()])

	root.remove_child(drawn)
	drawn.free()
	Audio.reset_for_tests()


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
