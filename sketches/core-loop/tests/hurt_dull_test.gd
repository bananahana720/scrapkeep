extends SceneTree

@warning_ignore_start("return_value_discarded")

# Rule: every hurt makes the music and all effects but warnings and the ball's own blows go dull for a moment, a bad one
# also sets those effects further back. It comes at most every gap_s, a bad one is never held up by a small one, it gives way
# to the moment in which health falls to low, and it is over with the scene, the run and a pause.
const Game := preload("res://src/game.gd")
const Audio := preload("res://src/presentation/audio.gd")
const Presentation := preload("res://src/presentation/presentation.gd")
const Context := preload("res://src/core/context.gd")
const RunState := preload("res://src/core/run_state.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
const T := preload("res://tests/support/t.gd")

const ROW := MixRows.HURT_DULL
const MUSIC := ["Music", "StingerMusic", "Ambient"]

var _t := T.new("hurt_dull_test")
var _game: Game
var _audio: Audio
var _run: RunState
var _events: Context.GameEvents
var _full := 0.0
# What is waited for, frame by frame: [label, true when it is there, what then].
var _next: Array = []
var _frames := 0


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)


func _process(_delta: float) -> bool:
	if not _next.is_empty():
		_frames += 1
		var arrived: Callable = _next[0][1]
		var there: bool = arrived.call()
		if not there and _frames < 3000:
			return false
		var step: Array = _next.pop_front()
		_t.check(step[0], there, "%s %s after %d frames" % [_now(), _music(), _frames])
		_frames = 0
		var then: Callable = step[2]
		then.call()
		if _next.is_empty():
			_game.free()
			quit(_t.verdict())
			return true
		return false
	if _game.flow == null or _game.presentation == null:
		return false
	var shown: Presentation = _game.presentation
	_audio = shown.audio
	_audio.sound_ready = true
	_run = _ctx().run
	_events = _ctx().events
	_run.stage = 1
	_run.armor_mode = false
	_full = DamageRule.ordinary(LandingBook.hit_share(1))
	_who()
	_shape()
	_series()
	_lasting()
	_ends()
	_low_health()
	return false


func _ctx() -> Context:
	return _game.ctx


# Health full, in play, nothing on the buses, no hurt in the last seconds.
func _fresh() -> void:
	paused = false
	_events.flow_changed.emit("stage")
	_run.hp = _run.max_hp
	_audio.hurt_dull.stop()


func _hurt(share := 1.0) -> void:
	_audio.clock += 1.0
	_audio.clear_sound_gap()
	_events.player_hit.emit(_full * share, "test")


func _pass(seconds: float) -> void:
	while seconds > 0.0:
		_audio.tend_hurt(minf(seconds, 0.01))
		seconds -= 0.01


func _now() -> Dictionary:
	return _audio.hurt_dull.snapshot()


func _is(place: String, hz: float, db: float) -> bool:
	var at: Dictionary = _now()[place]
	return absf(at["hz"] - hz) < hz * 0.01 and absf(at["db"] - db) < 0.05 and at["on"]


func _dull(others_db: float) -> bool:
	return MUSIC.all(func(place: String) -> bool: return _is(place, ROW["hz"], ROW["db"])) and _is(MixRows.OTHERS_BUS, ROW["hz"], others_db)


func _open() -> bool:
	return _now().values().all(func(at: Dictionary) -> bool: return not at["on"])


func _low_passes(bus: String) -> int:
	var i := AudioServer.get_bus_index(bus)
	return range(AudioServer.get_bus_effect_count(i)).filter(func(k: int) -> bool: return AudioServer.get_bus_effect(i, k) is AudioEffectLowPassFilter).size()


func _who() -> void:
	_t.eq("shots and small effects pass through the bus that goes dull", ["SfxShots", MixRows.REST_BUS].map(func(bus: String) -> String: return String(AudioServer.get_bus_send(AudioServer.get_bus_index(bus)))), [MixRows.OTHERS_BUS, MixRows.OTHERS_BUS])
	_t.eq("warnings and what the ball strikes go past it", ["SfxWarn", "SfxHits"].map(func(bus: String) -> String: return String(AudioServer.get_bus_send(AudioServer.get_bus_index(bus)))), ["SFX", "SFX"])
	_t.eq("and nothing on their way closes", ["SfxWarn", "SfxHits", "SFX", "Master"].map(_low_passes), [0, 0, 0, 0])
	_t.eq("a blow of the ball is among them, a shot is not", [_audio.cue_lane("enemy_struck", "hit_thwack"), _audio.cue_lane("slammed", "slam_boom"), _audio.cue_lane("shot_fired", "weapon_zap")], ["hits", "hits", "rest"])
	var counts := func() -> Array: return (MUSIC + [MixRows.OTHERS_BUS]).map(func(bus: String) -> int: return AudioServer.get_bus_effect_count(AudioServer.get_bus_index(bus)))
	var before: Array = counts.call()
	_audio.hurt_dull.setup()
	_t.eq("a second setup adds nothing", counts.call(), before)


func _shape() -> void:
	var deep: float = ROW["db"] + ROW["bad_db"]
	_fresh()
	_t.check("with no hurt every filter is off", _open(), str(_now()))
	_hurt()
	_t.check("being hurt a lot closes them at once, the effects deeper", _dull(deep), str(_now()))
	_t.check("the ball's own blow keeps its level", ["ball_blow", "hit_thwack", "slam_boom"].all(func(id: String) -> bool: return _audio.room_offset_of(id) == 0.0))
	_pass(float(ROW["hold_s"]) - 0.02)
	_t.check("they stay closed for the body of the blow", _dull(deep), str(_now()))
	_pass(0.02 + float(ROW["back_s"]) * 0.5)
	_t.check("then open evenly", _is("Music", sqrt(float(ROW["hz"]) * 20000.0), float(ROW["db"]) * 0.5), str(_now()))
	_pass(float(ROW["back_s"]) * 0.5 + 0.02)
	_t.check("and are off after %.2f s" % (float(ROW["hold_s"]) + float(ROW["back_s"])), _open(), str(_now()))
	_fresh()
	_hurt(0.3)
	_t.check("being hurt a little closes them as far, with the effects no deeper than the music", _dull(ROW["db"]), str(_now()))


func _series() -> void:
	var gap: float = ROW["gap_s"]
	_fresh()
	_hurt(0.3)
	_pass(gap - 0.1)
	_hurt(0.3)
	_t.check("a second small one within %.1f s leaves the mix as it is" % gap, _open(), str(_now()))
	_pass(0.15)
	_hurt(0.3)
	_t.check("after it they go dull again", _dull(ROW["db"]), str(_now()))
	_pass(0.45)
	_hurt()
	_t.check("a bad one does not wait for a small one", _dull(ROW["db"] + ROW["bad_db"]), str(_now()))
	_pass(1.0)
	_hurt()
	_t.check("a second bad one within the gap leaves the music alone", MUSIC.all(func(place: String) -> bool: return _is(place, 20000.0, 0.0)), str(_now()))
	_t.check("but the effects still step back", _is(MixRows.OTHERS_BUS, 20000.0, ROW["bad_db"]), str(_now()))


# A field that burns for longer than gap_s would otherwise shut the mix again and again while the ball gets out.
func _lasting() -> void:
	_fresh()
	var again := 0
	_run.hp = _run.max_hp
	for tick in roundi(float(ROW["gap_s"]) * 2.0 * 60.0):
		_audio.clock += 1.0 / 60.0
		_audio.tend_hurt(1.0 / 60.0)
		var was: bool = _open()
		_events.player_hit.emit(0.1, "lasting")
		again += int(was and not _open())
	_t.eq("a harm that lasts goes dull once", again, 1)


func _music() -> Dictionary:
	return _audio.music_dsp.snapshot()


# In real frames, as the game plays them.
func _low_health() -> void:
	_fresh()
	_run.hp = _run.max_hp * 0.2
	_hurt()
	_t.check("a hurt that brings health to low leaves the music to that", MUSIC.all(func(place: String) -> bool: return _is(place, 20000.0, 0.0)), str(_now()))
	_next = [
		["which closes it", func() -> bool: return _music()["lpf_hz"] <= 900.0, func() -> void: pass],
		["and opens it again though health is low", func() -> bool: return not _music()["lpf_enabled"] and _open(), func() -> void:
			_hurt()
			_t.check("a later hurt at low health goes dull as any other", _dull(ROW["db"] + ROW["bad_db"]), str(_now()))],
		["and is over by itself", func() -> bool: return _open() and not _music()["lpf_enabled"], func() -> void: pass]]


func _ends() -> void:
	for flow: String in ["dead", "summary", "victory", "title", "class_select"]:
		_fresh()
		_hurt()
		_events.flow_changed.emit(flow)
		_audio.tend_hurt(0.001)
		_t.check("nothing stays closed in %s" % flow, _open(), str(_now()))
	_fresh()
	_hurt()
	paused = true
	_audio.tend_hurt(0.001)
	_t.check("a pause opens it", _open(), str(_now()))
	_fresh()
	_hurt()
	_t.check("closed before the ball is lost", not _open())
	_events.player_died.emit()
	_t.check("the end of the ball opens it at once", _open(), str(_now()))
