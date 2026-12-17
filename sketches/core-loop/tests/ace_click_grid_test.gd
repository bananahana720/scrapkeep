extends SceneTree

# End to end: a stand-in pack with a click on every beat from its downbeat, whose loop is not a
# whole number of bars, played through Audio. Where a click sounds, beat_offset_s() (the on-beat
# grade for hits and skills) reads within one mix block of zero: on the first pass, where the
# downbeat field places the grid, and on the passes after a wrap, where the grid starts over.
const Audio := preload("res://src/presentation/audio.gd")
const AceSequencer := preload("res://src/presentation/ace_sequencer.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const MusicEngine := preload("res://src/presentation/music_engine.gd")
const MusicRows := preload("res://src/presentation/music_rows.gd")
const LoopPack := preload("res://tests/support/loop_pack.gd")
const T := preload("res://tests/support/t.gd")

const HZ := [60, 90, 120]
const PASSES := 3
const CLICK := 0.3
# Clicks sit a beat apart; anything louder inside this is the same click's tail.
const CLICK_GAP := LoopPack.BEAT / 2


class FakeCtx:
	extends RefCounted
	var events: Node
	var player = null
	var run = RefCounted.new()
	var flow = null
	var spawner = null
	var calm = false


var _t := T.new("ace_click_grid_test")


func _initialize() -> void:
	var stem_dir := MusicRows.stem_dir
	MusicRows.stem_dir = ""
	var path := LoopPack.write("ace_click_grid_pack")
	for hz in HZ:
		_play(path, hz)
	MusicRows.stem_dir = stem_dir
	quit(_t.verdict())


func _play(path: String, hz: int) -> void:
	var events := GameEvents.new()
	var ctx := FakeCtx.new()
	ctx.events = events
	var audio := Audio.new()
	audio.setup(ctx)
	audio.sound_ready = true
	audio.live_output = false
	# Settles what setup() queued for the flow, which would otherwise stop the pack on its first block.
	audio.advance_music(0)
	audio.engine.cancel_pending()
	audio.engine.schedule_restart(audio.engine.clock, MusicEngine.PLAY)
	var seq := AceSequencer.new(path)
	_t.check("%d Hz: the stand-in pack loads" % hz, seq.ready(), seq.missing)
	if seq.ready():
		seq.clock = audio.engine.clock
		seq.start_level(seq.clock)
		audio.ace = seq
		audio.engine.grid = seq
		_listen(audio, seq, hz)
	audio.engine.grid = null
	audio.ace = null
	audio.free()
	events.free()


func _listen(audio: Node, seq: AceSequencer, hz: int) -> void:
	var block := ceili(float(LoopPack.RATE) / hz)
	var start := seq.clock
	var last_click := -LoopPack.BEAT
	var clicks := {}
	var worst := {}
	var drift := {}
	while seq.clock < start + PASSES * LoopPack.LOOP:
		audio.advance_music(block)
		var out := seq.out
		var end := seq.clock
		for i in out.size():
			var at := end - out.size() + i
			if absf(out[i].x) < CLICK or at - last_click < CLICK_GAP:
				continue
			last_click = at
			var lap := (at - start) / LoopPack.LOOP + 1
			var offset: float = audio.beat_offset_s()
			var heard_after := float(end - at) / LoopPack.RATE
			clicks[lap] = int(clicks.get(lap, 0)) + 1
			worst[lap] = maxf(float(worst.get(lap, 0.0)), absf(offset))
			drift[lap] = maxf(float(drift.get(lap, 0.0)), absf(offset - heard_after))
	var window := float(block) / LoopPack.RATE
	for lap in range(1, PASSES + 1):
		_t.check("%d Hz: pass %d, beat_offset_s reads within one mix block of zero on every click" % [hz, lap],
			int(clicks.get(lap, 0)) >= 9 and float(worst.get(lap, INF)) <= window,
			"%d clicks, worst |offset| %.1f ms, block %.1f ms, worst offset less time since the click %.2f ms" % [
				int(clicks.get(lap, 0)), float(worst.get(lap, INF)) * 1000.0, window * 1000.0, float(drift.get(lap, INF)) * 1000.0])
