# guards: src/presentation/ace_sequencer.gd take_over start_level _release_held _drop_held_bass
extends SceneTree

const Ace := preload("res://src/presentation/ace_sequencer.gd")
const Rows := preload("res://src/presentation/music_rows.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")
const T := preload("res://tests/support/t.gd")

# One song hands over to the next as a DJ mixes two records. The old bass is gone before the new song lands,
# and the old drums stop as it lands, so no moment has two basses or two kicks. The old tune rings on over the join, so
# nothing falls silent. A song that is let play to its last note keeps its bass until then. Two songs that come
# one right after the other leave only the last one's rhythm. A song that begins again on its next bar leaves no gap.
#
# Rendered one frame's worth at a time at 60, 90 and 120 Hz on the stub tone tree: this proves levels and timing,
# never how the songs sound.

const QUIET := 0.001
const RING := 30000
const AHEAD := 44100

# From roaming to a fight, from a fight to the park, from one boss phase to the next, and into a park of another world.
const JOINS := [["roam-spillway", "anthem-gate-crane"], ["anthem-gate-crane", "roam-spillway"],
	["anthem-brindle", "anthem-brindle-heavy"], ["roam-spillway", "roam-dig"]]

var t := T.new("song_handover_test")
var _ok := false


func _initialize() -> void:
	var _root := AceStub.install()
	for hz: int in [60, 90, 120]:
		for join: Array in JOINS:
			_hands_over(hz, join[0], join[1])
		_to_the_last_note(hz)
		_two_in_a_row(hz)
		_the_same_song_again(hz)
	Rows.stem_dir = ""
	quit(t.verdict())


func _hands_over(hz: int, from: String, to: String) -> void:
	var label := "%d Hz, %s to %s" % [hz, from, to]
	var old := _playing(from)
	var held: Array = old.voices.duplicate()
	var bass_before := _gain(held, "bass")
	var beat := old.grid_beat
	var seq := _after(old, to, RING)
	seq.start_level(seq.clock + AHEAD)
	var lands := int(seq.pending.get("begin", -1))
	_play(seq, hz, lands - beat - seq.clock)
	_ok = t.check("%s: the old bass plays until the last beat" % label, bass_before > QUIET and is_equal_approx(_gain(held, "bass"), bass_before),
		"%.3f, was %.3f" % [_gain(held, "bass"), bass_before])
	_play(seq, hz, lands - seq.clock)
	_ok = t.check("%s: the old bass is gone as the new song lands" % label, _gain(held, "bass") <= QUIET, "%.3f left" % _gain(held, "bass"))
	_ok = t.check("%s: the old drums play up to there" % label, _gain(held, "drums") > QUIET)
	_play(seq, hz, int(Ace.RATE * 0.02))
	_ok = t.check("%s: the old drums stop as it lands" % label, _gain(held, "drums") <= QUIET, "%.3f left" % _gain(held, "drums"))
	_ok = t.check("%s: the old tune rings on over the join" % label, _gain(held, "other") > QUIET and not seq.voices.is_empty())
	_play(seq, hz, RING)
	_ok = t.check("%s: then only the new song plays" % label, held.all(func(v: Ace.Voice) -> bool: return v.gain <= 0.0) and not seq.voices.is_empty())


func _to_the_last_note(hz: int) -> void:
	var old := _playing("roam-spillway")
	var held: Array = old.voices.duplicate()
	var before := _gain(held, "bass")
	var seq := _after(old, "anthem-gate-crane", RING)
	seq.start_level(seq.clock + AHEAD)
	seq.let_go_at_start()
	_play(seq, hz, int(seq.pending["begin"]) - seq.clock)
	_ok = t.check("%d Hz: a song let play to its last note keeps its bass" % hz, is_equal_approx(_gain(held, "bass"), before))


func _two_in_a_row(hz: int) -> void:
	var first := _playing("roam-spillway")
	var held: Array = first.voices.duplicate()
	var second := _after(first, "anthem-gate-crane", RING)
	second.start_level(second.clock + AHEAD)
	_play(second, hz, AHEAD - 2000)
	var third := _after(second, "anthem-brindle", RING)
	third.start_level(third.clock + AHEAD)
	_play(third, hz, int(third.pending["begin"]) - third.clock + int(Ace.RATE * 0.02))
	_ok = t.check("%d Hz: two songs in a row leave only the last one's rhythm" % hz,
		_gain(held, "bass") <= QUIET and _gain(held, "drums") <= QUIET and not third.voices.is_empty())


# A Warden engages, or a fight ends, while the park's own song plays: it begins again on its next bar.
func _the_same_song_again(hz: int) -> void:
	for fight: bool in [false, true]:
		var seq := _playing("roam-spillway")
		seq.start_level(seq.next_bar(), fight)
		var silent := 0
		var longest := 0
		var left := int(seq.pending["at"]) - seq.clock + int(Ace.RATE * 0.3)
		while left > 0:
			var n := mini(left, int(44100.0 / hz))
			var peak := 0.0
			for s in seq.render(n):
				peak = maxf(peak, absf(s.x))
			silent = silent + n if peak < QUIET else 0
			longest = maxi(longest, silent)
			left -= n
		_ok = t.check("%d Hz: a song begun again%s leaves no gap" % [hz, " for a fight" if fight else ""], longest < int(Ace.RATE * 0.03),
			"silent for %.0f ms" % (longest * 1000.0 / Ace.RATE))


func _playing(id: String) -> Ace:
	var seq := Ace.new(Rows.resolve(id)["ace_manifest"])
	seq.start_level(0)
	_play(seq, 60, 44100)
	return seq


func _after(old: Ace, id: String, ramp: int) -> Ace:
	var seq := Ace.new(Rows.resolve(id)["ace_manifest"])
	seq.clock = old.clock
	seq.take_over(old, ramp)
	return seq


func _gain(voices: Array, stem: String) -> float:
	var most := 0.0
	for v: Ace.Voice in voices:
		if v.stem == stem:
			most = maxf(most, v.gain)
	return most


func _play(seq: Ace, hz: int, frames: int) -> void:
	var left := frames
	while left > 0:
		var n := mini(left, int(44100.0 / hz))
		var _mix := seq.render(n)
		left -= n
