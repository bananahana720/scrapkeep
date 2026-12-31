# smoke: timeout=60s fixed-fps=360
# guards: src/core/music_beat.gd may_start
# guards: src/combat/attack_budget.gd _on_beat
extends SceneTree

# Machines strike on the beat of the music. One that is ready waits for it, never longer than one beat, and its warning
# is never shorter than before. Without music, or with the dial at 0, nobody waits. At most two blows fall on one beat.

@warning_ignore_start("return_value_discarded")
const T := preload("res://tests/support/t.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const MusicBeat := preload("res://src/core/music_beat.gd")

const TEMPOS: Array[float] = [129.0, 172.0]
const RATES: Array[int] = [60, 90, 120]
const HEARD_AS_ONE_S := 0.05
const LEADS: Array[float] = [0.6, 0.83, 1.17, 1.5]

var _t := T.new("music_beat_test")
var _beat := 60.0 / 129.0
var _keeps_time := true
var _began := 0


func _initialize() -> void:
	@warning_ignore("missing_await")
	_run()


func _clock() -> float:
	return float(Engine.get_physics_frames() - _began) / Engine.physics_ticks_per_second


func _heard() -> Vector2:
	return Vector2(fposmod(_clock(), _beat), _beat) if _keeps_time else Vector2.ZERO


func _off(at: float) -> float:
	return absf(fposmod(at + _beat * 0.5, _beat) - _beat * 0.5)


func _unit() -> Node3D:
	var unit := Node3D.new()
	root.add_child(unit)
	return unit


func _tick(speed := 20.0) -> void:
	await physics_frame
	LandingBook.watch(Vector3.ZERO, speed, false, 1)


# Seconds until the machine gets its turn, asking every tick.
func _wait_of(unit: Node3D, lead: float, drives := 0.0) -> float:
	var from := _clock()
	while not AttackBudget.ask(unit, lead + drives, true, lead):
		await _tick()
		if _clock() - from > 5.0:
			return INF
	return _clock() - from


func _fresh() -> void:
	AttackBudget.reset_tree(self)
	for i in 4:
		await _tick()


func _run() -> void:
	await process_frame
	var hz := Engine.physics_ticks_per_second
	MusicBeat.heard = _heard
	for rate in RATES:
		Engine.physics_ticks_per_second = rate
		await physics_frame
		for tempo in TEMPOS:
			_beat = 60.0 / tempo
			_began = Engine.get_physics_frames()
			var worst := 0.0
			var longest := 0.0
			for i in 12:
				await _fresh()
				for skip in i % 5:
					await _tick()
				var unit := _unit()
				var lead := LEADS[i % LEADS.size()]
				longest = maxf(longest, await _wait_of(unit, lead))
				worst = maxf(worst, _off(_clock() + lead))
				unit.free()
			var where := " at %d Hz, %d bpm" % [rate, tempo]
			_t.check("every blow falls on the beat" + where, worst <= HEARD_AS_ONE_S, "%.3f s off" % worst)
			_t.check("nobody waits longer than one beat" + where, longest <= _beat + 0.02, "%.3f s" % longest)
	Engine.physics_ticks_per_second = hz
	await physics_frame
	await _runs_from_it()
	await _two_on_a_beat(0.0)
	await _two_on_a_beat(0.4)
	await _slow_ball()
	await _nobody_waits()
	MusicBeat.heard = Callable()
	ChallengeDials.reset()
	quit(_t.verdict())


# The blow of a machine whose distance to the ball shrinks as fast as time passes never comes nearer to the beat.
func _runs_from_it() -> void:
	await _fresh()
	var unit := _unit()
	while MusicBeat.on_grid(1.0):
		await _tick()
	var from := _clock()
	var sum := 1.0 + from
	while not AttackBudget.ask(unit, sum - _clock()) and _clock() - from < 1.0:
		await _tick()
	_t.check("a blow that never comes nearer to the beat starts after one beat", _clock() - from <= _beat + 0.03, "%.3f s" % (_clock() - from))
	unit.free()


# `drives` is how much later than its strike a blow arrives, as a charge does.
func _two_on_a_beat(drives: float) -> void:
	await _fresh()
	var units: Array[Node3D] = []
	var lands: Array[float] = []
	for i in 4:
		units.append(_unit())
	# The longest warnings ask first, so all four would come down together.
	for i in 4:
		var _waited := await _wait_of(units[i], 2.0 - i * _beat, drives)
		lands.append(_clock() + 2.0 - i * _beat)
	var most := 0
	for at in lands:
		most = maxi(most, lands.filter(func(other: float) -> bool: return absf(other - at) < 0.1).size())
	_t.check("at most two strike on one beat, arriving %.1f s later" % drives, most <= AttackBudget.ON_ONE_BEAT, str(lands))
	for unit in units:
		unit.free()


func _slow_ball() -> void:
	await _fresh()
	for i in 200:
		await _tick(0.0)
	_t.check("the ball counts as slow", LandingBook.slow())
	for i in 6:
		var unit := _unit()
		var at := _clock()
		LandingBook.reserve(unit, 0.8)
		var left := LandingBook.seconds(float(LandingBook.entry_of(unit).tick) - LandingBook.now())
		_t.check("a hit on a slow ball keeps its full warning", left >= float(LandingBook.row().warn) - 0.02, "%.3f s" % left)
		_t.check("and falls on a beat or between two", minf(_off(at + left), absf(_off(at + left) - _beat * 0.5)) <= HEARD_AS_ONE_S)
		unit.free()
		for skip in 5:
			await _tick(0.0)


func _nobody_waits() -> void:
	for quiet: String in ["without music", "with the dial at 0"]:
		_keeps_time = quiet != "without music"
		ChallengeDials.set_overrides({"beat.blows": 0.0 if _keeps_time else 1.0})
		var longest := 0.0
		for i in 6:
			await _fresh()
			for skip in i * 3:
				await _tick()
			var unit := _unit()
			longest = maxf(longest, await _wait_of(unit, 0.71))
			unit.free()
		_t.check("nobody waits " + quiet, longest < 0.001, "%.3f s" % longest)
