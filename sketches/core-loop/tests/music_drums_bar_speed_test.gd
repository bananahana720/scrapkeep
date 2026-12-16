extends SceneTree

const Music := preload("res://src/presentation/music_engine.gd")
const Ace := preload("res://src/presentation/ace_sequencer.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const T := preload("res://tests/support/t.gd")

# The recorded band's drums ride the ball's rolling speed, and the engine commits that speed to
# the band once a phrase (8 bars). The commit reads the speed over the last bar: one collision
# at the commit must not drop the drums for the whole phrase, and a ball that has really stopped
# still drops them. The ball's speed changes once a physics tick while the engine samples on its
# own clock, so each case runs at 60, 90 and 120 Hz.
#
# The bar's samples belong to one stretch of play. A commit with none yet reads the sample it
# commits, never a number made of nothing, and leaving play or starting a new run begins the bar
# again, so a ball that starts a run stopped does not inherit the last run's drums.

const ROLLING := 0.6
const DIP := 0.15
const DIP_S := 0.1

var t := T.new("music_drums_bar_speed_test")
var _speed := ROLLING
var _playing := true
var _commits: Array[Dictionary] = []
var _sampled := {}
var _engine: Music


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for hz in [60, 90, 120]:
		_drive(hz)
		_unsampled(hz)
		for boundary in ["a menu", "a new run"]:
			_fresh_bar(hz, boundary)
	quit(t.verdict())


func _unsampled(hz: int) -> void:
	var engine := Music.new()
	engine.set_parameter_source(func(): return {"threat": 0.0})
	engine.parameter_commit.connect(func(at: int, values: Dictionary, _released: bool, _lift: bool, _reason: String):
		_commits.append({"at": at, "values": values.duplicate()}))
	engine.parameters = {"threat": 0.0, "speed": ROLLING}
	engine.parameter_danger("drop_flood")
	var speed := float(_commits.back().values.get("speed", -1.0)) if not _commits.is_empty() else -1.0
	t.check("%d Hz: a commit before any bar sample reads the committed sample" % hz, is_finite(speed) and is_equal_approx(speed, ROLLING) and is_finite(_drums(_commits.back())),
		"speed %s, drums %s" % [str(speed), str(_drums(_commits.back()) if not _commits.is_empty() else -1.0)])
	_commits.clear()


# Rolls fast for two bars, crosses the boundary, then starts again with the ball stopped.
func _fresh_bar(hz: int, boundary: String) -> void:
	var engine := Music.new()
	_playing = true
	engine.set_parameter_source(func(): return {"threat": 0.0, "speed": _speed} if _playing else {})
	engine.parameter_commit.connect(func(at: int, values: Dictionary, _released: bool, _lift: bool, _reason: String):
		_commits.append({"at": at, "values": values.duplicate()}))
	engine.schedule_restart(0, Music.PLAY, 0)
	engine.render(1)
	var tick := int(Harmony.RATE / hz)
	var bar: int = engine.bar_len()
	_ticks(engine, tick, bar * 2, func(_at: int) -> float: return 0.8)
	if boundary == "a menu":
		_playing = false
		_ticks(engine, tick, bar * 4, func(_at: int) -> float: return 0.8)
		_playing = true
	else:
		engine.parameters_run_started()
	var start: int = engine.clock + tick
	engine.schedule_restart(start, Music.PLAY, 0)
	_ticks(engine, tick, start + bar / 2, func(_at: int) -> float: return 0.0)
	var first := {}
	for c in _commits:
		if int(c.at) >= start:
			first = c
			break
	t.check("%d Hz: after %s a stopped ball's first commit has no drums" % [hz, boundary], not first.is_empty() and _drums(first) == 0.0,
		"drums %.2f, committed %s" % [_drums(first), str(first.get("values"))])
	_commits.clear()
	_speed = ROLLING


func _drive(hz: int) -> void:
	var engine := Music.new()
	_engine = engine
	engine.set_parameter_source(func():
		_sampled[_engine.clock] = _speed
		return {"threat": 0.0, "speed": _speed})
	engine.parameter_commit.connect(func(at: int, values: Dictionary, _released: bool, _lift: bool, _reason: String):
		_commits.append({"at": at, "values": values.duplicate()}))
	engine.schedule_restart(0, Music.PLAY, 0)
	engine.render(1)
	var tick := int(Harmony.RATE / hz)
	var bar: int = engine.bar_len()
	var phrase: int = bar * Harmony.PHRASE_BARS
	var dip := roundi(Harmony.RATE * DIP_S)
	# Phrase one ends in a collision: the ball rolls the whole bar and slows only at the commit.
	_ticks(engine, tick, phrase + bar / 2, func(at: int) -> float: return DIP if absi(at - phrase) < dip else ROLLING)
	var bumped := _commit_at(phrase)
	t.check("%d Hz: the commit samples the ball while it is slowed" % hz, not bumped.is_empty() and _sampled.get(phrase, -1.0) == DIP, "sampled %s" % str(_sampled.get(phrase)))
	t.check("%d Hz: one collision at the commit keeps the drums" % hz, _drums(bumped) >= 0.9, "drums %.2f, committed %s" % [_drums(bumped), str(bumped.get("values"))])
	# Phrase two ends after the ball has stood still for over a bar.
	var stop_from := phrase * 2 - bar - bar / 4
	_ticks(engine, tick, phrase * 2 + bar / 2, func(at: int) -> float: return 0.0 if at >= stop_from else ROLLING)
	var stopped := _commit_at(phrase * 2)
	t.check("%d Hz: a ball stopped for the bar drops the drums" % hz, not stopped.is_empty() and _drums(stopped) == 0.0, "drums %.2f, committed %s" % [_drums(stopped), str(stopped.get("values"))])
	_commits.clear()
	_sampled.clear()
	_speed = ROLLING
	_engine = null


# Advances the engine one physics tick at a time; the ball's speed changes only between ticks.
func _ticks(engine: Music, tick: int, until: int, speed_at: Callable) -> void:
	while engine.clock < until:
		_speed = speed_at.call(engine.clock)
		engine.render(mini(tick, until - engine.clock))


func _commit_at(clock: int) -> Dictionary:
	for c in _commits:
		if int(c.at) == clock:
			return c
	return {}


# The band's drum level for the committed values, as a level's band reads them.
func _drums(commit: Dictionary) -> float:
	if commit.is_empty():
		return -1.0
	var seq := Ace.new("res://assets/music_ace/title/manifest.json")
	seq.parameter_enabled = true
	seq.mode = "level"
	seq.parameters = commit.values.duplicate()
	return seq.parameter_gain("drums")
