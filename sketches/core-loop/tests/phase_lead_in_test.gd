extends SceneTree

const Game := preload("res://src/game.gd")
const Audio := preload("res://src/presentation/audio.gd")
const Ace := preload("res://src/presentation/ace_sequencer.gd")
const MusicRows := preload("res://src/presentation/music_rows.gd")
const TuneMoments := preload("res://src/presentation/tune_moments.gd")
const Flow := preload("res://src/core/flow.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const LeadIn := preload("res://tests/support/lead_in_packs.gd")
const T := preload("res://tests/support/t.gd")

# A fight pack's written build plays once a fight attempt, when the fight arrives and when a harder
# phase does, and then the pack drops into its loop: a boss arena entered, for the first time or on a retry, a
# miniboss's tune at its spawn, a Champion joining, and each harder phase. A build that plays starts
# on the playing band's next bar, and the band's bar and beat lines, the on-beat reading among them,
# sit on the music's own through the build and after it loops. The last phase plays no canned riser
# over a pack that brings its own build, and the phase-change hit stays on the bar the pack starts,
# not the drop. The cue log names the frame the loop body starts on. Every other start comes in on
# the loop body: a retried stage's miniboss and Champion, a radio let go, a phase
# that names the pack already playing, a pause, a miniboss moment coming back after another, and a
# phase whose pack already played its build this attempt (phase 4 after a cannon ultimate stopped
# the band in phase 3). A miniboss's harder pack is read ahead when the miniboss arrives, so its
# phase change loads nothing. A boss record put on at the jukebox is no fight attempt: it starts at
# once, whatever the band is playing, and plays its build every time.
#
# The stage's band is stood in on the stand-ins' 400 bpm grid, far from the synth's 172, and leads
# before any fight arrives, so a build that starts on the synth's bar instead of the band's shows.
# The packs are stood in by chirp packs with a build (tests/support/lead_in_packs.gd), driven
# through the real seams and the real mix (audio.advance_music) one frame's worth of samples at a
# time at 60, 90 and 120 Hz.

const OPENING := "anthem-brindle"
const HEAVY := "anthem-brindle-heavy"
const FINAL := "anthem-brindle-heavier"
const CRANE := "anthem-gate-crane"
const CRANE_HEAVY := "anthem-gate-crane-heavy"
const CHAMPION := "champion-hype"
const LEADS := {OPENING: 2, HEAVY: 2, FINAL: 4, CRANE: 2, CRANE_HEAVY: 4, CHAMPION: 2}
const RADIO := "roam-1-1"
const RECORD := "boss-brindle"
const CANNON := "cannon_fire_mission"

var t := T.new("phase_lead_in_test")
var _audio


class FakeCtx:
	extends RefCounted
	var events: Node
	var tuning = null


class Rig:
	extends Audio
	func ace_wanted() -> bool:
		return true


class Elite:
	extends Node3D
	signal died(where: Vector3, scrap: int)
	var affix := {"id": "rail_strike"}
	var hp := 100.0
	var max_hp := 100.0


func _initialize() -> void:
	LeadIn.install()
	for id in LEADS:
		LeadIn.stand_in(id, LEADS[id])
	_run.call_deferred()


func _run() -> void:
	_plans()
	await _left_in_its_build()
	for hz in [60, 90, 120]:
		await _brindle(hz)
		await _crane(hz)
		await _champion(hz)
		await _record(hz)
	LeadIn.uninstall()
	quit(t.verdict())


# What phase_music() returns, and where it asks the band to start, read without the mix.
func _plans() -> void:
	var events := GameEvents.new()
	var ctx := FakeCtx.new()
	ctx.events = events
	var a := Rig.new()
	a.setup(ctx)
	a.bake_now()
	a.pack_available = func(_id: String): return true
	a.engine.track = "brindle"
	a.phase_music(1)
	var p2: Dictionary = a.phase_music(2, true)
	t.check("phase 2 arriving starts its pack from the top and names its loop two bars past its real start",
		_starts_from(a) == LeadIn.ENTRY and p2.get("loop_at") == _starts_at(a) + 2 * LeadIn.BAR, "%s, from %d at %d" % [str(p2), _starts_from(a), _starts_at(a)])
	var logged := a.cue_log.filter(func(c): return c[0] == "boss_phase_music" and c[1] == HEAVY and c[2] == "bar")
	t.check("phase 2 arriving, asked to start nearer the clock than the band's join, names and logs the frame it really starts on",
		p2.get("at") == _starts_at(a) and logged.size() == 1 and int(logged[0][3]) == _starts_at(a), "%s, logged %s, starts at %d" % [str(p2), str(logged), _starts_at(a)])
	var next := _next_bar(a)
	var p3: Dictionary = a.phase_music(3, true)
	var riser := a.cue_log.filter(func(c): return c[1] == "hype_drop")
	t.check("the last phase arriving plays no riser, starts on the next bar and names its loop four bars past its real start",
		riser.is_empty() and p3.get("hype") == false and p3.get("at") == next and p3.get("loop_at") == _starts_at(a) + 4 * LeadIn.BAR
		and _starts_from(a) == LeadIn.ENTRY, "%s, next bar %d, from %d at %d, risers %s" % [str(p3), next, _starts_from(a), _starts_at(a), str(riser)])
	a.free()
	events.free()


# The clip position the band's next section opens on.
func _starts_from(audio) -> int:
	return int(audio.ace.pending.get("entry", -1)) if audio.ace != null else -1


# The frame the band's next section really starts on: a start asked for too near the clock waits
# for the band's join.
func _starts_at(audio) -> int:
	return int(audio.ace.pending.get("at", -1)) if audio.ace != null else -1


# A caller makes room for a drop only while its song plays: in a stage entered during the boss's build it presses the
# band down for the whole line, over the frame the drop would have had.
func _left_in_its_build() -> void:
	for leaves: bool in [false, true]:
		var game: Game = await _game()
		var audio: Audio = _audio
		var flow: Flow = game.flow
		flow.enter_boss(Vector3.ZERO)
		audio.advance_music(0)
		var boss: Node = game.boss
		boss.set_physics_process(false)
		var drop := _starts_at(audio) + int(LEADS[OPENING]) * LeadIn.BAR
		if leaves:
			flow.enter_stage(2, Vector3.ZERO, false)
			audio.advance_music(0)
		audio.advance_music(maxi(0, drop - 2 * audio.grid_unit(1) - audio.engine.clock))
		var said := audio.call_in("call_in", "kest", "Pump two is up. Mind the green seams, keeper.")
		audio.advance_music(maxi(0, drop - audio.engine.clock))
		var pressed := audio.engine.duck_targets()[0] < 1.0
		var _ok := t.check("a caller %s" % ("in a stage entered during a boss's build talks over its band" if leaves else "before a boss's drop lets the band go for it"),
			said > 2.0 and pressed == leaves, "%.2f s, pressed %s, pack %s" % [said, pressed, audio.music_state()["pack"]])
		game.queue_free()
		await process_frame


func _brindle(hz: int) -> void:
	var game := await _game()
	var frame := int(44100.0 / hz)
	var next := _next_bar()
	var mark: int = _audio.cue_log_total
	game.flow.enter_boss(Vector3.ZERO)
	_audio.advance_music(0)
	game.boss.set_physics_process(false)
	var cues: Array = _audio.cues_since(mark)
	var heard := _listen(frame, _arrival_s(OPENING))
	_arrives("%d Hz: the first arena entrance" % hz, OPENING, cues, next, heard, "boss_arena_entered")

	next = _next_bar()
	mark = _audio.cue_log_total
	game.boss.jump_to_phase(2)
	_audio.advance_music(0)
	cues = _audio.cues_since(mark)
	heard = _listen(frame, _arrival_s(HEAVY))
	_arrives("%d Hz: phase 2" % hz, HEAVY, cues, next, heard)

	_audio.radio_play(RADIO, RADIO, true)
	_listen(frame, 1.0)
	_audio.radio_release()
	heard = _listen(frame, _pass_s(HEAVY))
	_on_loop_body("%d Hz: phase 2's pack after the radio comes back on its loop body" % hz, HEAVY, heard)

	_audio.radio_play(RADIO, RADIO, true)
	_listen(frame, 1.0)
	mark = _audio.cue_log_total
	game.boss.jump_to_phase(3)
	_audio.advance_music(0)
	cues = _audio.cues_since(mark)
	heard = _listen(frame, _arrival_s(FINAL))
	_arrives("%d Hz: the finale through a held radio" % hz, FINAL, cues, -1, heard)

	game.events.ultimate_started.emit(CANNON, "arc", Vector3.ZERO, Vector3.ZERO, 1.0)
	_listen(frame, 0.5)
	var stopped: bool = not _audio.ace_playing()
	mark = _audio.cue_log_total
	_audio.phase_music(4, true)
	cues = _audio.cues_since(mark)
	heard = _listen(frame, _pass_s(FINAL))
	_on_loop_body("%d Hz: phase 4 after a cannon ultimate stopped the band comes in on the finale's loop body, with no riser" % hz, FINAL, heard,
		stopped and cues.filter(func(c): return c[1] == "hype_drop").is_empty())

	var director: Audio = _audio
	mark = director.cue_log_total
	game.flow.retry_stage()
	director.advance_music(0)
	cues = director.cues_since(mark)
	heard = _listen(frame, _arrival_s(OPENING))
	_arrives("%d Hz: a retried arena" % hz, OPENING, cues, -1, heard, "boss_arena_entered")
	next = _next_bar()
	mark = _audio.cue_log_total
	game.boss.jump_to_phase(2)
	_audio.advance_music(0)
	cues = _audio.cues_since(mark)
	heard = _listen(frame, _arrival_s(HEAVY))
	_arrives("%d Hz: phase 2 after a retry" % hz, HEAVY, cues, next, heard)
	next = _next_bar()
	mark = _audio.cue_log_total
	game.boss.jump_to_phase(3)
	_audio.advance_music(0)
	cues = _audio.cues_since(mark)
	heard = _listen(frame, _arrival_s(FINAL))
	_arrives("%d Hz: the finale after a retry" % hz, FINAL, cues, next, heard)

	var ace = _audio.ace
	var drums = _drums()
	var was: int = drums.pos if drums != null else -1
	var from: int = ace.clock
	mark = _audio.cue_log_total
	var plan: Dictionary = _audio.phase_music(4, true)
	paused = true
	_listen(frame, 1.0)
	paused = false
	_listen(frame, 1.0)
	var carried := _carried(was, from, drums)
	var risers: Array = _audio.cues_since(mark).filter(func(c): return c[1] == "hype_drop")
	t.check("%d Hz: phase 4 names the finale again, and it carries on through a pause without starting over" % hz,
		_audio.ace == ace and _drums() == drums and drums.pos == carried and risers.is_empty() and plan.get("hype") == false and plan.get("loop_at") == plan.get("at"),
		"drums at %d, %d if carried on; plan %s; risers %s" % [drums.pos if drums != null else -1, carried, str(plan), str(risers)])
	game.queue_free()
	await process_frame


func _crane(hz: int) -> void:
	var game := await _game()
	var frame := int(44100.0 / hz)
	_listen(frame, 1.0)
	var heavy: String = MusicRows.resolve(CRANE_HEAVY)["ace_manifest"]
	var cold := not Ace.kept(heavy)
	var next := _next_bar()
	var mark: int = _audio.cue_log_total
	var crane := Node3D.new()
	game.add_child(crane)
	game.events.enemy_spawned.emit(crane, "rogue_crane")
	_audio.advance_music(0)
	var cues: Array = _audio.cues_since(mark)
	var frames := 0
	while not Ace.kept(heavy) and frames < 600:
		await process_frame
		frames += 1
	t.check("%d Hz: Gate Crane's harder pack is read ahead when it arrives, before its phase changes" % hz, cold and Ace.kept(heavy),
		"%s before it arrived, %s after %d frames" % ["not held" if cold else "already held", "held" if Ace.kept(heavy) else "not held", frames])
	var heard := _listen(frame, _arrival_s(CRANE))
	_arrives("%d Hz: Gate Crane's spawn" % hz, CRANE, cues, next, heard, "tune_moment")

	next = _next_bar()
	mark = _audio.cue_log_total
	game.events.fight_phase_changed.emit("rogue_crane", 2, 2)
	_audio.advance_music(0)
	cues = _audio.cues_since(mark)
	heard = _listen(frame, _arrival_s(CRANE_HEAVY))
	_arrives("%d Hz: Gate Crane's phase 2" % hz, CRANE_HEAVY, cues, next, heard, "tune_moment")

	var other := Node3D.new()
	game.add_child(other)
	game.events.enemy_spawned.emit(other, "miniboss")
	_audio.advance_music(0)
	_listen(frame, 1.0)
	other.free()
	_audio.advance_music(0)
	heard = _listen(frame, _pass_s(CRANE_HEAVY))
	_on_loop_body("%d Hz: Gate Crane's harder pack after another miniboss comes back on its loop body" % hz, CRANE_HEAVY, heard)

	_audio.radio_play(RADIO, RADIO, true)
	_listen(frame, 1.0)
	_audio.radio_release()
	heard = _listen(frame, _pass_s(CRANE_HEAVY))
	_on_loop_body("%d Hz: Gate Crane's harder pack after the radio comes back on its loop body" % hz, CRANE_HEAVY, heard)

	game.flow.retry_stage()
	_audio.advance_music(0)
	_listen(frame, 1.0)
	var again := Node3D.new()
	game.add_child(again)
	game.events.enemy_spawned.emit(again, "rogue_crane")
	_audio.advance_music(0)
	heard = _listen(frame, _pass_s(CRANE))
	_on_loop_body("%d Hz: a retried stage's Gate Crane comes in on its loop body" % hz, CRANE, heard)
	game.queue_free()
	await process_frame


func _champion(hz: int) -> void:
	var game := await _game()
	var frame := int(44100.0 / hz)
	_listen(frame, 1.0)
	var next := _next_bar()
	var mark: int = _audio.cue_log_total
	var elite := Elite.new()
	game.add_child(elite)
	game.events.enemy_spawned.emit(elite, "plated_brute")
	_audio.advance_music(0)
	var cues: Array = _audio.cues_since(mark)
	var heard := _listen(frame, _arrival_s(CHAMPION))
	_arrives("%d Hz: a Champion joining" % hz, CHAMPION, cues, next, heard, "champion_joined")

	game.flow.retry_stage()
	_audio.advance_music(0)
	_listen(frame, 1.0)
	var again := Elite.new()
	game.add_child(again)
	game.events.enemy_spawned.emit(again, "plated_brute")
	_audio.advance_music(0)
	heard = _listen(frame, _pass_s(CHAMPION))
	_on_loop_body("%d Hz: a retried stage's Champion comes in on its loop body" % hz, CHAMPION, heard)

	again.free()
	_audio.advance_music(0)
	_listen(frame, 1.0)
	game.events.run_started.emit("striker")
	var fresh := Elite.new()
	game.add_child(fresh)
	mark = _audio.cue_log_total
	game.events.enemy_spawned.emit(fresh, "plated_brute")
	_audio.advance_music(0)
	var loops: Array = _audio.cues_since(mark).filter(func(c): return c[0] == "champion_joined" and c[2] == "loop")
	t.check("%d Hz: a new run starts a fresh fight attempt, so a Champion joining plays its build again" % hz, loops.size() == 1, str(_audio.cues_since(mark)))
	game.queue_free()
	await process_frame


# A boss record put on at the jukebox a tenth of a second past the camp band's bar line, then put
# on again a tenth of a second past its own.
func _record(hz: int) -> void:
	Ace.reset_for_tests()
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	_audio = game.presentation.audio
	_audio.set_process(false)
	await process_frame
	_audio.bake_now()
	game.ctx.calm = true
	_audio.camp_theme(true)
	_audio.advance_music(0)
	var frame := int(44100.0 / hz)
	_listen(frame, 2.0)
	for put_on in ["put on over the camp's band", "put on again while it plays"]:
		var leads: bool = _audio.engine.grid == _audio.ace and _audio.ace.section != ""
		_audio.advance_music(_next_bar() - _audio.engine.clock + 4410)
		var asked: int = _audio.engine.clock
		_audio.spin(RECORD)
		var at := _starts_at(_audio)
		t.check("%d Hz: a boss record %s starts at once, on its build" % [hz, put_on],
			leads and at - asked <= Ace.STOP_RAMP and _starts_from(_audio) == LeadIn.ENTRY,
			"band leads %s, starts in %d frames from %d" % [leads, at - asked, _starts_from(_audio)])
		var heard := _listen(frame, float(LeadIn.SAMPLES - LeadIn.ENTRY + LeadIn.BAR) / 44100.0)
		t.check("%d Hz: a boss record %s plays its build once, then loops, on the music's own grid" % [hz, put_on],
			heard["pack"] == OPENING and heard["opened"] == LeadIn.ENTRY and heard["first_loop"] == at + LeadIn.SAMPLES - LeadIn.ENTRY
			and heard["lowest_after"] >= LeadIn.loop_offset(LEADS[OPENING]) and heard["off"] == [0, 0], str(heard))
	game.queue_free()
	await process_frame


# The game, with its audio node driven by the test alone from the start, holding no pack read
# ahead by an earlier fight, in a stage whose stood-in band has taken its first section. Which
# tunes are on disk is asked of this run's tree.
func _game() -> Node:
	Ace.reset_for_tests()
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
	LeadIn.stand_in_stage(LeadIn.stage_manifest(game, 2), LeadIn.BAR)
	game.flow.enter_stage(2, Vector3.ZERO, false)
	_audio.advance_music(0)
	game.run.mass = 100.0
	var until: int = _audio.engine.clock + 3 * 44100
	while (_audio.ace == null or _audio.ace.section == "" or _audio.ace.grid_bar != LeadIn.BAR) and _audio.engine.clock < until:
		_audio.advance_music(735)
	t.check("the stage's stood-in band leads before the fight", _audio.ace != null and _audio.ace.section != "" and _audio.ace.grid_bar == LeadIn.BAR
		and _audio.engine.grid == _audio.ace, str(_audio.music_state()))
	return game


# An arrival: its pack on the playing band's next bar (next, when known) with no riser, the hit on
# that bar, the loop named build bars on, and the voice playing bars 1 to N once before it loops,
# with the band's grid on the music's own throughout.
func _arrives(label: String, pack: String, cues: Array, next: int, heard: Dictionary, kind := "boss_phase_music") -> void:
	var lead: int = LEADS[pack]
	var start := cues.filter(func(c): return c[0] == kind and c[1] == pack and c[2] == "bar")
	var drop := cues.filter(func(c): return c[0] == kind and c[1] == pack and c[2] == "loop")
	var hits := cues.filter(func(c): return c[0] == "boss_phase_changed")
	var risers := cues.filter(func(c): return c[1] == "hype_drop")
	var at := int(drop[0][3]) - lead * LeadIn.BAR if drop.size() == 1 else -1
	var named := kind == "boss_arena_entered" or (start.size() == 1 and int(start[0][3]) == at)
	t.check("%s starts %s on the band's next bar with no riser, and names its loop %d bars on" % [label, pack, lead],
		at >= 0 and (next < 0 or at == next) and named and risers.is_empty(), "next bar %d, cues %s" % [next, str(cues)])
	if kind == "boss_phase_music":
		t.check("%s hits on the bar its pack starts" % label, not hits.is_empty() and int(hits[0][3]) == at, str(hits))
	var loop := LeadIn.loop_offset(lead)
	t.check("%s plays the %d-bar build once, then loops from bar %d, on the music's own grid" % [label, lead, lead + 1],
		heard["pack"] == pack and heard["opened"] == LeadIn.ENTRY and heard["first_loop"] == at + LeadIn.SAMPLES - LeadIn.ENTRY
		and heard["lowest_after"] >= loop and heard["off"] == [0, 0], str(heard))


func _on_loop_body(label: String, pack: String, heard: Dictionary, also := true) -> void:
	var loop := LeadIn.loop_offset(LEADS[pack])
	t.check(label, also and heard["pack"] == pack and heard["opened"] == loop and heard["lowest"] >= loop and heard["off"] == [0, 0], str(heard))


# Mixes seconds of play a frame at a time and reads the drums of the pack playing at the end: the
# clip position it opened on, the clock of its first loop, the lowest position it played, and the
# ticks on which a stand-in's band put a bar or beat line, or the on-beat reading, off the music's
# own, before its first loop and after.
func _listen(frame: int, seconds: float) -> Dictionary:
	var until: int = _audio.engine.clock + roundi(44100.0 * seconds)
	var ace = null
	var opened_at := -1
	var heard := {}
	while _audio.engine.clock < until:
		var before := _pos()
		var clock: int = _audio.ace.clock if _audio.ace != null else 0
		_audio.advance_music(mini(frame, until - _audio.engine.clock))
		var entered := _entered(_audio.ace)
		if _audio.ace != ace or entered != opened_at:
			ace = _audio.ace
			opened_at = entered
			heard = {"opened": -1, "first_loop": -1, "lowest": LeadIn.SAMPLES, "lowest_after": LeadIn.SAMPLES, "off": [0, 0]}
			before = -1
		var pos := _pos()
		if heard["opened"] < 0 and pos >= 0 and entered >= 0 and ace.clock - entered < LeadIn.BAR:
			heard["opened"] = pos - (ace.clock - entered)
		if heard["opened"] < 0:
			continue
		heard["lowest"] = mini(heard["lowest"], pos)
		if before >= 0 and pos < before and heard["first_loop"] < 0:
			heard["first_loop"] = clock + LeadIn.SAMPLES - before
		elif heard["first_loop"] >= 0:
			heard["lowest_after"] = mini(heard["lowest_after"], pos)
		heard["off"][0 if heard["first_loop"] < 0 else 1] += 1 if _off_grid(ace, pos) else 0
	heard["pack"] = String(_audio.music_state()["pack"])
	return heard


# The clock the band's latest section began on, or -1.
func _entered(ace) -> int:
	if ace == null:
		return -1
	for i in range(ace.events_log.size() - 1, -1, -1):
		if ace.events_log[i][0] == "enter":
			return int(ace.events_log[i][1])
	return -1


# Whether a stand-in's band, while it leads, puts a bar or beat line off the music's own: its
# origin, next bar and next beat, and the on-beat reading, against where the drums stand.
func _off_grid(ace, pos: int) -> bool:
	if ace == null or ace.section == "" or ace.grid_bar != LeadIn.BAR or _audio.engine.grid != ace:
		return false
	var into := pos - LeadIn.ENTRY
	var since := posmod(into, LeadIn.BEAT)
	var reading := float(since - LeadIn.BEAT if 2 * since > LeadIn.BEAT else since) / 44100.0
	var on_beat: float = _audio.beat_offset_s()
	return posmod(ace.clock - ace.origin, ace.grid_bar) != posmod(into, LeadIn.BAR) or ace.next_bar() - ace.clock != posmod(-into, LeadIn.BAR) \
		or ace.next_beat() - ace.clock != posmod(-into, LeadIn.BEAT) or (is_finite(on_beat) and absf(on_beat - reading) > 0.5 / 44100.0)


func _pos() -> int:
	var drums = _drums()
	return drums.pos if drums != null else -1


func _drums():
	if _audio.ace == null:
		return null
	for v in _audio.ace.voices:
		if v.stem == "drums":
			return v
	return null


func _carried(was: int, from: int, drums) -> int:
	if drums == null:
		return -2
	var pos: int = was + _audio.ace.clock - from
	while pos >= drums.count:
		pos = drums.loop_offset + pos - drums.count
	return pos


# The bar a build swaps on: the ACE band's grid while it leads, the engine's otherwise.
func _next_bar(audio = null) -> int:
	audio = audio if audio != null else _audio
	var ace = audio.ace
	if ace != null and audio.engine.grid == ace and ace.mode != "off" and ace.section != "":
		return ace.next_bar()
	return audio.engine.next_bar()


# Seconds of one pass of a stand-in's loop body, with a bar to spare.
func _pass_s(pack: String) -> float:
	return float(LeadIn.SAMPLES - LeadIn.loop_offset(LEADS[pack]) + LeadIn.BAR) / 44100.0


# Seconds of a stand-in's build and one pass of its loop body, with a bar to spare.
func _arrival_s(pack: String) -> float:
	return float(LeadIn.SAMPLES - LeadIn.ENTRY) / 44100.0 + _pass_s(pack)
