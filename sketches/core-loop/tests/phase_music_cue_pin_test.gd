extends SceneTree

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const MusicRows := preload("res://src/presentation/music_rows.gd")
const TuneMoments := preload("res://src/presentation/tune_moments.gd")
const LeadIn := preload("res://tests/support/lead_in_packs.gd")
const T := preload("res://tests/support/t.gd")

# The music cues of Admiral Brindle's phases 1 to 3 and Gate Crane No. 14's phases 1 to 2 on packs
# with no written build, pinned cue for cue: every pack, riser, drop and phase hit, and the frame it
# lands on. A pack with no build plays as it did before packs could carry one, so these must not
# move. Each fight's packs are stood in by chirp packs with no build (tests/support/lead_in_packs.gd),
# so the pin holds whatever the shipped packs carry. Driven through the real seams
# (flow.enter_boss, boss.jump_to_phase, the miniboss's spawn and phase events) and the real mix
# (audio.advance_music), one frame's worth of samples at a time at 60, 90 and 120 Hz, from a clock
# the test owns before the audio node runs a frame.

const KINDS := ["boss_arena_entered", "boss_phase_music", "boss_phase_changed", "tune_moment", "fight_phase_changed"]
const HOLD_S := 5.0

# [packs after each phase, cues as [kind, sound, grid, frames from the fight's start, pitch]].
const BRINDLE := [["anthem-brindle", "anthem-brindle-heavy", "anthem-brindle-heavier"], [
	["boss_arena_entered", "restart", "beat", 441, 1.0],
	["boss_phase_music", "anthem-brindle-heavy", "bar", 132741, 1.0],
	["boss_phase_changed", "boss_phase", "beat", 132741, 1.0],
	["boss_phase_music", "hype_drop", "beat", 362061, 1.0],
	["boss_phase_music", "anthem-brindle-heavier", "bar", 450261, 1.0],
	["boss_phase_changed", "boss_phase", "beat", 450261, 1.0],
]]
# A miniboss arrives mid-stage, on whatever beat the stage's band has reached, so Gate Crane's
# cues count frames from the engine's next bar at the spawn and at the phase change.
const GATE_CRANE := [["anthem-gate-crane", "anthem-gate-crane-dancehall"], [
	["tune_moment", "anthem-gate-crane", "bar", 0, 1.0],
	["tune_moment", "anthem-gate-crane-dancehall", "bar", 0, 1.0],
]]

var t := T.new("phase_music_cue_pin_test")
var _audio


func _initialize() -> void:
	LeadIn.install()
	for id in BRINDLE[0] + GATE_CRANE[0]:
		LeadIn.stand_in(id, 0)
	_run.call_deferred()


func _run() -> void:
	for hz in [60, 90, 120]:
		var brindle := await _brindle(hz)
		t.check("%d Hz: Brindle's phases 1 to 3 cue as they always have" % hz, brindle == BRINDLE, "got %s" % str(brindle))
		var crane := await _gate_crane(hz)
		t.check("%d Hz: Gate Crane No. 14's phases 1 to 2 cue as they always have" % hz, crane == GATE_CRANE, "got %s" % str(crane))
	LeadIn.uninstall()
	quit(t.verdict())


func _brindle(hz: int) -> Array:
	var game := await _game()
	var frame := int(44100.0 / hz)
	var start: int = _audio.engine.clock
	var mark: int = _audio.cue_log_total
	game.flow.enter_boss(Vector3.ZERO)
	_audio.advance_music(0)
	game.boss.set_physics_process(false)
	_hold(frame, 3.0)
	var packs := [_pack()]
	for phase in [2, 3]:
		game.boss.jump_to_phase(phase)
		_audio.advance_music(0)
		_hold(frame, HOLD_S)
		packs.append(_pack())
	var cues := _cues(mark, start)
	game.queue_free()
	await process_frame
	return [packs, cues]


func _gate_crane(hz: int) -> Array:
	var game := await _game()
	var frame := int(44100.0 / hz)
	_hold(frame, 3.0)
	var cues: Array = []
	var mark: int = _audio.cue_log_total
	var bar: int = _audio.engine.next_bar()
	var crane := Node3D.new()
	game.add_child(crane)
	game.events.enemy_spawned.emit(crane, "rogue_crane")
	_audio.advance_music(0)
	cues.append_array(_cues(mark, bar))
	_hold(frame, HOLD_S)
	var packs := [_pack()]
	mark = _audio.cue_log_total
	bar = _audio.engine.next_bar()
	game.events.fight_phase_changed.emit("rogue_crane", 2, 2)
	_audio.advance_music(0)
	cues.append_array(_cues(mark, bar))
	_hold(frame, HOLD_S)
	packs.append(_pack())
	game.queue_free()
	await process_frame
	return [packs, cues]


# The game, with its audio node driven by the test alone from the start: no real-time frame runs
# the mix, so the band's grid starts where the test's clock does every run. Which tunes are on disk
# is asked of this run's tree, never answered from an earlier test's.
func _game() -> Node:
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	_audio = game.presentation.audio
	_audio.set_process(false)
	_audio.tune_available = func(id: String) -> bool: return TuneMoments.TUNES.has(id) and MusicRows.pack_on_disk(TuneMoments.manifest_of(id))
	await process_frame
	_audio.bake_now()
	game.ctx.calm = true
	Harness.start_run(game)
	_audio.advance_music(0)
	game.flow.enter_stage(2, Vector3.ZERO, false)
	_audio.advance_music(0)
	game.run.mass = 100.0
	return game


func _cues(mark: int, from: int) -> Array:
	var out: Array = []
	for c in _audio.cues_since(mark):
		if String(c[0]) in KINDS:
			out.append([c[0], c[1], c[2], int(c[3]) - from if int(c[3]) >= 0 else -1, snappedf(float(c[4]), 0.0001)])
	return out


func _hold(frame: int, seconds: float) -> void:
	var until: int = _audio.engine.clock + roundi(44100.0 * seconds)
	while _audio.engine.clock < until:
		_audio.advance_music(mini(frame, until - _audio.engine.clock))


func _pack() -> String:
	return String(_audio.music_state()["pack"])
