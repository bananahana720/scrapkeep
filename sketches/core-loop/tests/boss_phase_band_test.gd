extends SceneTree

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")
const T := preload("res://tests/support/t.gd")

# Brindle's band moves to a heavier anthem at his phase changes: the heavy one at phase 2 on the
# next downbeat, the heavier one at phase 3 after the hype drop's two-second riser. The pack
# playing keeps playing until the new one enters and then fades, so the band never falls silent.
# Phase 4 names the heavier anthem again, and it carries on without starting over.
#
# Driven through the real seams (flow.enter_boss, boss.jump_to_phase) and the real mix
# (audio._pump), one frame's worth of samples at a time at 60, 90 and 120 Hz. The Oggs are
# gitignored, so a cloud checkout plays the stub tone tree: this proves gaps and timing, never
# how the packs sound.

const SILENT := 0.0001
const MAX_GAP_MS := 30.0
const HOLD_S := 5.0

var t := T.new("boss_phase_band_test")
var _audio


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not Array(DirAccess.get_files_at("res://assets/music_ace/anthem_brindle")).any(func(name): return name.ends_with(".ogg")):
		AceStub.install()
	for hz in [60, 90, 120]:
		await _fight(hz)
	quit(t.verdict())


func _fight(hz: int) -> void:
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	await process_frame
	_audio = game.presentation.audio
	_audio.bake_now()
	_audio.set_process(false)
	game.ctx.calm = true
	Harness.start_run(game)
	_audio._flush_flow()
	game.flow.enter_stage(2, Vector3.ZERO, false)
	_audio._flush_flow()
	game.run.mass = 100.0
	game.flow.enter_boss(Vector3.ZERO)
	_audio._flush_flow()
	game.boss.set_physics_process(false)
	var frame := int(44100.0 / hz)
	_hold(frame, 3.0)
	t.check("%d Hz: the arena plays Brindle's anthem" % hz, _pack() == "anthem_brindle", _pack())
	for step in [[2, "anthem_brindle_heavy"], [3, "anthem_brindle_heavier"]]:
		var old: Array = _audio.ace.voices.duplicate()
		game.boss.jump_to_phase(step[0])
		_audio._flush_flow()
		var gap := _hold(frame, HOLD_S)
		t.check("%d Hz: phase %d moves the band to %s" % [hz, step[0], step[1]], _pack() == step[1], _pack())
		t.check("%d Hz: the band never falls silent through phase %d" % [hz, step[0]], gap <= MAX_GAP_MS, "longest silence %.0f ms" % gap)
		var still := old.filter(func(v): return v.gain > 0.0)
		t.check("%d Hz: the old anthem has faded out once the new one plays" % hz, not old.is_empty() and still.is_empty(), "%d of %d old stems still sound" % [still.size(), old.size()])
	var ace = _audio.ace
	var drums = _stem(ace, "drums")
	var from_pos: int = drums.pos if drums != null else -1
	var from_clock: int = ace.clock
	game.boss.jump_to_phase(4)
	_audio._flush_flow()
	var gap := _hold(frame, HOLD_S)
	t.check("%d Hz: phase 4 keeps the heavier anthem" % hz, _pack() == "anthem_brindle_heavier", _pack())
	t.check("%d Hz: the band never falls silent through phase 4" % hz, gap <= MAX_GAP_MS, "longest silence %.0f ms" % gap)
	var expected: int = from_pos + ace.clock - from_clock
	if drums != null and drums.loop and expected >= drums.count:
		expected = drums.loop_offset + expected - drums.count
	t.check("%d Hz: the heavier anthem carries on from where it was" % hz, drums != null and _audio.ace == ace and _stem(ace, "drums") == drums and drums.pos == expected,
		"drums at %d, %d if it had carried on" % [drums.pos if drums != null else -1, expected])
	game.queue_free()
	await process_frame


# Pumps the mix one frame at a time and returns the longest silent stretch of the band in ms.
func _hold(frame: int, seconds: float) -> float:
	var until: int = _audio.engine.clock + roundi(44100.0 * seconds)
	var run := 0
	var longest := 0
	while _audio.engine.clock < until:
		var frames := mini(frame, until - _audio.engine.clock)
		_audio._pump(frames)
		var peak := 0.0
		for s in _audio.out_music:
			peak = maxf(peak, maxf(absf(s.x), absf(s.y)))
		run = run + frames if peak < SILENT else 0
		longest = maxi(longest, run)
	return longest * 1000.0 / 44100.0


func _stem(ace, stem: String):
	for v in ace.voices:
		if v.stem == stem:
			return v
	return null


func _pack() -> String:
	return String(_audio._ace_from).get_base_dir().get_file() if _audio.ace_playing() else ""
