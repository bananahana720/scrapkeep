extends SceneTree

# A clip's bar 1 is its downbeat, which can sit after its entry. A build re-entered at a later bar
# and a section that keeps the band's place in the bar count from bar 1, so the band's bar lines
# stay on the music's: the build re-entered after a drop puts a bar line on the frame it starts on,
# and travel kept on a beat leaves the band's bar lines where they were. A clip without the field
# counts from its entry, as before. Mixed path, at 60, 90 and 120 Hz.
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


# The loop pack as a stage pack: calm, travel kept on the beat, a one-bar pivot into a build that
# re-enters at bar 2, and a one-bar drop. Travel and the build play a second copy of the clip, so
# no switch to them carries on the clip already playing.
func _write(dir: String, downbeat: int) -> String:
	var path := LoopPack.write(dir, downbeat)
	var pack: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	pack["flat"] = false
	pack["clips"]["alt"] = pack["clips"]["main"].duplicate(true)
	pack["sections"] = {
		"calm": {"clip": "main", "enter": "bar", "phase": "start", "profile": "full"},
		"travel": {"clip": "alt", "enter": "beat", "phase": "keep", "profile": "full"},
		"pivot": {"clip": "main", "enter": "bar", "phase": "start", "profile": "full", "bars": 1, "then": "build"},
		"build": {"clip": "alt", "enter": "bar", "phase": "start", "profile": "full", "reenter_bar": REENTER_BAR},
		"drop": {"clip": "main", "enter": "contact", "phase": "start", "profile": "full", "bars": 1, "then": "follow"},
	}
	var out := FileAccess.open(path, FileAccess.WRITE)
	out.store_string(JSON.stringify(pack, " "))
	out.close()
	return path


func _band(path: String, hz: int) -> AceSequencer:
	var seq := AceSequencer.new(path)
	_t.check("the stand-in pack loads", seq.ready(), seq.missing)
	seq.start_level(0)
	_until(seq, hz, _entered.bind(seq, "calm", 1))
	return seq


func _reentry(path: String, hz: int, label: String) -> void:
	var seq := _band(path, hz)
	seq.commit_warden()
	_until(seq, hz, _entered.bind(seq, "build", 1))
	seq.drop_now()
	var entered := _until(seq, hz, _entered.bind(seq, "build", 2))
	var off := posmod(_last_enter(seq) - seq.origin, LoopPack.BAR)
	_t.check("%d Hz, %s: a build re-entered at bar %d after a drop puts a bar line on the frame it starts on" % [hz, label, REENTER_BAR],
		entered and off == 0, "%d frames off the bar" % off)


func _kept(path: String, hz: int, label: String) -> void:
	var seq := _band(path, hz)
	_step(seq, hz, LoopPack.BEAT + 777)
	var origin := seq.origin
	seq.set_pressure(0.9)
	var entered := _until(seq, hz, _entered.bind(seq, "travel", 1))
	var moved := posmod(seq.origin - origin, LoopPack.BAR)
	_t.check("%d Hz, %s: travel kept on a beat leaves the band's bar lines where they were" % [hz, label],
		entered and moved == 0, "bar lines moved %d frames" % moved)


# Whether the band has entered the section named at least times times.
func _entered(seq: AceSequencer, name: String, times: int) -> bool:
	return seq.events_log.filter(func(e: Array) -> bool: return e[0] == "enter" and e[2] == name).size() >= times


func _last_enter(seq: AceSequencer) -> int:
	for i in range(seq.events_log.size() - 1, -1, -1):
		if seq.events_log[i][0] == "enter":
			return int(seq.events_log[i][1])
	return -1


func _until(seq: AceSequencer, hz: int, done: Callable) -> bool:
	var block := ceili(float(LoopPack.RATE) / hz)
	var until := seq.clock + 6 * LoopPack.BAR
	while not done.call():
		if seq.clock >= until:
			return false
		seq.render(block)
	return true


func _step(seq: AceSequencer, hz: int, frames: int) -> void:
	var block := ceili(float(LoopPack.RATE) / hz)
	var until := seq.clock + frames
	while seq.clock < until:
		seq.render(mini(block, until - seq.clock))
