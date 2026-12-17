extends SceneTree

# A clip row can name the file frame of its first downbeat. Bar 1 of the grid lands on that frame
# when the clip commits, and the grid read ahead of the commit (the pending clip) agrees: its beats
# run on the clip's grid, and it has no bars before the frame it starts on. A clip without the
# field puts bar 1 at its entry, as before the field existed. Mixed and native paths.
const AceSequencer := preload("res://src/presentation/ace_sequencer.gd")
const MusicRows := preload("res://src/presentation/music_rows.gd")
const LoopPack := preload("res://tests/support/loop_pack.gd")
const T := preload("res://tests/support/t.gd")

const HZ := [60, 90, 120]
# The mixed path renders the stems; the native path (the live game) only steps them.
const PATHS := {"mixed": false, "native": true}
const PENDING_AT := 50000

var _t := T.new("ace_downbeat_grid_test")


static func _step(seq: AceSequencer, block: int) -> void:
	if seq.native_mode:
		seq.step_native(block)
	else:
		seq.render(block)


func _initialize() -> void:
	var stem_dir := MusicRows.stem_dir
	MusicRows.stem_dir = ""
	var marked := LoopPack.write("ace_downbeat_grid_pack")
	var plain := LoopPack.write("ace_downbeat_plain_pack", -1)
	for way in PATHS:
		for hz in HZ:
			_committed(marked, LoopPack.DOWNBEAT, way, hz)
			_committed(plain, LoopPack.ENTRY, way, hz)
			_pending(marked, LoopPack.DOWNBEAT, way, hz)
			_pending(plain, LoopPack.ENTRY, way, hz)
	MusicRows.stem_dir = stem_dir
	quit(_t.verdict())


# The first grid line at or after `from` for a clip whose entry plays at `start`.
static func _line(from: int, start: int, downbeat: int, unit: int) -> int:
	var zero := start + downbeat - LoopPack.ENTRY
	return zero + ceili(float(from - zero) / unit) * unit


static func _label(downbeat: int) -> String:
	return "downbeat at frame %d" % downbeat if downbeat != LoopPack.ENTRY else "no downbeat field"


func _committed(path: String, downbeat: int, way: String, hz: int) -> void:
	var at := "%s, %d Hz" % [way, hz]
	var seq := AceSequencer.new(path)
	seq.native_mode = PATHS[way]
	_t.check("%s: the stand-in pack loads" % at, seq.ready(), seq.missing)
	if not seq.ready():
		return
	seq.start_level(0)
	var block := ceili(float(LoopPack.RATE) / hz)
	var start := -1
	var misses := 0
	var blocks := 0
	while seq.clock < LoopPack.LOOP - block:
		_step(seq, block)
		for row in seq.events_log:
			if row[0] == "enter" and start < 0:
				start = int(row[1])
		if start < 0:
			continue
		blocks += 1
		if seq.next_bar() != _line(seq.clock, start, downbeat, LoopPack.BAR) \
				or seq.next_beat() != _line(seq.clock, start, downbeat, LoopPack.BEAT):
			misses += 1
	_t.check("%s, %s: bar 1 and every beat land where the clip says, once it commits" % [at, _label(downbeat)],
		blocks > 100 and misses == 0, "%d of %d blocks off" % [misses, blocks])


func _pending(path: String, downbeat: int, way: String, hz: int) -> void:
	var at := "%s, %d Hz" % [way, hz]
	var seq := AceSequencer.new(path)
	seq.native_mode = PATHS[way]
	if not seq.ready():
		return
	seq.start_level(PENDING_AT)
	var block := ceili(float(LoopPack.RATE) / hz)
	var misses := 0
	var blocks := 0
	while seq.section == "":
		blocks += 1
		if seq.next_bar() != _line(maxi(seq.clock, PENDING_AT), PENDING_AT, downbeat, LoopPack.BAR) \
				or seq.next_beat() != _line(seq.clock, PENDING_AT, downbeat, LoopPack.BEAT):
			misses += 1
		_step(seq, block)
	_t.check("%s, %s: the grid read ahead of the commit agrees" % [at, _label(downbeat)],
		blocks > 10 and misses == 0, "%d of %d blocks off" % [misses, blocks])
