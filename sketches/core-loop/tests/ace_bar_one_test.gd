extends SceneTree

# A clip's bar 1 is its downbeat, which can sit after its entry. A build re-entered at a later bar
# and a section that keeps the band's place in the bar count from bar 1, so the band's bar lines
# stay on the music's: the re-entered build puts a bar line on the frame it starts on, and a kept
# switch mid-bar leaves the band's bar lines where they were. A clip without the field counts from
# its entry, as before. Mixed path, at 60, 90 and 120 Hz, inside the clip's first pass (the loop
# pack's loop is no whole number of bars, so a wrap moves the grid on purpose).
const AceSequencer := preload("res://src/presentation/ace_sequencer.gd")
const MusicRows := preload("res://src/presentation/music_rows.gd")
const LoopPack := preload("res://tests/support/loop_pack.gd")
const T := preload("res://tests/support/t.gd")

const REENTER_BAR := 2

var _t := T.new("ace_bar_one_test")


func _initialize() -> void:
	var stem_dir := MusicRows.stem_dir
	MusicRows.stem_dir = ""
	var marked := _write("ace_bar_one_pack", LoopPack.DOWNBEAT)
	var plain := _write("ace_bar_one_plain_pack", -1)
	for hz in [60, 90, 120]:
		_reentry(marked, hz, "a downbeat after the entry")
		_reentry(plain, hz, "no downbeat field")
		_kept(marked, hz, "a downbeat after the entry")
		_kept(plain, hz, "no downbeat field")
	MusicRows.stem_dir = stem_dir
	quit(_t.verdict())


# The loop pack, with a build that re-enters at a later bar and a section that keeps the band's
# place in the bar, both on the pack's one clip.
func _write(dir: String, downbeat: int) -> String:
	var path := LoopPack.write(dir, downbeat)
	var pack: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	pack["sections"]["build"] = {"clip": "main", "enter": "bar", "phase": "start", "profile": "full", "reenter_bar": REENTER_BAR}
	pack["sections"]["keep"] = {"clip": "main", "enter": "beat", "phase": "keep", "profile": "full"}
	var out := FileAccess.open(path, FileAccess.WRITE)
	out.store_string(JSON.stringify(pack, " "))
	out.close()
	return path


func _band(path: String, hz: int) -> AceSequencer:
	var seq := AceSequencer.new(path)
	_t.check("the stand-in pack loads", seq.ready(), seq.missing)
	seq.start_level(0)
	_until(seq, hz, func(): return seq.section == "main")
	_step(seq, hz, 777)
	return seq


func _reentry(path: String, hz: int, label: String) -> void:
	var seq := _band(path, hz)
	var at: int = seq.next_bar()
	seq.built = true
	seq._schedule("build", at)
	_until(seq, hz, _entered.bind(seq, "build"))
	var off := posmod(at - seq.origin, LoopPack.BAR)
	_t.check("%d Hz, %s: a build re-entered at bar %d puts a bar line on the frame it starts on" % [hz, label, REENTER_BAR],
		seq.clock >= at and off == 0, "%d frames off the bar" % off)


func _kept(path: String, hz: int, label: String) -> void:
	var seq := _band(path, hz)
	var origin := seq.origin
	var at: int = seq.next_bar() + 2 * LoopPack.BEAT
	seq._schedule("keep", at)
	_until(seq, hz, _entered.bind(seq, "keep"))
	var moved := posmod(seq.origin - origin, LoopPack.BAR)
	_t.check("%d Hz, %s: a kept switch on beat 3 leaves the band's bar lines where they were" % [hz, label],
		seq.clock >= at and moved == 0, "bar lines moved %d frames" % moved)


# Whether the band has entered the section named (one on the same clip may take its name over at
# once).
func _entered(seq: AceSequencer, name: String) -> bool:
	return seq.events_log.any(func(e: Array) -> bool: return e[0] == "enter" and e[2] == name)


func _until(seq: AceSequencer, hz: int, done: Callable) -> void:
	var block := ceili(float(LoopPack.RATE) / hz)
	var until := seq.clock + 4 * LoopPack.BAR
	while not done.call() and seq.clock < until:
		seq.render(block)


func _step(seq: AceSequencer, hz: int, frames: int) -> void:
	var block := ceili(float(LoopPack.RATE) / hz)
	var until := seq.clock + frames
	while seq.clock < until:
		seq.render(mini(block, until - seq.clock))
