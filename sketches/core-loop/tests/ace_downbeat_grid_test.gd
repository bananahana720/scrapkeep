extends SceneTree

# A clip row can name the file frame of its first downbeat. Bar 1 of the grid lands on that frame
# when the clip commits, and the grid read ahead of the commit (the pending clip) agrees. A clip
# without the field puts bar 1 at its entry, as before the field existed.
const AceSequencer := preload("res://src/presentation/ace_sequencer.gd")
const MusicRows := preload("res://src/presentation/music_rows.gd")
const LoopPack := preload("res://tests/support/loop_pack.gd")
const T := preload("res://tests/support/t.gd")

const HZ := [60, 90, 120]
const PENDING_AT := 50000

var _t := T.new("ace_downbeat_grid_test")


func _initialize() -> void:
	var stem_dir := MusicRows.stem_dir
	MusicRows.stem_dir = ""
	var marked := LoopPack.write("ace_downbeat_grid_pack")
	var plain := LoopPack.write("ace_downbeat_plain_pack", -1)
	for hz in HZ:
		_committed(marked, LoopPack.DOWNBEAT, hz)
		_committed(plain, LoopPack.ENTRY, hz)
		_pending(marked, LoopPack.DOWNBEAT, hz)
		_pending(plain, LoopPack.ENTRY, hz)
	MusicRows.stem_dir = stem_dir
	quit(_t.verdict())


# The first grid line at or after `from` for a clip whose entry plays at `start`.
static func _line(from: int, start: int, downbeat: int, unit: int) -> int:
	var zero := start + downbeat - LoopPack.ENTRY
	return zero + ceili(float(from - zero) / unit) * unit


static func _label(downbeat: int) -> String:
	return "downbeat at frame %d" % downbeat if downbeat != LoopPack.ENTRY else "no downbeat field"


func _committed(path: String, downbeat: int, hz: int) -> void:
	var seq := AceSequencer.new(path)
	_t.check("%d Hz: the stand-in pack loads" % hz, seq.ready(), seq.missing)
	if not seq.ready():
		return
	seq.start_level(0)
	var block := ceili(float(LoopPack.RATE) / hz)
	var start := -1
	var misses := 0
	var blocks := 0
	while seq.clock < LoopPack.LOOP - block:
		seq.render(block)
		for row in seq.events_log:
			if row[0] == "enter" and start < 0:
				start = int(row[1])
		if start < 0:
			continue
		blocks += 1
		if seq.next_bar() != _line(seq.clock, start, downbeat, LoopPack.BAR) \
				or seq.next_beat() != _line(seq.clock, start, downbeat, LoopPack.BEAT):
			misses += 1
	_t.check("%d Hz, %s: bar 1 and every beat land where the clip says, once it commits" % [hz, _label(downbeat)],
		blocks > 100 and misses == 0, "%d of %d blocks off" % [misses, blocks])


func _pending(path: String, downbeat: int, hz: int) -> void:
	var seq := AceSequencer.new(path)
	if not seq.ready():
		return
	seq.start_level(PENDING_AT)
	var block := ceili(float(LoopPack.RATE) / hz)
	var misses := 0
	var blocks := 0
	while seq.section == "":
		blocks += 1
		if seq.next_bar() != _line(seq.clock, PENDING_AT, downbeat, LoopPack.BAR) \
				or seq.next_beat() != _line(seq.clock, PENDING_AT, downbeat, LoopPack.BEAT):
			misses += 1
		seq.render(block)
	_t.check("%d Hz, %s: the grid read ahead of the commit agrees" % [hz, _label(downbeat)],
		blocks > 10 and misses == 0, "%d of %d blocks off" % [misses, blocks])
