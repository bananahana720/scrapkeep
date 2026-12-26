# smoke: solo timeout=360s
extends SceneTree

const Game := preload("res://src/game.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")
const T := preload("res://tests/support/t.gd")

# A Warden that breaks while an ultimate is in flight. The break plays its drop and its kill cadence,
# which take the music back to the stage's track at the stage's tempo; the ultimate's landing lands
# inside that drop and takes nothing away from it, whether it lands as the drop begins or well inside
# it, from the stage and from a radio record that gave the music back at the engage.
#
# An ultimate that starts and lands inside such a drop, a Warden's break or a miniboss's kill, opens
# its build inside the drop. The landing ends that build, so the stage's music plays on without it.
# A landing in the held breath before the break's drop leaves the breath and the build alone: the
# drop ends both as it starts. A drop cancelled in that breath, by a record released or by a Warden
# that takes the music from a record, takes the landed ultimate's build with it.
#
# Pumped one frame's worth at a time at 60, 90 and 120 Hz. The Oggs are gitignored, so a cloud
# checkout plays the stub tone tree: this proves the music's state, never how it sounds.

const AFTER_BREAK := 24.0
const AFTER_KILL := 20.0
# The held breath this long before the drop, in frames, leaves room to land in it and listen.
const BREATH_FRAMES := 14000
const LISTEN_FRAMES := 9000

var t := T.new("warden_break_ultimate_flight_test")


func _initialize() -> void:
	if not Array(DirAccess.get_files_at("res://assets/music_ace/spillway")).any(func(name): return name.ends_with(".ogg")):
		AceStub.install()
		print("ACE stems: stub tone tree (no Oggs in this checkout)")
	_run.call_deferred()


func _run() -> void:
	for hz in [60, 90, 120]:
		await _break_in_flight(hz, "", 0.3)
		await _break_in_flight(hz, "", 4.0)
		await _break_in_flight(hz, "roam-1-2", 0.3)
		await _lands_in_the_breath(hz)
		await _drop_cancelled_in_the_breath(hz, true)
		await _drop_cancelled_in_the_breath(hz, false)
		await _second_inside_break(hz)
		await _inside_miniboss_kill(hz)
	quit(t.verdict())


func _break_in_flight(hz: int, record: String, land_after: float) -> void:
	var label := "%d Hz, %s, landing %.1f s after the break" % [hz, "from the stage" if record == "" else "from the %s record" % record, land_after]
	var game := _boot()
	var audio = game.presentation.audio
	var engine = audio.engine
	var frame := int(44100.0 / hz)
	var stage_step: int = engine.step_len
	_pump(audio, frame, 3.3)
	if record != "":
		t.check("%s: the record plays" % label, audio.radio_play(record, record, false))
		_pump(audio, frame, 2.0)
	game.events.ultimate_started.emit("test_ultimate", "", Vector3.ZERO, Vector3.ZERO, 2.5)
	_pump(audio, frame, 0.3)
	game.events.warden_engaged.emit(1)
	_pump(audio, frame, 2.0)
	t.check("%s: the Warden's fight plays when it breaks" % label, engine.track == "warden", "engine %s/%s" % [engine.track, engine.section])
	var broke: int = engine.clock
	game.events.beacon_unsealed.emit(1)
	_pump(audio, frame, land_after)
	game.events.ultimate_landed.emit("test_ultimate", Vector3.ZERO, 1, 100.0)
	_pump(audio, frame, 1.0)
	var dropped: bool = engine.events_log.any(func(e): return e[0] == "drop_end" and int(e[1]) > broke) or engine.in_drop()
	t.check("%s: the break plays its drop" % label, dropped and engine.track == "warden", "engine %s/%s, in a drop %s" % [engine.track, engine.section, engine.in_drop()])
	_pump(audio, frame, AFTER_BREAK)
	t.check("%s: the music is back on the stage's track at the stage's tempo" % label, engine.track == "level" and engine.step_len == stage_step,
		"engine %s/%s, step %d (the stage's %d)" % [engine.track, engine.section, engine.step_len, stage_step])
	t.check("%s: the ultimate's lift is over" % label, not engine.ultimate_lift, "lift %s" % engine.ultimate_lift)
	game.queue_free()
	await process_frame


# The ultimate lands in the held breath between the break and its drop.
func _lands_in_the_breath(hz: int) -> void:
	var label := "%d Hz, landing in the held breath before the break's drop" % hz
	var game := _boot()
	var audio = game.presentation.audio
	var engine = audio.engine
	var frame := int(44100.0 / hz)
	var stage_step: int = engine.step_len
	_pump(audio, frame, 3.3)
	game.events.ultimate_started.emit("test_ultimate", "", Vector3.ZERO, Vector3.ZERO, 2.5)
	_pump(audio, frame, 0.3)
	game.events.warden_engaged.emit(1)
	_pump(audio, frame, 2.0)
	var before := _peak(audio, frame, LISTEN_FRAMES)
	t.check("%s: the fight sounds before the break" % label, before > 0.1 and not engine.band_muted, "peak %.4f, band muted %s" % [before, engine.band_muted])
	while engine.next_beat() - engine.clock < BREATH_FRAMES:
		audio.advance_music(frame)
	game.events.beacon_unsealed.emit(1)
	audio.advance_music(frame)
	t.check("%s: the break holds its breath with the ultimate's build still open" % label, engine.building() and not engine.in_drop() and engine.track_drop_ahead(),
		"building %s, in a drop %s, a track-changing drop ahead %s" % [engine.building(), engine.in_drop(), engine.track_drop_ahead()])
	game.events.ultimate_landed.emit("test_ultimate", Vector3.ZERO, 1, 100.0)
	audio.advance_music(frame)
	t.check("%s: the build runs on into the drop" % label, engine.building() and not engine.in_drop(), "building %s, in a drop %s" % [engine.building(), engine.in_drop()])
	var peak := _peak(audio, frame, LISTEN_FRAMES)
	t.check("%s: the breath holds until the drop" % label, peak < 0.001 and not engine.in_drop(), "peak %.4f over %d frames, in a drop %s" % [peak, LISTEN_FRAMES, engine.in_drop()])
	_pump(audio, frame, AFTER_BREAK)
	_plays_on(label, engine, stage_step)
	game.queue_free()
	await process_frame


# The ultimate lands in the held breath before a miniboss's kill drop, and the drop is cancelled in
# that breath: a pinned record is released, or a Warden engages and takes the music from the record.
func _drop_cancelled_in_the_breath(hz: int, release: bool) -> void:
	var label := "%d Hz, a kill drop cancelled in its breath by %s" % [hz, "a record released" if release else "a Warden's engage"]
	var game := _boot()
	var audio = game.presentation.audio
	var engine = audio.engine
	var frame := int(44100.0 / hz)
	_pump(audio, frame, 2.0)
	t.check("%s: the miniboss record plays" % label, audio.radio_play("miniboss", "miniboss", release))
	_pump(audio, frame, 1.0)
	game.events.ultimate_started.emit("test_ultimate", "", Vector3.ZERO, Vector3.ZERO, 2.0)
	_pump(audio, frame, 1.0)
	while engine.next_beat() - engine.clock < BREATH_FRAMES:
		audio.advance_music(frame)
	game.events.enemy_killed.emit("miniboss", Vector3.ZERO, 0)
	audio.advance_music(frame)
	game.events.ultimate_landed.emit("test_ultimate", Vector3.ZERO, 1, 100.0)
	audio.advance_music(frame)
	t.check("%s: the landed ultimate's build waits on the kill's drop" % label, engine.building() and not engine.in_drop() and engine.track_drop_ahead(),
		"building %s, in a drop %s, a track-changing drop ahead %s" % [engine.building(), engine.in_drop(), engine.track_drop_ahead()])
	if release:
		audio.radio_release()
	else:
		game.events.warden_engaged.emit(1)
	audio.advance_music(frame)
	t.check("%s: the drop is gone" % label, not engine.track_drop_ahead() and not engine.in_drop(),
		"a track-changing drop ahead %s, in a drop %s" % [engine.track_drop_ahead(), engine.in_drop()])
	t.check("%s: the build went with it" % label, not engine.building(), "building %s, level %.2f" % [engine.building(), engine.build_level()])
	_pump(audio, frame, AFTER_KILL)
	t.check("%s: no build plays on" % label, engine.build_level() < 1.0, "building %s, level %.2f, engine %s/%s" % [engine.building(), engine.build_level(), engine.track, engine.section])
	game.queue_free()
	await process_frame


# A second ultimate that starts and lands inside the break's drop.
func _second_inside_break(hz: int) -> void:
	var label := "%d Hz, a second ultimate inside the break's drop" % hz
	var game := _boot()
	var audio = game.presentation.audio
	var engine = audio.engine
	var frame := int(44100.0 / hz)
	var stage_step: int = engine.step_len
	_pump(audio, frame, 3.3)
	game.events.ultimate_started.emit("test_ultimate", "", Vector3.ZERO, Vector3.ZERO, 2.5)
	_pump(audio, frame, 0.3)
	game.events.warden_engaged.emit(1)
	_pump(audio, frame, 2.0)
	game.events.beacon_unsealed.emit(1)
	_pump(audio, frame, 0.3)
	game.events.ultimate_landed.emit("test_ultimate", Vector3.ZERO, 1, 100.0)
	_pump(audio, frame, 1.0)
	game.events.ultimate_started.emit("test_ultimate", "", Vector3.ZERO, Vector3.ZERO, 2.5)
	_pump(audio, frame, 2.5)
	t.check("%s: it builds inside the drop" % label, engine.building() and engine.in_drop() and engine.track == "warden",
		"engine %s/%s, in a drop %s, building %s" % [engine.track, engine.section, engine.in_drop(), engine.building()])
	game.events.ultimate_landed.emit("test_ultimate", Vector3.ZERO, 1, 100.0)
	_pump(audio, frame, AFTER_BREAK)
	_plays_on(label, engine, stage_step)
	game.queue_free()
	await process_frame


# An ultimate that starts and lands inside a miniboss's kill drop.
func _inside_miniboss_kill(hz: int) -> void:
	var label := "%d Hz, an ultimate inside a miniboss's kill drop" % hz
	var game := _boot()
	var audio = game.presentation.audio
	var engine = audio.engine
	var frame := int(44100.0 / hz)
	var stage_step: int = engine.step_len
	_pump(audio, frame, 3.3)
	var miniboss := Node3D.new()
	game.add_child(miniboss)
	game.events.enemy_spawned.emit(miniboss, "miniboss")
	_pump(audio, frame, 3.0)
	t.check("%s: the miniboss's music plays" % label, engine.track == "miniboss", "engine %s/%s" % [engine.track, engine.section])
	game.events.enemy_killed.emit("miniboss", Vector3.ZERO, 0)
	_pump(audio, frame, 0.8)
	game.events.ultimate_started.emit("test_ultimate", "", Vector3.ZERO, Vector3.ZERO, 2.0)
	_pump(audio, frame, 2.0)
	t.check("%s: it builds inside the drop" % label, engine.building() and engine.in_drop(),
		"engine %s/%s, in a drop %s, building %s" % [engine.track, engine.section, engine.in_drop(), engine.building()])
	game.events.ultimate_landed.emit("test_ultimate", Vector3.ZERO, 1, 100.0)
	_pump(audio, frame, AFTER_KILL)
	_plays_on(label, engine, stage_step)
	game.queue_free()
	await process_frame


# The loudest sample the engine renders over the next frames.
func _peak(audio, frame: int, frames: int) -> float:
	var peak := 0.0
	var until: int = audio.engine.clock + frames
	while audio.engine.clock < until:
		audio.advance_music(mini(frame, until - audio.engine.clock))
		for sample: Vector2 in audio.engine.out_music:
			peak = maxf(peak, maxf(absf(sample.x), absf(sample.y)))
	return peak


func _plays_on(label: String, engine, stage_step: int) -> void:
	t.check("%s: the landing ends the ultimate's build" % label, not engine.building(), "building %s, level %.2f" % [engine.building(), engine.build_level()])
	t.check("%s: the music is back on the stage's track at the stage's tempo" % label, engine.track == "level" and engine.step_len == stage_step and not engine.in_drop(),
		"engine %s/%s, step %d (the stage's %d), in a drop %s" % [engine.track, engine.section, engine.step_len, stage_step, engine.in_drop()])
	t.check("%s: the ultimate's lift is over" % label, not engine.ultimate_lift, "lift %s" % engine.ultimate_lift)


func _boot() -> Game:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(0)
	game.player.set_frozen(true)
	game.run.mass = 100.0
	var audio = game.presentation.audio
	audio.bake_now()
	audio.set_process(false)
	audio.advance_music(0)
	return game


func _pump(audio, frame: int, seconds: float) -> void:
	var until: int = audio.engine.clock + roundi(44100.0 * seconds)
	while audio.engine.clock < until:
		audio.advance_music(mini(frame, until - audio.engine.clock))
