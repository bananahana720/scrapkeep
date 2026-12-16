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

const ROLLING := 0.6
const DIP := 0.15
const DIP_S := 0.1

var t := T.new("music_drums_bar_speed_test")
var _speed := ROLLING
var _commits: Array[Dictionary] = []
var _sampled := {}
var _engine: Music


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for hz in [60, 90, 120]:
		_drive(hz)
	quit(t.verdict())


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
