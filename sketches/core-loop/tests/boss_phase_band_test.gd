extends SceneTree

const Game := preload("res://src/game.gd")
const Audio := preload("res://src/presentation/audio.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const MusicRows := preload("res://src/presentation/music_rows.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const LeadIn := preload("res://tests/support/lead_in_packs.gd")
const T := preload("res://tests/support/t.gd")

# Brindle's band moves to a heavier anthem at his phase changes: the heavy one at phase 2 on the
# next downbeat, the heavier one at phase 3 after the hype drop's two-second riser. The pack
# playing keeps playing until the new one enters and then fades, so the band never falls silent.
# Phase 4 names the heavier anthem again, and it carries on without starting over. Only the
# restart is skipped: the hype riser still rises into the drop, the phase clash lands on it, and
# the Mind's finale still books its key lift.
#
# The riser belongs to a last pack with no written build of its own, so Brindle's and the Mind's
# packs are stood in by chirp packs with no build (tests/support/lead_in_packs.gd). Driven through
# the real seams (flow.enter_boss, boss.jump_to_phase) and the real mix (audio.advance_music), one
# frame's worth of samples at a time at 60, 90 and 120 Hz: this proves gaps and timing, never how
# the packs sound.

const SILENT := 0.0001
const MAX_GAP_MS := 30.0
const HOLD_S := 5.0

var t := T.new("boss_phase_band_test")
var _audio


class FakeAudioCtx:
	extends RefCounted
	var events: Node


# The real audio node with a band that reports one pack playing and records restarts.
class KeptBand:
	extends Audio
	var restarted: Array = []
	func keep(id: String) -> void:
		_ace_from = MusicRows.resolve_manifest(MusicRows.take_manifest(id))
	func ace_wanted() -> bool:
		return true
	func ace_playing() -> bool:
		return true
	func _ace_named(id: String, at: int, _boss := false, _won := true, _start := 0) -> Dictionary:
		restarted.append([id, at])
		return {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	LeadIn.install()
	for id in ["anthem-brindle", "anthem-brindle-heavy", "anthem-brindle-heavier", "anthem-mind-heavier"]:
		LeadIn.stand_in(id, 0)
	for hz in [60, 90, 120]:
		await _fight(hz)
	_kept_finale()
	LeadIn.uninstall()
	quit(t.verdict())


# The Mind's finale anthem is already playing when its last phase names it again.
func _kept_finale() -> void:
	var events := GameEvents.new()
	root.add_child(events)
	var ctx := FakeAudioCtx.new()
	ctx.events = events
	var band := KeptBand.new()
	root.add_child(band)
	band.setup(ctx)
	band.sound_ready = true
	band.pack_available = func(_id: String): return true
	band.engine.force_track("mind", 0, "1", true)
	band.keep("anthem-mind-heavier")
	var mark: int = band.cue_log_total
	var plan: Dictionary = band.phase_music(4)
	var cues: Array = band.cues_since(mark)
	var lift := cues.filter(func(c): return c[0] == "boss_phase_music" and c[1] == "mind_finale_lift")
	var riser := cues.filter(func(c): return c[0] == "boss_phase_music" and c[1] == "hype_drop")
	t.check("the Mind's kept finale skips only the restart", band.restarted.is_empty() and plan.get("track", "") == "anthem-mind-heavier" and not riser.is_empty() and not lift.is_empty() and int(lift[0][3]) == int(plan.get("at", -1)),
		"restarted %s, plan %s, cues %s" % [str(band.restarted), str(plan), str(cues)])
	band.free()
	events.free()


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
	_audio.advance_music(0)
	game.flow.enter_stage(2, Vector3.ZERO, false)
	_audio.advance_music(0)
	game.run.mass = 100.0
	game.flow.enter_boss(Vector3.ZERO)
	_audio.advance_music(0)
	game.boss.set_physics_process(false)
	var frame := int(44100.0 / hz)
	_hold(frame, 3.0)
	t.check("%d Hz: the arena plays Brindle's anthem" % hz, _pack() == "anthem-brindle", _pack())
	for step in [[2, "anthem-brindle-heavy"], [3, "anthem-brindle-heavier"]]:
		var old: Array = _audio.ace.voices.duplicate()
		game.boss.jump_to_phase(step[0])
		_audio.advance_music(0)
		var gap := _hold(frame, HOLD_S)
		t.check("%d Hz: phase %d moves the band to %s" % [hz, step[0], step[1]], _pack() == step[1], _pack())
		t.check("%d Hz: the band never falls silent through phase %d" % [hz, step[0]], gap <= MAX_GAP_MS, "longest silence %.0f ms" % gap)
		var still := old.filter(func(v): return v.gain > 0.0)
		t.check("%d Hz: the old anthem has faded out once the new one plays" % hz, not old.is_empty() and still.is_empty(), "%d of %d old stems still sound" % [still.size(), old.size()])
	var ace = _audio.ace
	var drums = _stem(ace, "drums")
	var from_pos: int = drums.pos if drums != null else -1
	var from_clock: int = ace.clock
	var mark: int = _audio.cue_log_total
	var jumped: int = _audio.engine.clock
	game.boss.jump_to_phase(4)
	_audio.advance_music(0)
	var gap := _hold(frame, HOLD_S)
	var cues: Array = _audio.cues_since(mark)
	var riser := cues.filter(func(c): return c[0] == "boss_phase_music" and c[1] == "hype_drop")
	var drop := cues.filter(func(c): return c[0] == "boss_phase_music" and c[1] == "anthem-brindle-heavier")
	var clash := cues.filter(func(c): return c[0] == "boss_phase_changed")
	var lead := roundi(SfxBank.HYPE_DROP_LEAD_SECONDS * 44100.0)
	t.check("%d Hz: phase 4's hype riser rises into its drop" % hz, not riser.is_empty() and not drop.is_empty() and int(drop[0][3]) - int(riser[0][3]) == lead and int(riser[0][3]) >= jumped,
		"riser %s, drop %s" % [str(riser), str(drop)])
	t.check("%d Hz: phase 4's clash lands on the drop" % hz, not clash.is_empty() and not drop.is_empty() and int(clash[0][3]) == int(drop[0][3]), "clash %s, drop %s" % [str(clash), str(drop)])
	t.check("%d Hz: phase 4 keeps the heavier anthem" % hz, _pack() == "anthem-brindle-heavier", _pack())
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
		_audio.advance_music(frames)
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
	return String(_audio.music_state()["pack"])
