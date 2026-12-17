extends SceneTree

const Ace := preload("res://src/presentation/ace_sequencer.gd")
const MusicRows := preload("res://src/presentation/music_rows.gd")
const LeadIn := preload("res://tests/support/lead_in_packs.gd")
const T := preload("res://tests/support/t.gd")

# A fight pack can carry a written lead-in: its clip plays bars 1 to N once, then loops bars N+1 to
# the end. Started for a phase arriving, the band plays the lead-in once and then loops; started
# any other way, it comes in on the loop body and the lead-in never plays. The first loop lands on
# the Ogg's own loop point to the sample, heard in the chirp the stand-in packs play. A pack with
# no lead-in starts where it always has, asked for one or not. The band renders a physics tick's
# worth of frames at a time, so each case runs at 60, 90 and 120 Hz.

const PACKS := {"anthem-brindle-heavier": 4, "anthem-brindle-heavy": 2}
const SHIPPED := "anthem-gate-crane-heavy"
const PASSES := 3
const WINDOW := 2048

var t := T.new("ace_lead_in_test")


func _initialize() -> void:
	LeadIn.install()
	for id in PACKS:
		LeadIn.stand_in(id, PACKS[id])
	for hz in [60, 90, 120]:
		for id in PACKS:
			_arrives(hz, id, PACKS[id])
			_comes_back(hz, id, PACKS[id])
		_shipped(hz)
	for id in PACKS:
		LeadIn.remove(id)
	MusicRows.stem_dir = ""
	quit(t.verdict())


# Started with its lead-in, the pack plays bars 1 to N once and loops bars N+1 to the end.
func _arrives(hz: int, id: String, lead: int) -> void:
	var seq := _band(id)
	var tick := int(44100.0 / hz)
	var loop := LeadIn.loop_offset(lead)
	seq.start_boss(0, true)
	var heard := PackedVector2Array()
	var opened := -1
	var wraps: Array = []
	var lowest_after := LeadIn.SAMPLES
	while seq.clock < (LeadIn.SAMPLES - LeadIn.ENTRY) + PASSES * (LeadIn.SAMPLES - loop):
		var before := _pos(seq)
		var at: int = seq.clock
		heard.append_array(seq.render(tick))
		var after := _pos(seq)
		if opened < 0:
			opened = _opened_at(seq)
		if before >= 0 and after < before:
			wraps.append(at + LeadIn.SAMPLES - before)
		elif not wraps.is_empty():
			lowest_after = mini(lowest_after, after)
	t.check("%d Hz: %s plays from its first bar" % [hz, id], opened == LeadIn.ENTRY, "opened at %d" % opened)
	var gaps: Array = []
	for i in range(1, wraps.size()):
		gaps.append(wraps[i] - wraps[i - 1])
	var once := wraps.size() == PASSES and int(wraps[0]) - _entered(seq) == LeadIn.SAMPLES - LeadIn.ENTRY
	t.check("%d Hz: %s plays its %d-bar lead-in once, then loops bars %d to %d" % [hz, id, lead, lead + 1, LeadIn.BARS],
		once and gaps.all(func(g): return g == LeadIn.SAMPLES - loop) and lowest_after >= loop,
		"entered at %d, wraps at %s, lowest after the first %d" % [_entered(seq), str(wraps), lowest_after])
	if wraps.is_empty():
		return
	var w: int = wraps[0]
	var into := _match(heard.slice(w, w + WINDOW), _decode(seq, loop, WINDOW))
	var out := _match(heard.slice(w - WINDOW, w), _decode(seq, LeadIn.SAMPLES - WINDOW, WINDOW))
	var off := _match(heard.slice(w + 1, w + 1 + WINDOW), _decode(seq, loop, WINDOW))
	t.check("%d Hz: %s's first loop lands on the Ogg's own loop point to the sample" % [hz, id],
		into < 0.001 and out < 0.001 and off > 0.05, "residual %.5f after, %.5f before, %.5f a sample off" % [into, out, off])


# Started any other way, the pack comes in on its loop body and never plays the lead-in.
func _comes_back(hz: int, id: String, lead: int) -> void:
	var seq := _band(id)
	var tick := int(44100.0 / hz)
	var loop := LeadIn.loop_offset(lead)
	seq.start_boss(0)
	var opened := -1
	var lowest := LeadIn.SAMPLES
	while seq.clock < 2 * (LeadIn.SAMPLES - loop):
		seq.render(tick)
		if opened < 0:
			opened = _opened_at(seq)
		if opened >= 0:
			lowest = mini(lowest, _pos(seq))
	t.check("%d Hz: %s comes back in on bar %d and never replays its lead-in" % [hz, id, lead + 1],
		opened == loop and lowest >= loop, "opened at %d, lowest %d" % [opened, lowest])


# A pack with no lead-in starts on its first bar either way.
func _shipped(hz: int) -> void:
	var tick := int(44100.0 / hz)
	var starts: Array = []
	for with_lead_in in [false, true]:
		var seq := _band(SHIPPED)
		seq.start_boss(0, with_lead_in)
		var opened := -1
		while opened < 0 and seq.clock < 44100:
			seq.render(tick)
			opened = _opened_at(seq)
		starts.append(opened)
	var shipped: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MusicRows.take_manifest(SHIPPED)))
	var entry := int(shipped["clips"]["main"]["entry"])
	t.check("%d Hz: a pack with no lead-in starts on its first bar either way" % hz, starts == [entry, entry], str(starts))


func _band(id: String) -> Ace:
	var seq := Ace.new(MusicRows.take_manifest(id))
	if not seq.ready():
		t.check("%s loads" % id, false, seq.missing)
	return seq


func _pos(seq: Ace) -> int:
	for v in seq.voices:
		if v.stem == "drums":
			return v.pos
	return -1


func _entered(seq: Ace) -> int:
	for e in seq.events_log:
		if e[0] == "enter":
			return int(e[1])
	return -1


# Where the clip stood when its section began, read back from its drums inside the first bar.
func _opened_at(seq: Ace) -> int:
	var entered := _entered(seq)
	if entered < 0 or seq.clock - entered >= LeadIn.BAR:
		return -1
	return _pos(seq) - (seq.clock - entered)


# The chirp from frame from, opened the way the band opens a voice.
func _decode(seq: Ace, from: int, frames: int) -> PackedVector2Array:
	var clip: Dictionary = seq.clips["main"]
	var pb: AudioStreamPlayback = seq.streams[clip["paths"]["drums"]].instantiate_playback()
	pb.start((from + 0.5) / Ace.RATE)
	pb.mix_audio(1.0, Ace.LEAD_IN)
	return pb.mix_audio(1.0, frames)


# How far heard is from want at the band's level, as a share of want's loudness.
func _match(heard: PackedVector2Array, want: PackedVector2Array) -> float:
	var dot := 0.0
	var power := 0.0
	for i in want.size():
		dot += heard[i].x * want[i].x
		power += want[i].x * want[i].x
	if power <= 0.0:
		return INF
	var gain := dot / power
	var worst := 0.0
	for i in want.size():
		worst = maxf(worst, absf(heard[i].x - gain * want[i].x))
	return worst / sqrt(power / want.size()) / maxf(absf(gain), 0.000001)
