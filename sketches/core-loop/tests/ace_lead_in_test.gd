extends SceneTree

const Ace := preload("res://src/presentation/ace_sequencer.gd")
const MusicRows := preload("res://src/presentation/music_rows.gd")
const LeadIn := preload("res://tests/support/lead_in_packs.gd")
const T := preload("res://tests/support/t.gd")

# A fight pack can carry a written build: its clip plays bars 1 to N once, then loops bars N+1 to
# the end. Asked for its build, the band plays it once and then loops; started any other way, it
# comes in on the loop body and the build never plays. The first loop lands on the Ogg's own loop
# point to the sample, heard in the chirp the stand-in packs play, and the band's bar and beat
# lines sit on the music's own through the build and after every loop. A pack with no build, or
# with a loop point that is not a whole number of bars in or lies outside its clip, starts on its
# first bar asked or not. With live output the game plays the band natively instead, one player a
# stem started where its voice stands and each Ogg looping on its own; stepped that way the band
# keeps the same clip position and grid on every tick, and its streams loop back to the loop body.
# The band renders a physics tick's worth of frames at a time, so each case runs at 60, 90 and
# 120 Hz.

const PACKS := {"anthem-brindle-heavier": 4, "anthem-brindle-heavy": 2}
const PLAIN := "anthem-gate-crane-heavy"
# Loop points that are no build: two and a half bars in, and the clip's very end.
const NOT_BUILDS := {"anthem-gate-crane": LeadIn.ENTRY + 5 * LeadIn.BAR / 2, "anthem-waking-heavy": LeadIn.SAMPLES}
const PASSES := 3
const WINDOW := 2048

var t := T.new("ace_lead_in_test")


func _initialize() -> void:
	LeadIn.install()
	for id in PACKS:
		LeadIn.stand_in(id, PACKS[id])
	LeadIn.stand_in(PLAIN, 0)
	for id in NOT_BUILDS:
		LeadIn.stand_in(id, 0, NOT_BUILDS[id])
	for hz in [60, 90, 120]:
		for id in PACKS:
			_arrives(hz, id, PACKS[id])
			_comes_back(hz, id, PACKS[id])
			_level(hz, id, PACKS[id])
			_native(hz, id, PACKS[id])
		_no_build(hz, PLAIN)
		for id in NOT_BUILDS:
			_no_build(hz, id)
	LeadIn.uninstall()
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
	var off := [0, 0]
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
		off[mini(wraps.size(), 1)] += 1 if _off_grid(seq) else 0
	t.check("%d Hz: %s plays from its first bar" % [hz, id], opened == LeadIn.ENTRY, "opened at %d" % opened)
	t.check("%d Hz: %s's bar and beat lines sit on the music's own through its build and after it loops" % [hz, id], off == [0, 0],
		"%d ticks off the music's grid before the first loop, %d after" % off)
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
	var slipped := _match(heard.slice(w + 1, w + 1 + WINDOW), _decode(seq, loop, WINDOW))
	t.check("%d Hz: %s's first loop lands on the Ogg's own loop point to the sample" % [hz, id],
		into < 0.001 and out < 0.001 and slipped > 0.05, "residual %.5f after, %.5f before, %.5f a sample off" % [into, out, slipped])


# Started any other way, the pack comes in on its loop body and never plays the lead-in.
func _comes_back(hz: int, id: String, lead: int) -> void:
	var seq := _band(id)
	var tick := int(44100.0 / hz)
	var loop := LeadIn.loop_offset(lead)
	seq.start_boss(0)
	var opened := -1
	var lowest := LeadIn.SAMPLES
	var wrapped := false
	var off := [0, 0]
	while seq.clock < 2 * (LeadIn.SAMPLES - loop):
		var before := _pos(seq)
		seq.render(tick)
		if opened < 0:
			opened = _opened_at(seq)
		if opened >= 0:
			lowest = mini(lowest, _pos(seq))
		wrapped = wrapped or (before >= 0 and _pos(seq) < before)
		off[1 if wrapped else 0] += 1 if _off_grid(seq) else 0
	t.check("%d Hz: %s comes back in on bar %d and never replays its build" % [hz, id, lead + 1],
		opened == loop and lowest >= loop, "opened at %d, lowest %d" % [opened, lowest])
	t.check("%d Hz: %s coming back keeps its bar and beat lines on the music's own, before and after it loops" % [hz, id], off == [0, 0],
		"%d ticks off the music's grid before the first loop, %d after" % off)


# A stage band's start: the build plays when asked for, and not otherwise.
func _level(hz: int, id: String, lead: int) -> void:
	var opens: Array = []
	for with_build in [true, false]:
		var seq := _band(id)
		seq.start_level(0, false, with_build)
		opens.append(_opens(seq, int(44100.0 / hz)))
	t.check("%d Hz: %s as a stage band plays its build when asked and comes in on bar %d otherwise" % [hz, id, lead + 1],
		opens == [LeadIn.ENTRY, LeadIn.loop_offset(lead)], str(opens))


# A pack with no build starts on its first bar, asked for one or not.
func _no_build(hz: int, id: String) -> void:
	var tick := int(44100.0 / hz)
	var opens: Array = []
	for with_build in [false, true]:
		var seq := _band(id)
		seq.start_boss(0, with_build)
		opens.append(_opens(seq, tick))
	var loop_at: int = _band(id).clips["main"]["loop_offset"]
	t.check("%d Hz: %s, looping from frame %d, has no build and starts on its first bar either way" % [hz, id, loop_at],
		opens == [LeadIn.ENTRY, LeadIn.ENTRY], "opened at %s" % str(opens))


# Played natively, the pack takes the same course as when the band mixes it: with its build, bars 1
# to N once and then the loop body; without, the loop body from the start. Each voice opens with no
# playback of its own, where its player will start, on a stream that loops back to the loop body.
func _native(hz: int, id: String, lead: int) -> void:
	var tick := int(44100.0 / hz)
	var loop := LeadIn.loop_offset(lead)
	for with_build in [true, false]:
		var mixed := _band(id)
		var native := _band(id)
		native.native_mode = true
		mixed.start_boss(0, with_build)
		native.start_boss(0, with_build)
		var apart := 0
		var wraps := [0, 0]
		var opened := -1
		var started := [-1, -1]
		while mixed.clock < (LeadIn.SAMPLES - LeadIn.ENTRY) + 2 * (LeadIn.SAMPLES - loop):
			var was := [_pos(mixed), _pos(native)]
			mixed.render(tick)
			native.step_native(tick)
			for i in 2:
				wraps[i] += 1 if was[i] >= 0 and _pos([mixed, native][i]) < was[i] else 0
			if opened < 0:
				opened = _opened_at(native)
				started = [_drums(mixed).start_pos, _drums(native).start_pos] if opened >= 0 else [-1, -1]
			if _pos(native) != _pos(mixed) or native.origin != mixed.origin \
				or native.next_bar() != mixed.next_bar() or native.next_beat() != mixed.next_beat():
				apart += 1
		var want := LeadIn.ENTRY if with_build else loop
		var how := "with its build" if with_build else "coming back"
		t.check("%d Hz: %s played natively %s keeps the mixed band's clip position and grid on every tick" % [hz, id, how],
			apart == 0 and wraps[0] == wraps[1] and wraps[1] >= 1 and _enters(native) == _enters(mixed),
			"%d ticks apart, loops %s, entered %s natively and %s mixed" % [apart, str(wraps), str(_enters(native)), str(_enters(mixed))])
		var v: Ace.Voice = _drums(native)
		t.check("%d Hz: %s played natively %s is on frame %d at its first bar line, its player starting where the mixed band's voice opens, with no playback of its own, on a stream that loops to frame %d" % [hz, id, how, want, loop],
			opened == want and started[1] == started[0] and started[1] >= 0 and v.pb == null and v.stream != null and v.stream.loop \
				and roundi(v.stream.loop_offset * Ace.RATE) == loop,
			"on frame %d, starts %s (mixed, native), own playback %s, loops to %.1f" % [opened, str(started), v.pb != null, v.stream.loop_offset * Ace.RATE if v.stream else -1.0])


# Where a started band's clip opened, read inside its first second.
func _opens(seq: Ace, tick: int) -> int:
	var opened := -1
	while opened < 0 and seq.clock < 44100:
		seq.render(tick)
		opened = _opened_at(seq)
	return opened


# Whether the band's grid puts a bar or beat line off the music's own now: its origin, its next bar
# and its next beat, against where the drums stand in the clip.
func _off_grid(seq: Ace) -> bool:
	var pos := _pos(seq)
	if seq.section == "" or pos < 0:
		return false
	var into := pos - LeadIn.ENTRY
	return posmod(seq.clock - seq.origin, seq.grid_bar) != posmod(into, LeadIn.BAR) \
		or seq.next_bar() - seq.clock != posmod(-into, LeadIn.BAR) or seq.next_beat() - seq.clock != posmod(-into, LeadIn.BEAT)


func _band(id: String) -> Ace:
	var seq := Ace.new(MusicRows.take_manifest(id))
	if not seq.ready():
		t.check("%s loads" % id, false, seq.missing)
	return seq


func _drums(seq: Ace) -> Ace.Voice:
	for v in seq.voices:
		if v.stem == "drums":
			return v
	return null


func _pos(seq: Ace) -> int:
	var v := _drums(seq)
	return v.pos if v != null else -1


func _enters(seq: Ace) -> Array:
	return seq.events_log.filter(func(e): return e[0] == "enter")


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
