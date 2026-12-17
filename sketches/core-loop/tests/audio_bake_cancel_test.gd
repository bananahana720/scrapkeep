extends SceneTree

const Game := preload("res://src/game.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const MusicEngine := preload("res://src/presentation/music_engine.gd")
const MusicRows := preload("res://src/presentation/music_rows.gd")
const Synth := preload("res://src/presentation/synth.gd")
const Audio := preload("res://src/presentation/audio.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")
const T := preload("res://tests/support/t.gd")

# A game that leaves the tree right after a bake starts abandons it instead of waiting for the
# whole bank or leaving a half-baked state; a later Audio in the same process still gets a full
# bank, and an Audio that outlives or re-enters after the cancel restarts it. Under verified ACE
# the Synth band is skipped until music switches to Synth.

var _t := T.new("audio_bake_cancel_test")
var _step := 0
var _game
var _other
var _ids: Array = []
var _saved_stem_dir := ""


func _initialize() -> void:
	_saved_stem_dir = MusicRows.stem_dir
	if not Array(DirAccess.get_files_at("res://assets/music_ace/spillway")).any(func(name: String) -> bool: return name.ends_with(".ogg")):
		AceStub.install()
	var unique := {}
	for id in Audio.sound_ids():
		unique[id] = true
	_ids = unique.keys()
	_game = _build()


func _build():
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	return game


func _missing() -> Array:
	return _ids.filter(func(id): return not SfxBank._streams.has(id))


# Start a fresh bank bake on an already-booted game so the pre-baked WAV loader is genuinely in
# flight when the very next statement removes the game from the tree.
func _kick_fresh_bank_bake(games: Array) -> void:
	Audio.reset_for_tests()
	SfxBank.reset_for_tests()
	for g in games:
		g.presentation.audio.sound_ready = false
	games[0].presentation.audio._process(0.0)


func _process(_delta: float) -> bool:
	if _game == null or _game.flow == null:
		return false
	match _step:
		0:
			_kick_fresh_bank_bake([_game])
			if not _t.check("bake in flight", Audio._bake_task >= 0, "the bake must still be running when the game leaves, or the cancel is not tested"):
				MusicRows.stem_dir = _saved_stem_dir
				quit(1)
				return false
			root.remove_child(_game)
			var baked: int = SfxBank._streams.size()
			_t.check("bake abandoned", baked < _ids.size(), "%d of %d unique ids baked when the game left the tree" % [baked, _ids.size()])
			_t.check("not marked baked", not Audio._baked and Audio._bake_task == -1 and not SfxBank.bake_cancel, "baked bit false, task cleared, cancel flag cleared")
			_game.free()
			_game = _build()
			_other = _build()
			_step = 1
		1:
			if _other.flow == null:
				return false
			_kick_fresh_bank_bake([_game, _other])
			_t.check("survivor setup: bake in flight", Audio._bake_task >= 0, "two games share one running bake")
			root.remove_child(_game)
			_game.free()
			_game = _other
			_other = null
			_step = 2
		2:
			# With pre-baked WAVs the survivor's restarted bake can complete within this frame;
			# the fault is an abandoned half-baked state (no task and missing streams).
			var missing_after_survivor := _missing()
			_t.check("FX-1 survivor restarts the bake",
				Audio._bake_task >= 0 or (Audio._baked and missing_after_survivor.is_empty()),
				"task %d, baked %s, missing %d after the survivor's frame" % [Audio._bake_task, Audio._baked, missing_after_survivor.size()])
			_kick_fresh_bank_bake([_game])
			root.remove_child(_game)
			root.add_child(_game)
			_step = 3
		3:
			# The fault is a bank left abandoned: no task and not baked (or missing streams).
			var missing_after_reentry := _missing()
			_t.check("FX-2 re-entry restarts the bake",
				Audio._bake_task >= 0 or (Audio._baked and missing_after_reentry.is_empty()),
				"task %d, baked %s, missing %d after the re-entered frame" % [Audio._bake_task, Audio._baked, missing_after_reentry.size()])
			var audio = _game.presentation.audio
			audio.bake_now()
			var missing := _missing()
			_t.check("FX-1 survivor completes", missing.is_empty() and audio.sound_ready and Audio._baked, "every id baked, sound_ready %s, missing %s" % [audio.sound_ready, missing])
			_check_playback_upgrade(audio)
			root.remove_child(_game)
			_game.free()
			_game = null
			_step = 4
			MusicRows.stem_dir = _saved_stem_dir
			quit(_t.verdict())
	return false


func _check_playback_upgrade(audio) -> void:
	if audio.bakes_ahead:
		return
	var absent := SfxBank.STINGER_BEATS.keys().filter(func(id): return not SfxBank.cached_at(id, Harmony.BOSS_STEP))
	_t.check("boss cues ready before playback", absent.is_empty(), "missing cues %s" % [absent])
	# Under verified ACE, baking ahead skips the procedural Synth band.
	Synth.clear_note_cache()
	audio.bakes_ahead = true
	audio.bake_now()
	Audio.reset_band_tasks()
	_t.check("under ACE, baking ahead skips the procedural Synth band",
		audio.ace_verified() and Synth.cached_note_keys().is_empty(),
		"verified=%s keys=%d" % [audio.ace_verified(), Synth.cached_note_keys().size()])
	# Switching music to Synth bakes the procedural band cleanly so the first bar has no cold notes.
	_game.tuning.set_option(Tuning.MUSIC_KEY, "synth")
	audio.bake_now()
	audio._process(0.0)
	Audio.reset_band_tasks()
	var warm := Synth.cached_note_keys()
	var engine := MusicEngine.new()
	engine.render(Audio.PLAY_AHEAD)
	engine.render(Harmony.BAR - Audio.PLAY_AHEAD)
	var cold := Synth.cached_note_keys().filter(func(key): return key not in warm)
	_t.check("starting playback with cached sounds has a warm first bar", not warm.is_empty() and cold.is_empty(), "warm %d, cold notes %s" % [warm.size(), cold])
