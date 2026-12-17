extends SceneTree

# A looping clip that is not a whole number of bars (a radio take at its true tempo): when the
# playing clip's stems wrap back to loop_offset, the grid starts over with them, so it reads the
# same at loop_offset + t on every pass. Read at the render clock, at a heard clock a queue behind
# it, and through next_bar, on the mixed path and the native one. A pack fading out that wraps on
# its way out moves nothing.
const AceSequencer := preload("res://src/presentation/ace_sequencer.gd")
const MusicRows := preload("res://src/presentation/music_rows.gd")
const LoopPack := preload("res://tests/support/loop_pack.gd")
const T := preload("res://tests/support/t.gd")

const HZ := [60, 90, 120]
# The mixed path renders the stems; the native path (the live game) only steps them.
const PATHS := {"mixed": false, "native": true}
const PASSES := 4
const HEARD_LAG := AceSequencer.QUEUE_TARGET

var _t := T.new("ace_wrap_grid_test")


static func _step(seq: AceSequencer, block: int) -> void:
	if seq.native_mode:
		seq.step_native(block)
	else:
		seq.render(block)


func _initialize() -> void:
	var stem_dir := MusicRows.stem_dir
	MusicRows.stem_dir = ""
	var path := LoopPack.write("ace_wrap_grid_pack", -1)
	_t.check("the stand-in loop is not a whole number of bars", LoopPack.LOOP % LoopPack.BAR != 0, str(LoopPack.LOOP))
	for way in PATHS:
		for hz in HZ:
			_passes(path, hz, way)
			_fading_wrap(path, hz, way)
	MusicRows.stem_dir = stem_dir
	quit(_t.verdict())


static func _block(hz: int) -> int:
	return ceili(float(LoopPack.RATE) / hz)


static func _entered(seq: AceSequencer) -> int:
	for row in seq.events_log:
		if row[0] == "enter":
			return int(row[1])
	return -1


# Frames by which the grid at `at` misreads the bar against the audio heard there.
static func _miss(seq: AceSequencer, at: int, start: int) -> int:
	var heard := posmod(at - seq.origin_at(at), LoopPack.BAR)
	var music := posmod(LoopPack.file_pos(at, start) - LoopPack.ENTRY, LoopPack.BAR)
	var d := posmod(heard - music, LoopPack.BAR)
	return mini(d, LoopPack.BAR - d)


func _passes(path: String, hz: int, way: String) -> void:
	var seq := AceSequencer.new(path)
	seq.native_mode = PATHS[way]
	_t.check("%s, %d Hz: the stand-in pack loads" % [way, hz], seq.ready(), seq.missing)
	if not seq.ready():
		return
	seq.start_level(0)
	var block := _block(hz)
	var start := -1
	var worst := {}
	var checked := {}
	while start < 0 or seq.clock < start + PASSES * LoopPack.LOOP:
		_step(seq, block)
		if start < 0:
			start = _entered(seq)
			if start < 0:
				continue
		var c := seq.clock
		var lap := (c - start) / LoopPack.LOOP + 1
		var v: AceSequencer.Voice = seq.voices[0]
		var miss := maxi(absi(v.pos - LoopPack.file_pos(c, start)), _miss(seq, c, start))
		if c - HEARD_LAG >= start:
			miss = maxi(miss, _miss(seq, c - HEARD_LAG, start))
		var bar_at := seq.next_bar()
		if bar_at - c < LoopPack.COUNT - v.pos:
			var d := posmod(LoopPack.file_pos(bar_at, start) - LoopPack.ENTRY, LoopPack.BAR)
			miss = maxi(miss, mini(d, LoopPack.BAR - d))
		worst[lap] = maxi(int(worst.get(lap, 0)), miss)
		checked[lap] = int(checked.get(lap, 0)) + 1
	for lap in range(1, PASSES + 1):
		_t.check("%s, %d Hz: pass %d reads the grid the first pass read" % [way, hz, lap],
			int(checked.get(lap, 0)) > 100 and int(worst.get(lap, -1)) == 0,
			"%d blocks, worst %d frames off" % [int(checked.get(lap, 0)), int(worst.get(lap, -1))])


# The same pack starts over while its old stems fade out over a long ramp and wrap on the way out:
# only the stems that play move the grid.
func _fading_wrap(path: String, hz: int, way: String) -> void:
	var seq := AceSequencer.new(path)
	seq.native_mode = PATHS[way]
	if not seq.ready():
		return
	seq.start_level(0)
	var block := _block(hz)
	while _entered(seq) < 0:
		_step(seq, block)
	var first := _entered(seq)
	while seq.clock < first + LoopPack.LOOP - 5000:
		_step(seq, block)
	seq.stop(20000)
	seq.events_log.clear()
	seq.start_level(seq.clock)
	var start := -1
	var worst := 0
	var fading_wrapped := false
	while start < 0 or seq.clock < start + 2 * LoopPack.LOOP:
		var was := {}
		for v: AceSequencer.Voice in seq.fading:
			was[v] = v.pos
		_step(seq, block)
		for v: AceSequencer.Voice in seq.fading:
			if was.has(v) and v.pos < int(was[v]) and v.gain > 0.0:
				fading_wrapped = true
		if start < 0:
			start = _entered(seq)
			if start < 0:
				continue
		worst = maxi(worst, _miss(seq, seq.clock, start))
	_t.check("%s, %d Hz: the old stems wrapped while still fading out" % [way, hz], fading_wrapped)
	_t.check("%s, %d Hz: their wrap leaves the playing pack's grid alone" % [way, hz], worst == 0, "worst %d frames off" % worst)
