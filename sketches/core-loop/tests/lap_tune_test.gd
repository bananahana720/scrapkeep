extends SceneTree
# guards: src/presentation/audio.gd sample_run_parameters _begin_lap _tend_set _on_flow_changed _end_lap

# PLANT --plant-no-tune -> [the ride: the park tune plays]

# What the band plays from a won run to the title: the quiet run-end music under the pictures, the tune
# MusicRows.LAP_TUNE names, whole and from a bar line, on the ride, the quiet music again under the numbers
# and supper, then the title's. The run wins on a nearly broken hull, so the last fight's muffling would be
# heard on the ride if it stayed. Leaving the ride for the title or for a stage takes its band along.
# The band plays the stub tone tree and the test pumps the music.

const AceStub := preload("res://tests/support/ace_stub.gd")
const Game := preload("res://src/game.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
const MusicEngine := preload("res://src/presentation/music_engine.gd")
const MusicRows := preload("res://src/presentation/music_rows.gd")
const StageDefs := preload("res://src/core/stage_defs.gd")
const RadioTakes := preload("res://src/core/radio_takes.gd")
const TuneMoments := preload("res://src/presentation/tune_moments.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const VictoryLap := preload("res://src/world/victory_lap.gd")
const T := preload("res://tests/support/t.gd")

const FRAME := 2048
const RIDE_PACK := "spillway"
const RECORD := "take-well-oiled-machine"

var _t := T.new("lap_tune_test")
var _game
var _audio


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var stems := MusicRows.stem_dir
	AceStub.install()
	_game = Game.new()
	_game.test_mode = true
	_game.table = "default"
	root.add_child(_game)
	await _frames(5)
	_game.bot_driven = false
	_game.ctx.calm = true
	_audio = _game.presentation.audio
	_audio.set_process(false)
	_audio.bake_now()
	# A won run earns a radio record, and the radio plays a new record at once. Here all are known, so the ride's own
	# tune is judged; _record_on_the_ride plays one on purpose.
	for take in RadioTakes.takes():
		_game.ctx.profile.hear_tune(String(take["id"]))
	if T.plant_active("--plant-no-tune"):
		_audio.lap_tune = ""
	await _whole_way()
	await _record_on_the_ride()
	await _left_for_title()
	await _left_for_stage()
	await _pictures_skipped_at_once()
	await _pictures_skipped_on_the_synth()
	await _no_row()
	MusicRows.stem_dir = stems
	_game.free()
	quit(_t.verdict())


func _whole_way() -> void:
	await _win()
	_pump_bars(6)
	_t.eq("under the pictures the quiet music plays", _pack(), "summary")
	_t.check("fixture: the broken hull muffles the band", await _muffled())
	_t.check("fixture: and the band is whole again before the pictures end", not await _muffled(3.0))
	var bar := _ride()
	_t.eq("the ride: the park tune plays", _pack(), RIDE_PACK)
	_t.eq("the ride: it starts on the next bar line", _entered_at(), bar)
	_t.eq("the ride: at its full part", _audio.ace.section, "travel")
	_t.eq("the ride: the engine is in play", _audio.engine.mode, MusicEngine.PLAY)
	_pump_bars(8)
	_t.check("the ride: every part of the band is whole", _audio.ace.voices.size() == 3
		and _audio.ace.voices.all(func(v): return is_equal_approx(v.gain, 1.0)), str(_audio.ace.voices.map(func(v): return [v.stem, v.gain])))
	_t.check("fixture: the hull is still nearly broken", _game.run.hp < _game.run.max_hp * 0.3)
	# Long enough for low health to be allowed a new moment (MixRows.LOW_HEALTH gap_s) by the time the numbers come.
	_t.check("the ride: nothing muffles the band", not await _muffled(float(MixRows.LOW_HEALTH["gap_s"])))
	_t.eq("the ride: the mix is that of open play", _audio.mix_state(), "roam")
	_t.check("fixture: the set director is on", _audio.set_director_on())
	var booked := -1
	for i in ceili(2.0 * float(_audio.engine.bar_len()) / FRAME):
		_audio.advance_music(FRAME)
		booked = maxi(booked, _audio.step_set_for_tests())
	_t.eq("the ride: the set director rests over two bars, so no part is taken out of the tune", booked, -1)
	var find := TuneMoments.find_tune("flume_weir_cache")
	_t.check("fixture: the find has a tune to play", TuneMoments.available(find), find)
	_audio.tune_found("flume_weir_cache")
	_pump_bars(2)
	_t.eq("the ride: nothing found takes its band", _pack(), RIDE_PACK)
	_game.flow.lap.leave()
	_game.flow.physics_step(VictoryLap.LEAVE_SECONDS + 0.1)
	_t.eq("fixture: the numbers follow the ride", _game.flow.state_name(), "summary")
	bar = _audio.engine.next_bar()
	_pump_bars(2)
	_t.eq("under the numbers the quiet music is back", _pack(), "summary")
	_t.eq("and it comes on a bar line", _entered_at(), bar)
	_t.eq("and the engine rests", _audio.engine.mode, MusicEngine.IDLE)
	_t.check("under the numbers the old low health does not muffle it again", not await _muffled())
	_game.flow.go_to_supper()
	_pump_bars(2)
	_t.check("supper is served", _game.screens.ending_open())
	_t.eq("under supper the quiet music plays", _pack(), "summary")
	_game.screens.ending_sequence.skip()
	_pump_bars(2)
	_t.eq("supper ends at the title", _game.flow.state_name(), "title")
	_t.check("the title plays its own tune", _pack().begins_with("title"), _pack())


# A record the radio plays on the ride ends with it.
func _record_on_the_ride() -> void:
	await _win()
	_pump_bars(6)
	_ride()
	_audio.radio_play(RECORD, RadioTakes.record_of(RECORD), false)
	_pump_bars(2)
	_t.eq("a record on the ride: it plays", _pack(), RECORD)
	_game.flow.lap.leave()
	_game.flow.physics_step(VictoryLap.LEAVE_SECONDS + 0.1)
	_pump_bars(2)
	_t.eq("a record on the ride: under the numbers the quiet music is back", _pack(), "summary")
	_t.eq("a record on the ride: the radio holds nothing", _audio.radio_hold, "")
	_game.flow.show_title()
	_pump_bars(1)


func _left_for_title() -> void:
	await _win()
	_pump_bars(6)
	_ride()
	_game.flow.show_title()
	_pump_bars(2)
	_t.check("left for the title: the title's tune plays", _pack().begins_with("title"), _pack())
	_t.eq("left for the title: the engine rests", _audio.engine.mode, MusicEngine.IDLE)
	_t.check("left for the title: the ride no longer speaks for the band", _audio.sample_run_parameters().is_empty())


func _left_for_stage() -> void:
	await _win()
	_pump_bars(6)
	_ride()
	_game.flow.enter_stage(3, Vector3.ZERO, false)
	_pump_bars(3)
	_t.eq("left for a stage: the stage's band plays", _pack(), "dig-upper")
	_t.check("left for a stage: play speaks for the band again", _audio.sample_run_parameters().has("speed"))


# The pictures skipped while the run's end is still booked ahead: nothing of it cuts into the ride.
func _pictures_skipped_at_once() -> void:
	await _win()
	_ride()
	_pump_bars(8)
	_t.eq("pictures skipped at once: the park tune plays on", _pack(), RIDE_PACK)
	_t.eq("pictures skipped at once: the engine stays in play", _audio.engine.mode, MusicEngine.PLAY)
	_game.flow.show_title()
	_pump_bars(1)


# The synth counts its own bars, so on it the ride starts before the end the run booked is due.
func _pictures_skipped_on_the_synth() -> void:
	_game.tuning.set_option(Tuning.MUSIC_KEY, "synth")
	await _win()
	_ride()
	_t.eq("skipped at once on the synth: no recorded band plays", _pack(), "")
	_t.eq("skipped at once on the synth: the ride is in play", _audio.engine.mode, MusicEngine.PLAY)
	_pump_bars(12)
	_t.eq("skipped at once on the synth: the engine stays in play", _audio.engine.mode, MusicEngine.PLAY)
	_t.eq("skipped at once on the synth: the ride's music plays on", _audio.engine.track, "level")
	_game.flow.show_title()
	_pump_bars(1)
	_game.tuning.set_option(Tuning.MUSIC_KEY, "ace")


func _no_row() -> void:
	_audio.lap_tune = ""
	await _win()
	_pump_bars(6)
	_ride()
	_t.eq("no tune named: the quiet music runs on over the ride", _pack(), "summary")
	_game.flow.show_title()
	_pump_bars(1)


# A run won on a nearly broken hull, up to the pictures.
func _win() -> void:
	var flow = _game.flow
	if flow.state_name() != "title":
		flow.show_title()
	flow.press_start()
	flow.choose_class(1)
	await _frames(3)
	flow.enter_stage(StageDefs.COUNT, Vector3.ZERO, false)
	await _frames(3)
	_pump_bars(2)
	flow.enter_boss(Vector3.ZERO)
	_game.run.hp = _game.run.max_hp * 0.1
	_game.events.boss_defeated.emit()
	flow.physics_step(flow.VICTORY_SECONDS + flow.victory_veil + flow.WIN_TELL_CAP + 0.01)
	_t.check("fixture: the pictures are up", _game.screens.ending_open())


# Ends the pictures and plays two bars of the ride; returns the bar line the band was to start on.
func _ride() -> int:
	_audio.advance_music(FRAME)
	_game.screens.ending_sequence.skip()
	_t.eq("fixture: the ride is on", _game.flow.state_name(), "lap")
	var bar: int = _audio.engine.next_bar()
	_pump_bars(2)
	return bar


# Whether the music's low-pass is closed once the mix has had this many seconds to settle.
func _muffled(seconds := 1.0) -> bool:
	_audio.set_process(true)
	var until: float = _audio.clock + seconds
	while _audio.clock < until:
		await physics_frame
	_audio.set_process(false)
	return bool(_audio.music_dsp.snapshot()["lpf_enabled"])


func _pack() -> String:
	return String(_audio.music_state()["pack"])


func _entered_at() -> int:
	for i in range(_audio.ace.events_log.size() - 1, -1, -1):
		if _audio.ace.events_log[i][0] == "enter":
			return int(_audio.ace.events_log[i][1])
	return -1


func _pump_bars(bars: int) -> void:
	for i in ceili(bars * float(_audio.engine.bar_len()) / FRAME):
		_audio.advance_music(FRAME)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame
