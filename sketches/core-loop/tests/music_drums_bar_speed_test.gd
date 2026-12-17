extends SceneTree

const Music := preload("res://src/presentation/music_engine.gd")
const Ace := preload("res://src/presentation/ace_sequencer.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const T := preload("res://tests/support/t.gd")

# The recorded band's drums ride the ball's rolling speed, and the engine commits that speed to
# the band once a phrase (8 bars). The commit reads the speed over the last bar: one collision
# at the commit must not drop the drums for the whole phrase, and a ball that has really stopped
# still drops them. The ball's speed changes once a physics tick while the engine samples on its
# own clock, so each case runs at 60, 90 and 120 Hz.
#
# The drums drop only at a phrase commit, but come back sooner: at the first bar line whose bar
# the ball rolled at the return speed or faster. The return line sits above the drop line, so a
# ball crawling between the two does not bring the drums back too quiet to hear.
#
# The bar's samples belong to one stretch of play. A commit with none yet reads the sample it
# commits, never a number made of nothing. Leaving play, a new run, a new or retried stage and an
# arena each begin the bar again, so a ball that starts stopped does not inherit the drums it had
# before, and a ball that starts rolling does not lose them to the bar it stood still in. The
# engine samples once a beat on its own count, so each of these runs from every step of the beat.

const ROLLING := 0.6
const DIP := 0.15
const DIP_S := 0.1
const RETURN := 0.3

var t := T.new("music_drums_bar_speed_test")
var _speed := ROLLING
var _playing := true
var _commits: Array[Dictionary] = []
var _sampled := {}
var _engine: Music


func _initialize() -> void:
	# The Oggs are gitignored, so a checkout without them plays the stub tone tree.
	if not Array(DirAccess.get_files_at("res://assets/music_ace/title")).any(func(name): return name.ends_with(".ogg")):
		AceStub.install()
		print("ACE stems: stub tone tree (no Oggs in this checkout)")
	_run.call_deferred()


func _run() -> void:
	for hz in [60, 90, 120]:
		_drive(hz)
		for after in [RETURN + 0.22, RETURN - 0.03, 0.0]:
			_comeback(hz, after)
		_unsampled(hz)
		_danger_holds(hz)
		for steps in Harmony.STEPS_PER_BEAT:
			for boundary in ["a menu", "a new run", "a stage retry", "a new stage", "an arena"]:
				_fresh_bar(hz, boundary, steps, 0.8, 0.0)
			_fresh_bar(hz, "a stage retry", steps, 0.0, ROLLING)
	quit(t.verdict())


# The ball slows through the bar before a phrase commit, speeding up only as it lands, then rolls
# on at after for the whole next phrase.
func _comeback(hz: int, after: float) -> void:
	var engine := Music.new()
	engine.set_parameter_source(func(): return {"threat": 0.0, "speed": _speed})
	engine.parameter_commit.connect(func(at: int, values: Dictionary, _released: bool, _lift: bool, reason: String):
		_commits.append({"at": at, "values": values.duplicate(), "reason": reason}))
	engine.schedule_restart(0, Music.PLAY, 0)
	engine.render(1)
	var tick := int(Harmony.RATE / hz)
	var bar: int = engine.bar_len()
	var beat: int = engine.beat_len()
	var phrase: int = bar * Harmony.PHRASE_BARS
	var slow := [0.216, 0.19, 0.129, 0.33]
	_ticks(engine, tick, phrase * 2 - tick, func(at: int) -> float:
		if at < phrase - 3 * beat - tick:
			return 0.5
		if at <= phrase + tick:
			return slow[clampi(3 - (phrase - at + tick) / beat, 0, 3)]
		return after)
	var landed := _commit_at(phrase)
	var back := {}
	for c in _commits:
		if int(c.at) > phrase and int(c.at) < phrase * 2 and _drums(c) > 0.0:
			back = c
			break
	var label := "%d Hz, rolling on at %.2f" % [hz, after]
	t.check("%s: a bar slower than the drop line drops the drums at the commit" % label, not landed.is_empty() and _drums(landed) == 0.0, "drums %.2f" % _drums(landed))
	if after >= RETURN:
		t.check("%s: the drums come back at the next bar line" % label, not back.is_empty() and int(back.at) == phrase + bar and _drums(back) >= 0.9,
			"back at %s, a bar after the commit is %d, drums %.2f" % [str(back.get("at")), phrase + bar, _drums(back)])
	else:
		t.check("%s: the drums stay out until the next phrase" % label, back.is_empty(), "back at %s, drums %.2f" % [str(back.get("at")), _drums(back)])
	_commits.clear()
	_speed = ROLLING


# A drum return re-commits only the speed: a lead a danger opened stays open through it.
func _danger_holds(hz: int) -> void:
	var seq := Ace.new("res://assets/music_ace/title/manifest.json")
	seq.mode = "level"
	seq.commit_parameters(seq.clock, {"threat": 0.0, "speed": 0.1}, false, false, "drop_flood")
	seq.render(int(Harmony.RATE / hz))
	var opened := seq.parameter_gain("other")
	seq.commit_parameters(seq.clock, {"threat": 0.0, "speed": 0.5}, false, false, "speed")
	seq.render(int(Harmony.RATE / hz))
	t.check("%d Hz: a drum return keeps the lead a danger opened" % hz, opened == 1.0 and seq.parameter_gain("other") == opened and seq.parameter_gain("drums") == 1.0,
		"lead %.2f then %.2f, drums %.2f" % [opened, seq.parameter_gain("other"), seq.parameter_gain("drums")])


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


# Rolls at before for two bars and steps more, crosses the boundary, then rolls on at after.
func _fresh_bar(hz: int, boundary: String, steps: int, before: float, after: float) -> void:
	var engine := Music.new()
	_playing = true
	engine.set_parameter_source(func(): return {"threat": 0.0, "speed": _speed} if _playing else {})
	engine.parameter_commit.connect(func(at: int, values: Dictionary, _released: bool, _lift: bool, _reason: String):
		_commits.append({"at": at, "values": values.duplicate()}))
	engine.schedule_restart(0, Music.PLAY, 0)
	engine.render(1)
	var tick := int(Harmony.RATE / hz)
	var bar: int = engine.bar_len()
	_ticks(engine, tick, bar * 2 + steps * engine.step_len + 1, func(_at: int) -> float: return before)
	match boundary:
		"a menu":
			_playing = false
			_ticks(engine, tick, engine.clock + bar * 2, func(_at: int) -> float: return before)
			_playing = true
		"a new run":
			engine.parameters_run_started()
		"an arena":
			engine.parameters_arena_entered()
		_:
			engine.parameters_stage_entered()
	var start: int = engine.clock + tick
	if boundary != "an arena":
		engine.schedule_restart(start, Music.PLAY, 1 if boundary == "a new stage" else 0)
	_ticks(engine, tick, start + bar / 2, func(_at: int) -> float: return after)
	if boundary == "an arena":
		# The music plays on into an arena, so the first commit there is the next danger.
		engine.parameter_danger("drop_flood")
	var first := {}
	for c in _commits:
		if int(c.at) >= start:
			first = c
			break
	var label := "%d Hz, step %d of the beat: after %s" % [hz, steps, boundary]
	if after == 0.0:
		t.check("%s a stopped ball's first commit has no drums" % label, not first.is_empty() and _drums(first) == 0.0,
			"drums %.2f, committed %s" % [_drums(first), str(first.get("values"))])
	else:
		t.check("%s a rolling ball's first commit has drums" % label, not first.is_empty() and _drums(first) >= 0.9,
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
