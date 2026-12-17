extends SceneTree

const Ace := preload("res://src/presentation/ace_sequencer.gd")
const Rows := preload("res://src/presentation/music_rows.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")
const T := preload("res://tests/support/t.gd")

# When the band swaps packs, the pack playing keeps sounding until the new pack's first section
# begins. A second swap that lands before that entry carries the held voices on to the third
# pack, so the band never falls silent. A pack that took voices over and never starts lets them
# go: nothing the band holds may loop for good.
#
# Rendered one frame's worth at a time at 60, 90 and 120 Hz. The Oggs are gitignored, so a cloud
# checkout plays the stub tone tree: this proves gaps and levels, never how the packs sound.

const SILENT := 0.0001
const MAX_GAP_MS := 30.0
const RAMP := 8820

var t := T.new("ace_held_voices_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not Array(DirAccess.get_files_at("res://assets/music_ace/anthem_brindle")).any(func(name): return name.ends_with(".ogg")):
		AceStub.install()
	for hz in [60, 90, 120]:
		_second_swap(hz)
		_never_starts(hz)
	quit(t.verdict())


func _second_swap(hz: int) -> void:
	var frame := int(44100.0 / hz)
	var a := _playing("anthem-brindle", frame)
	var first: Array = a.voices.duplicate()
	var b := _pack("anthem-brindle-heavy", a)
	b.start_boss(b.clock + 44100)
	_longest_silence(b, frame, 4410)
	var c := _pack("anthem-brindle-heavier", b)
	var enters: int = c.clock + 88200
	c.start_boss(enters)
	var gap := _longest_silence(c, frame, enters - c.clock)
	t.check("%d Hz: a second swap before the first one enters keeps the band sounding" % hz, gap <= MAX_GAP_MS, "longest silence %.0f ms" % gap)
	_longest_silence(c, frame, RAMP + frame * 2)
	var still := first.filter(func(v): return v.gain > 0.0)
	t.check("%d Hz: the first pack fades once the third enters" % hz, not first.is_empty() and still.is_empty() and not c.voices.is_empty(),
		"%d of %d first-pack stems still sound, %d third-pack stems" % [still.size(), first.size(), c.voices.size()])


func _never_starts(hz: int) -> void:
	var frame := int(44100.0 / hz)
	var a := _playing("anthem-brindle", frame)
	var b := _pack("anthem-brindle-heavy", a)
	_longest_silence(b, frame, RAMP + frame * 2)
	var gap := _longest_silence(b, frame, 44100)
	t.check("%d Hz: voices taken over by a pack that never starts fall silent" % hz, gap >= 1000.0 and not b.active(),
		"silent for %.0f of 1000 ms after the ramp, active %s" % [gap, b.active()])


func _playing(id: String, frame: int) -> Ace:
	var seq := Ace.new(Rows.resolve_manifest(Rows.take_manifest(id)))
	seq.start_boss(0)
	_longest_silence(seq, frame, 44100)
	return seq


# A new pack swapped in for from, which keeps sounding until this pack enters.
func _pack(id: String, from: Ace) -> Ace:
	var seq := Ace.new(Rows.resolve_manifest(Rows.take_manifest(id)))
	seq.clock = from.clock
	seq.take_over(from, RAMP)
	return seq


# Renders frames one frame's worth at a time; returns the longest silent stretch in ms.
func _longest_silence(seq: Ace, frame: int, frames: int) -> float:
	var run := 0
	var longest := 0
	var left := frames
	while left > 0:
		var n := mini(frame, left)
		var peak := 0.0
		for s in seq.render(n):
			peak = maxf(peak, maxf(absf(s.x), absf(s.y)))
		run = run + n if peak < SILENT else 0
		longest = maxi(longest, run)
		left -= n
	return longest * 1000.0 / 44100.0
