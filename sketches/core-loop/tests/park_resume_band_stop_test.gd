extends SceneTree

const Sample := preload("res://tests/support/park_sample.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")
const Game := preload("res://src/game.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const MusicRows := preload("res://src/presentation/music_rows.gd")
const ParkRiser := preload("res://tests/support/park_riser.gd")
const T := preload("res://tests/support/t.gd")

# A park event's drop, booked again when the stage resumes from a pause, lands on the bar of the
# music that keeps time, also when the band stopped in the music's last pump. The engine keeps the
# stopped band as its grid until its next pump, and a band that has stopped keeps no time: the
# synth's own bar answers, so the drop lands on the synth's next bar once the event starts, never
# on the bare landing sample. The plunge pool flood on the dam is announced, the game paused, the
# band stopped inside one pump, and the game resumed before the music pumps again. The band plays
# the stub tone tree; the music is pumped by the test, a physics frame's worth per physics frame,
# at 60, 90 and 120 Hz.

const EVENT := "plunge_pool_flood"

var _t := T.new("park_resume_band_stop_test")
var _drop := ParkRiser.dam_cue(EVENT, "land")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var rate := Engine.physics_ticks_per_second
	var stems := MusicRows.stem_dir
	AceStub.install()
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _resume(hz)
	Engine.physics_ticks_per_second = rate
	MusicRows.stem_dir = stems
	quit(_t.verdict())


func _resume(hz: int) -> void:
	var label := "%d Hz" % hz
	var frame := roundi(Harmony.RATE / hz)
	var game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	# The shipped row is off; this run's copy is switched on as the sample.
	Sample.switch_on(game.ctx.terrain.map_for(1).park, ["plunge_pool_flood"])
	game.flow.press_start()
	game.flow.choose_class(0)
	game.player.set_frozen(true)
	var audio = game.presentation.audio
	var engine = audio.engine
	audio.set_process(false)
	audio.bake_now()
	var announced := [false]
	var started := {}
	game.events.event_announced.connect(func(id, _seconds, _at):
		if id == EVENT:
			announced[0] = true)
	game.events.event_started.connect(func(id):
		if id == EVENT and started.is_empty():
			started.merge({"clock": engine.clock, "bar": engine.next_bar(engine.clock),
				"band": engine.grid != null and engine.grid.keeps_time()}))
	game.world.director.stage_time = game.world.director.TIER_SECONDS
	for i in 240:
		await physics_frame
		audio.advance_music(frame)
		if announced[0]:
			break
	if not _t.check("%s: the dam announces the flood" % label, announced[0], ""):
		await _drop_game(game)
		return
	if not _t.check("%s: a band leads the stage" % label, audio.ace != null and engine.grid == audio.ace and audio.ace.keeps_time(),
		str(audio.music_state())):
		await _drop_game(game)
		return

	game.toggle_pause()
	audio.ace.stop_at(engine.clock + 1)
	audio.advance_music(frame)
	_t.check("%s: the band stopped in that pump and is still the engine's grid" % label,
		paused and engine.grid == audio.ace and not audio.ace_playing() and not audio.ace.keeps_time(),
		"paused %s, grid is band %s, band playing %s" % [paused, engine.grid == audio.ace, audio.ace_playing()])
	var suspended: float = game.world.events.stage_time
	game.toggle_pause()
	for i in 10:
		await physics_frame
		if game.world.events.stage_time > suspended:
			break
	_t.check("%s: the stage resumes before the music pumps again" % label, game.world.events.stage_time > suspended, "")

	var drops: Array = []
	for i in 30 * hz:
		await physics_frame
		audio.advance_music(frame)
		drops = engine.park_cue_log.filter(func(cue): return cue.owner == EVENT and cue.id == _drop)
		if not drops.is_empty():
			break
	_t.check("%s: the flood starts and its drop plays once" % label, not started.is_empty() and drops.size() == 1,
		"started %s, drops %s" % [str(started), str(drops.map(func(cue): return cue.at))])
	if not started.is_empty() and drops.size() == 1:
		_t.eq("%s: the drop lands on the next bar of the music keeping time as the flood starts (%s)"
			% [label, "the band" if started.band else "the synth"], int(drops[0].at), int(started.bar))
	await _drop_game(game)


func _drop_game(game) -> void:
	game.queue_free()
	for i in 2:
		await process_frame
