extends SceneTree

const Game := preload("res://src/game.gd")
const MusicEngine := preload("res://src/presentation/music_engine.gd")
const MusicRows := preload("res://src/presentation/music_rows.gd")
const TuneMoments := preload("res://src/presentation/tune_moments.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const LeadIn := preload("res://tests/support/lead_in_packs.gd")
const T := preload("res://tests/support/t.gd")

# Whatever the game times on the bar lands on the bar of the music the player hears. A stage's band
# is stood in far from the synth's 172 bpm (400 bpm: 26460 frames a bar against the synth's 61536),
# and each kind of bar-timed decision made while it plays lands on one of its bar lines: calm and
# travel switches and the phrase commits behind them, the Warden's sting and pivot, a boss arena's
# entrance stinger, a Champion's and a miniboss's arrival, the score coming back from the radio, an
# event's settle and the park's transport. Gameplay reads its beat from the same music: the
# ultimate's beat, the tally's sixteenth and the on-beat reading, a radio take that put the synth to
# idle included. With no band playing, the synth's own bar answers: the stage band comes back from
# an ultimate on it, and a band that has stopped answers nothing. World 3's stage music at its real
# 177.52 bpm (59620 frames a bar, no whole number of synth steps) switches calm to travel and pivots
# for the Warden within one audio ramp of its bar. Pumped a frame's worth at a time at 60, 90 and
# 120 Hz on stand-in chirps (tests/support/lead_in_packs.gd).

const STAGE := 2
const W3_BAR := 59620
const RAMP := 441
const SCRAMBLE := "scrap_stampede"
const TITLE_TAKE := "take-course-drumline"
const RADIO := "roam-1-1"

var t := T.new("bar_clock_test")
var _audio
var _commits: Array = []


class Elite:
	extends Node3D
	signal died(where: Vector3, scrap: int)
	var affix := {"id": "rail_strike"}
	var hp := 100.0
	var max_hp := 100.0


func _initialize() -> void:
	LeadIn.install()
	_run.call_deferred()


func _run() -> void:
	for hz in [60, 90, 120]:
		await _switches(hz, LeadIn.BAR)
		await _switches(hz, W3_BAR)
		await _arrivals(hz)
		await _arena(hz)
		await _radio_and_ultimate(hz)
	LeadIn.uninstall()
	quit(t.verdict())


# Calm to travel and back on the phrase commits, then the Warden: every switch, every commit and
# the sting and pivot on the band's bar. A band whose bar is no whole number of synth steps lands
# within one audio ramp of it.
func _switches(hz: int, bar: int) -> void:
	var label := "%d Hz, a stage band at %d frames a bar" % [hz, bar]
	var game := await _game(bar)
	var frame := int(44100.0 / hz)
	var engine = _audio.engine
	var ace = _audio.ace
	if not t.check("%s: the stand-in leads the stage" % label, ace != null and ace.grid_bar == bar and engine.grid == ace, str(_audio.music_state())):
		game.queue_free()
		await process_frame
		return
	var threat := [0.9]
	engine.set_parameter_source(func(): return {"threat": threat[0]})
	_commits.clear()
	var listen := func(at: int, _values: Dictionary, _released: bool, _lift: bool, reason: String):
		if reason in ["", "speed"] and _audio.ace.section != "":
			_commits.append([at, _audio.ace.origin, _audio.ace.grid_bar])
	engine.parameter_commit.connect(listen)
	var switches: Array = []
	var worst := 0
	for want in ["travel", "calm"]:
		threat[0] = 0.9 if want == "travel" else 0.0
		var found: bool = _pump_until(frame, 14.0, func(): return _audio.ace.section == want)
		var entry := _entry(want)
		switches.append([want, entry])
		if not found or entry.is_empty():
			worst = bar
			continue
		worst = maxi(worst, _off(int(entry[0]), entry[1]))
	engine.parameter_commit.disconnect(listen)
	var commit_worst := 0
	for c in _commits:
		commit_worst = maxi(commit_worst, _off(int(c[0]), [int(c[1]), int(c[2])]))
	var tolerance := 0 if bar == LeadIn.BAR else RAMP
	t.check("%s: calm to travel and back switch on the band's bar" % label, switches.size() == 2 and worst <= tolerance,
		"worst %d frames (%.2f ms) off; switches %s" % [worst, worst * 1000.0 / 44100.0, str(switches)])
	t.check("%s: the phrase commits behind them land on the band's bar" % label, not _commits.is_empty() and commit_worst <= tolerance,
		"%d commits, worst %d frames (%.2f ms) off" % [_commits.size(), commit_worst, commit_worst * 1000.0 / 44100.0])
	_beats(label, game)

	var grid := _grid()
	var mark: int = _audio.cue_log_total
	game.events.warden_engaged.emit(1)
	_audio.advance_music(0)
	var sting := _cue(mark, "warden_engaged", "bar")
	var pivot: int = int(_audio.ace.pending.get("at", -1)) if _audio.ace.pending.get("section", "") == "pivot" else -1
	var sting_off := _off(sting, grid) if sting >= 0 else bar
	var pivot_off := _off(pivot, grid) if pivot >= 0 else bar
	t.check("%s: the Warden's sting and pivot land on the band's bar" % label, sting_off <= tolerance and pivot_off <= tolerance and absi(pivot - sting) <= tolerance,
		"sting at %d, %d frames (%.2f ms) off; pivot at %d, %d frames (%.2f ms) off" % [sting, sting_off, sting_off * 1000.0 / 44100.0, pivot, pivot_off, pivot_off * 1000.0 / 44100.0])
	game.queue_free()
	await process_frame


# The beat gameplay reads while the band leads: the ultimate's, the tally's and the on-beat reading.
func _beats(label: String, game: Node) -> void:
	var ace = _audio.ace
	var beat_s := float(ace.grid_beat) / 44100.0
	var ultimate = game.ctx.get("spawner").get("ultimate") if game.ctx.get("spawner") != null else null
	var ult_beat: float = ultimate.beat_seconds.call() if ultimate != null else -1.0
	t.check("%s: the ultimate's beat is the band's" % label, is_equal_approx(ult_beat, beat_s), "%.4f s, band %.4f s" % [ult_beat, beat_s])
	t.check("%s: the tally's sixteenth is a quarter of the band's beat" % label, is_equal_approx(_audio.sixteenth_seconds(), beat_s / 4.0),
		"%.4f s, band beat %.4f s" % [_audio.sixteenth_seconds(), beat_s])
	t.check("%s: the on-beat reading is the band's" % label, _reads_band_beat(), _reading())


# A Champion joining and leaving, an event lost, and a miniboss arriving, over the stage band.
func _arrivals(hz: int) -> void:
	var label := "%d Hz" % hz
	var game := await _game(LeadIn.BAR)
	var frame := int(44100.0 / hz)
	var grid := _grid()
	var mark: int = _audio.cue_log_total
	var elite := Elite.new()
	game.add_child(elite)
	game.events.enemy_spawned.emit(elite, "plated_brute")
	_audio.advance_music(0)
	var joined := _cue(mark, "champion_joined", "bar")
	t.check("%s: a Champion joining starts its pack on the stage band's bar" % label, joined >= 0 and _off(joined, grid) == 0,
		"at %d, %d frames off; cues %s" % [joined, _off(joined, grid), str(_audio.cues_since(mark))])
	_pump_until(frame, 4.0, func(): return _audio.ace.section != "" and _audio.music_state()["pack"] != "")
	grid = _grid()
	elite.free()
	_audio.advance_music(0)
	var back: int = int(_audio.ace.pending.get("at", -1))
	t.check("%s: the stage band comes back on the Champion pack's bar when the Champion goes" % label, back >= 0 and _off(back, grid) == 0,
		"at %d, %d frames off the Champion pack's bar of %d" % [back, _off(back, grid), grid[1]])
	_pump_until(frame, 4.0, func(): return _audio.ace.section != "")

	game.events.event_started.emit(SCRAMBLE)
	_audio.advance_music(0)
	_pump_until(frame, 4.0, func(): return _audio.ace.section != "" and _audio.ace.pending.is_empty())
	grid = _grid()
	mark = _audio.cue_log_total
	game.events.event_ended.emit(SCRAMBLE, "lost")
	_audio.advance_music(0)
	var settle := _cue(mark, "event_ended", "bar")
	t.check("%s: an event lost settles on the playing band's bar" % label, settle >= 0 and _off(settle, grid) == 0,
		"at %d, %d frames off; cues %s" % [settle, _off(settle, grid), str(_audio.cues_since(mark))])
	_pump_until(frame, 4.0, func(): return _audio.ace.section != "" and _audio.ace.pending.is_empty())

	grid = _grid()
	mark = _audio.cue_log_total
	var crane := Node3D.new()
	game.add_child(crane)
	game.events.enemy_spawned.emit(crane, "rogue_crane")
	_audio.advance_music(0)
	var arrives := _cue(mark, "tune_moment", "bar")
	t.check("%s: a miniboss's tune starts on the stage band's bar" % label, arrives >= 0 and _off(arrives, grid) == 0,
		"at %d, %d frames off; cues %s" % [arrives, _off(arrives, grid), str(_audio.cues_since(mark))])
	game.queue_free()
	await process_frame


# A boss arena's entrance stinger, and the park's transport, on the stage band's bar.
func _arena(hz: int) -> void:
	var label := "%d Hz" % hz
	var game := await _game(LeadIn.BAR)
	var grid := _grid()
	var clock: int = _audio.engine.clock
	var transport: Dictionary = _audio.park_transport(0.0)
	var origin := clock + roundi(float(transport.get("bar_origin_s", -1.0)) * 44100.0)
	t.check("%s: the park's transport runs on the stage band's bar" % label,
		roundi(float(transport.get("bar_s", 0.0)) * 44100.0) == grid[1] and origin >= clock and _off(origin, grid) == 0, "%s against bar %d from %d" % [str(transport), grid[1], grid[0]])
	var mark: int = _audio.cue_log_total
	game.flow.enter_boss(Vector3.ZERO)
	_audio.advance_music(0)
	var entrance := _cue(mark, "boss_arena_entered", "bar")
	t.check("%s: the arena entrance stinger lands on the stage band's bar" % label, entrance >= 0 and _off(entrance, grid) == 0,
		"at %d, %d frames off; cues %s" % [entrance, _off(entrance, grid), str(_audio.cues_since(mark))])
	game.queue_free()
	await process_frame


# The score coming back from the radio on the radio's bar, a radio take parented to the title
# grading hits on its own beat, the stage band coming back from an ultimate on the synth's bar, and
# a stopped band answering nothing.
func _radio_and_ultimate(hz: int) -> void:
	var label := "%d Hz" % hz
	var game := await _game(LeadIn.BAR)
	var frame := int(44100.0 / hz)
	var engine = _audio.engine
	var stage_pack: String = _audio.music_state()["pack"]
	_audio.radio_play(RADIO, RADIO, false)
	_pump_until(frame, 3.0, func(): return _audio.ace.section != "" and _audio.music_state()["pack"] != stage_pack)
	_pump(frame, 0.7)
	var grid := _grid()
	var mark: int = _audio.cue_log_total
	_audio.radio_release()
	var back: int = int(_audio.ace.pending.get("at", -1))
	var logged := _cue(mark, "radio", "bar")
	t.check("%s: the score comes back from the radio on the radio's bar" % label, back >= 0 and _off(back, grid) == 0 and logged == back,
		"at %d (logged %d), %d frames off the radio's bar of %d" % [back, logged, _off(back, grid), grid[1]])
	_pump_until(frame, 3.0, func(): return _audio.ace.section != "" and _audio.ace.pending.is_empty())

	_audio.radio_play(TITLE_TAKE, "title", false)
	_pump_until(frame, 3.0, func(): return _audio.ace.section != "" and _audio.ace.pending.is_empty())
	_pump(frame, 0.3)
	t.check("%s: a radio take parented to the title idles the synth, and hits grade on the take's beat" % label,
		engine.mode == MusicEngine.IDLE and _reads_band_beat(), "synth mode %s; %s" % [MusicEngine.MODE_NAMES[engine.mode], _reading()])
	_audio.radio_release()
	_pump_until(frame, 3.0, func(): return _audio.ace.section != "" and _audio.ace.pending.is_empty())

	game.events.ultimate_started.emit("sentry_drop", "arc", Vector3.ZERO, Vector3.ZERO, 1.0)
	_audio.advance_music(0)
	_pump(frame, 0.2)
	game.events.ultimate_cancelled.emit("sentry_drop", "recall", true)
	_audio.advance_music(0)
	var returns: int = int(_audio.ace.pending.get("at", -1)) if _audio.ace_playing() else -1
	var synth_bar: int = engine.bar_len()
	t.check("%s: the stage band comes back from an ultimate on the synth's bar" % label,
		engine.grid == _audio.ace and returns >= engine.clock and posmod(returns - engine.bar_origin, synth_bar) == 0,
		"at %d, %d frames into the synth's bar of %d" % [returns, posmod(returns - engine.bar_origin, synth_bar), synth_bar])
	_pump_until(frame, 3.0, func(): return _audio.ace.section != "" and _audio.ace.pending.is_empty())
	_pump(frame, 0.1)

	_audio.ace.stop()
	var bar: int = engine.next_bar()
	t.check("%s: a band that has stopped keeps no time: the synth's own bar answers" % label,
		bar == engine.synth_next_bar() and bar > engine.clock and posmod(bar - engine.bar_origin, synth_bar) == 0, "next bar %d at clock %d" % [bar, engine.clock])
	game.queue_free()
	await process_frame


# The game, its audio driven by the test alone, in a run at the stage whose band is stood in at bar
# frames a bar, pumped until that band has taken its first section.
func _game(bar: int) -> Node:
	LeadIn.install()
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	_audio = game.presentation.audio
	_audio.set_process(false)
	_audio.tune_available = func(id: String) -> bool: return TuneMoments.TUNES.has(id) and MusicRows.pack_on_disk(TuneMoments.manifest_of(id))
	await process_frame
	_audio.bake_now()
	game.ctx.calm = true
	Harness.start_run(game)
	_audio.advance_music(0)
	LeadIn.stand_in_stage(LeadIn.stage_manifest(game, STAGE), bar)
	game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	_audio.advance_music(0)
	game.run.mass = 100.0
	_grids.clear()
	_pump_until(735, 3.0, func(): return _audio.ace != null and _audio.ace.section != "" and _audio.ace.pending.is_empty())
	return game


func _pump(frame: int, seconds: float) -> void:
	var until: int = _audio.engine.clock + roundi(44100.0 * seconds)
	while _audio.engine.clock < until:
		_advance(mini(frame, until - _audio.engine.clock))


# Pumps a frame at a time until done holds or seconds pass; whether it held.
func _pump_until(frame: int, seconds: float, done: Callable) -> bool:
	var until: int = _audio.engine.clock + roundi(44100.0 * seconds)
	while not done.call():
		if _audio.engine.clock >= until:
			return false
		_advance(frame)
	return true


# Mixes frames, noting for each section the band enters the grid it entered from.
func _advance(frames: int) -> void:
	var ace = _audio.ace
	var seen: int = ace.events_log.size() if ace != null else 0
	var before := _grid() if ace != null else []
	_audio.advance_music(frames)
	if ace == null or _audio.ace != ace:
		return
	for i in range(seen, ace.events_log.size()):
		if ace.events_log[i][0] == "enter":
			_grids[int(ace.events_log[i][1])] = before


# The band's grid as it stands: [origin, bar].
func _grid() -> Array:
	return [int(_audio.ace.origin), int(_audio.ace.grid_bar)]


# Frames from at to the nearest bar line of grid.
func _off(at: int, grid: Array) -> int:
	var into := posmod(at - int(grid[0]), int(grid[1]))
	return mini(into, int(grid[1]) - into)


# The latest section entry named want in the band's log: [clock, the grid before it].
func _entry(want: String) -> Array:
	var ace = _audio.ace
	for i in range(ace.events_log.size() - 1, -1, -1):
		var e: Array = ace.events_log[i]
		if e[0] == "enter" and e[2] == want:
			var before: Array = _grids.get(int(e[1]), [])
			return [int(e[1]), before] if not before.is_empty() else []
	return []


var _grids := {}


func _cue(mark: int, kind: String, grid: String) -> int:
	for c in _audio.cues_since(mark):
		if c[0] == kind and c[2] == grid:
			return int(c[3])
	return -1


func _reads_band_beat() -> bool:
	var reading: float = _audio.beat_offset_s()
	return is_finite(reading) and absf(reading - _band_reading()) <= 0.5 / 44100.0


func _band_reading() -> float:
	var ace = _audio.ace
	var since := posmod(int(ace.clock) - int(ace.origin_at(ace.clock)), int(ace.grid_beat))
	return float(since - ace.grid_beat if 2 * since > ace.grid_beat else since) / 44100.0


func _reading() -> String:
	return "on-beat reading %.5f s, the band's %.5f s (beat %d frames)" % [_audio.beat_offset_s(), _band_reading(), _audio.ace.grid_beat]
