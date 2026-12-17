extends SceneTree

const Game := preload("res://src/game.gd")
const Audio := preload("res://src/presentation/audio.gd")
const Ace := preload("res://src/presentation/ace_sequencer.gd")
const MusicRows := preload("res://src/presentation/music_rows.gd")
const TuneMoments := preload("res://src/presentation/tune_moments.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const LeadIn := preload("res://tests/support/lead_in_packs.gd")
const T := preload("res://tests/support/t.gd")

# A harder fight phase arrives with its pack's written lead-in: the pack starts on the next bar,
# plays bars 1 to N once and drops into its loop at bar N+1. The last phase plays no canned riser
# over a pack that brings its own build, and the phase-change hit stays on the bar the pack starts,
# not the drop. The plan and the cue log name the bar the loop body starts on. Nothing else that
# starts a fight pack replays a lead-in: the boss's opening pack on arena entry and on a retry, a
# radio let go mid-fight, the finale arriving through a held radio, a phase that names the pack
# already playing, a pause, a miniboss moment coming back after another, all come in on the loop
# body. A miniboss's harder pack is read ahead when the miniboss arrives, so its phase change
# loads nothing.
#
# Brindle's and Gate Crane No. 14's packs are stood in by chirp packs with a lead-in
# (tests/support/lead_in_packs.gd), driven through the real seams and the real mix
# (audio.advance_music) one frame's worth of samples at a time at 60, 90 and 120 Hz.

const OPENING := "anthem-brindle"
const HEAVY := "anthem-brindle-heavy"
const FINAL := "anthem-brindle-heavier"
const CRANE_HEAVY := "anthem-gate-crane-heavy"
const LEADS := {OPENING: 2, HEAVY: 2, FINAL: 4, CRANE_HEAVY: 4}
const RADIO := "roam-1-1"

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


func _initialize() -> void:
	LeadIn.install()
	for id in LEADS:
		LeadIn.stand_in(id, LEADS[id])
	_run.call_deferred()


func _run() -> void:
	_plans()
	for hz in [60, 90, 120]:
		await _brindle(hz)
		await _crane(hz)
	for id in LEADS:
		LeadIn.remove(id)
	MusicRows.stem_dir = ""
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
	var p2: Dictionary = a.phase_music(2)
	t.check("phase 2 arriving starts its pack from the top and names its drop two bars on",
		_starts_from(a) == LeadIn.ENTRY and p2.get("loop_at") == int(p2.get("at", -1)) + 2 * LeadIn.BAR, "%s, from %d" % [str(p2), _starts_from(a)])
	var next := _next_bar(a)
	var p3: Dictionary = a.phase_music(3)
	var riser := a.cue_log.filter(func(c): return c[1] == "hype_drop")
	t.check("the last phase arriving plays no riser, starts on the next bar and names its drop four bars on",
		riser.is_empty() and p3.get("hype") == false and p3.get("at") == next and p3.get("loop_at") == int(p3.get("at", -1)) + 4 * LeadIn.BAR
		and _starts_from(a) == LeadIn.ENTRY, "%s, next bar %d, from %d, risers %s" % [str(p3), next, _starts_from(a), str(riser)])
	a.free()
	events.free()


# The clip position the band's next section opens on.
func _starts_from(audio) -> int:
	return int(audio.ace.pending.get("entry", -1)) if audio.ace != null else -1


func _brindle(hz: int) -> void:
	var game := await _game()
	var frame := int(44100.0 / hz)
	game.flow.enter_boss(Vector3.ZERO)
	_audio.advance_music(0)
	game.boss.set_physics_process(false)
	var heard := _listen(frame, 1.0)
	_on_loop_body("%d Hz: arena entry starts the opening pack on its loop body" % hz, OPENING, heard)

	var next := _next_bar()
	var mark: int = _audio.cue_log_total
	game.boss.jump_to_phase(2)
	_audio.advance_music(0)
	var cues: Array = _audio.cues_since(mark)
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

	var ace = _audio.ace
	var drums = _drums()
	var was: int = drums.pos if drums != null else -1
	var from: int = ace.clock
	mark = _audio.cue_log_total
	var plan: Dictionary = _audio.phase_music(4)
	paused = true
	_listen(frame, 1.0)
	paused = false
	_listen(frame, 1.0)
	var carried := _carried(was, from, drums)
	var risers: Array = _audio.cues_since(mark).filter(func(c): return c[1] == "hype_drop")
	t.check("%d Hz: phase 4 names the finale again, and it carries on through a pause without starting over" % hz,
		_audio.ace == ace and _drums() == drums and drums.pos == carried and risers.is_empty() and plan.get("hype") == false and plan.get("loop_at") == plan.get("at"),
		"drums at %d, %d if carried on; plan %s; risers %s" % [drums.pos if drums != null else -1, carried, str(plan), str(risers)])

	game.flow.retry_stage()
	_audio.advance_music(0)
	heard = _listen(frame, 1.0)
	_on_loop_body("%d Hz: a retried fight starts the opening pack on its loop body" % hz, OPENING, heard)
	game.boss.jump_to_phase(2)
	_audio.advance_music(0)
	_listen(frame, 1.0)
	next = _next_bar()
	mark = _audio.cue_log_total
	game.boss.jump_to_phase(3)
	_audio.advance_music(0)
	cues = _audio.cues_since(mark)
	heard = _listen(frame, _arrival_s(FINAL))
	_arrives("%d Hz: the finale after a retry" % hz, FINAL, cues, next, heard)
	game.queue_free()
	await process_frame


func _crane(hz: int) -> void:
	var game := await _game()
	_audio.tune_available = func(id: String) -> bool: return TuneMoments.TUNES.has(id) and MusicRows.pack_on_disk(TuneMoments.manifest_of(id))
	var frame := int(44100.0 / hz)
	_listen(frame, 1.0)
	var heavy: String = MusicRows.resolve(CRANE_HEAVY)["ace_manifest"]
	var cold := not Ace.kept(heavy)
	var crane := Node3D.new()
	game.add_child(crane)
	game.events.enemy_spawned.emit(crane, "rogue_crane")
	_audio.advance_music(0)
	var frames := 0
	while not Ace.kept(heavy) and frames < 600:
		await process_frame
		frames += 1
	t.check("%d Hz: Gate Crane's harder pack is read ahead when it arrives, before its phase changes" % hz, Ace.kept(heavy) and (cold or hz != 60),
		"%s before it arrived, %s after %d frames" % ["not held" if cold else "already held", "held" if Ace.kept(heavy) else "not held", frames])
	_listen(frame, 1.0)

	# A moment swaps on the engine's own bar (_refresh_moment), as it always has.
	var next: int = _audio.engine.next_bar()
	var mark: int = _audio.cue_log_total
	game.events.fight_phase_changed.emit("rogue_crane", 2, 2)
	_audio.advance_music(0)
	var cues: Array = _audio.cues_since(mark)
	var heard := _listen(frame, _arrival_s(CRANE_HEAVY))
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
	crane.free()
	game.queue_free()
	await process_frame


func _game() -> Node:
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	await process_frame
	_audio = game.presentation.audio
	_audio.bake_now()
	_audio.set_process(false)
	game.ctx.calm = true
	Harness.start_run(game)
	_audio.advance_music(0)
	game.flow.enter_stage(2, Vector3.ZERO, false)
	_audio.advance_music(0)
	game.run.mass = 100.0
	return game


# A phase arriving: its pack on the bar after the event with no riser, the hit on that bar, the
# drop named N bars on, and the voice playing bars 1 to N once before it loops.
func _arrives(label: String, pack: String, cues: Array, next: int, heard: Dictionary, kind := "boss_phase_music") -> void:
	var lead: int = LEADS[pack]
	var start := cues.filter(func(c): return c[0] == kind and c[1] == pack and c[2] == "bar")
	var drop := cues.filter(func(c): return c[0] == kind and c[1] == pack and c[2] == "loop")
	var hits := cues.filter(func(c): return c[0] == "boss_phase_changed")
	var risers := cues.filter(func(c): return c[1] == "hype_drop")
	var at := int(start[0][3]) if not start.is_empty() else -1
	t.check("%s starts %s on the next bar with no riser" % [label, pack],
		at >= 0 and (next < 0 or at == next) and risers.is_empty(), "next bar %d, cues %s" % [next, str(cues)])
	t.check("%s names its drop %d bars on" % [label, lead], not drop.is_empty() and int(drop[0][3]) == at + lead * LeadIn.BAR, str(drop))
	if kind == "boss_phase_music":
		t.check("%s hits on the bar its pack starts" % label, not hits.is_empty() and int(hits[0][3]) == at, str(hits))
	var loop := LeadIn.loop_offset(lead)
	t.check("%s plays the %d-bar lead-in once, then loops from bar %d" % [label, lead, lead + 1],
		heard["pack"] == pack and heard["opened"] == LeadIn.ENTRY and heard["first_loop"] == at + LeadIn.SAMPLES - LeadIn.ENTRY and heard["lowest_after"] >= loop,
		str(heard))


func _on_loop_body(label: String, pack: String, heard: Dictionary) -> void:
	var loop := LeadIn.loop_offset(LEADS[pack])
	t.check(label, heard["pack"] == pack and heard["opened"] == loop and heard["lowest"] >= loop, str(heard))


# Mixes seconds of play a frame at a time and reads the drums of the pack playing at the end: the
# clip position it opened on, the clock of its first loop, and the lowest position it played.
func _listen(frame: int, seconds: float) -> Dictionary:
	var until: int = _audio.engine.clock + roundi(44100.0 * seconds)
	var ace = null
	var heard := {}
	while _audio.engine.clock < until:
		var before := _pos()
		var clock: int = _audio.ace.clock if _audio.ace != null else 0
		_audio.advance_music(mini(frame, until - _audio.engine.clock))
		if _audio.ace != ace:
			ace = _audio.ace
			heard = {"opened": -1, "first_loop": -1, "lowest": LeadIn.SAMPLES, "lowest_after": LeadIn.SAMPLES}
			before = -1
		var pos := _pos()
		if heard["opened"] < 0 and pos >= 0:
			heard["opened"] = _opened_at(ace)
		if heard["opened"] < 0:
			continue
		heard["lowest"] = mini(heard["lowest"], pos)
		if before >= 0 and pos < before and heard["first_loop"] < 0:
			heard["first_loop"] = clock + LeadIn.SAMPLES - before
		elif heard["first_loop"] >= 0:
			heard["lowest_after"] = mini(heard["lowest_after"], pos)
	heard["pack"] = String(_audio.music_state()["pack"])
	return heard


func _opened_at(ace) -> int:
	for e in ace.events_log:
		if e[0] == "enter":
			return _pos() - (ace.clock - int(e[1])) if ace.clock - int(e[1]) < LeadIn.BAR else -1
	return -1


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


# The bar a boss phase swaps on: the ACE band's grid while it leads, the engine's otherwise.
func _next_bar(audio = null) -> int:
	audio = audio if audio != null else _audio
	var ace = audio.ace
	if ace != null and audio.engine.grid == ace and ace.mode != "off" and ace.section != "":
		return ace.next_bar()
	return audio.engine.next_bar()


# Seconds of one pass of a stand-in's loop body, with a bar to spare.
func _pass_s(pack: String) -> float:
	return float(LeadIn.SAMPLES - LeadIn.loop_offset(LEADS[pack]) + LeadIn.BAR) / 44100.0


# Seconds of a stand-in's lead-in and one pass of its loop body, with a bar to spare.
func _arrival_s(pack: String) -> float:
	return float(LeadIn.SAMPLES - LeadIn.ENTRY) / 44100.0 + _pass_s(pack)
