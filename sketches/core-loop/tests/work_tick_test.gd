extends SceneTree

# The tick a whole park works to: steady, now and then late, the same for the same run at every physics
# rate, never late on top of the double beat, and silent for good once it is stopped.
# PLANT --plant-fixed-step -> [at the same moments, to one physics step]: counts frames, not time
# PLANT --plant-deaf -> [and the tick is steady all through it]: the double beat no longer has the right of way
# PLANT --plant-own-dice -> [the same ticks, the same late ones at 120 Hz]: late ticks are not the run's
const T := preload("res://tests/support/t.gd")
const WorkTick := preload("res://src/core/work_tick.gd")

const RATES := [60, 90, 120]

var t := T.new("work_tick_test")


class Fixed extends WorkTick:
	func step(_delta: float, give_way := false) -> void:
		super(1.0 / 90.0, give_way)


class Deaf extends WorkTick:
	func step(delta: float, _give_way := false) -> void:
		super(delta)


func _initialize() -> void:
	_same_at_every_rate()
	_a_late_one()
	_work_never_runs_back()
	_gives_way()
	_says_when()
	_stops()
	quit(t.verdict())


func _made(run_seed := 7, stage := 5) -> WorkTick:
	var tick: WorkTick = Fixed.new() if T.plant_active("--plant-fixed-step") \
		else Deaf.new() if T.plant_active("--plant-deaf") else WorkTick.new()
	tick.start(randi() if T.plant_active("--plant-own-dice") else run_seed, stage)
	return tick


# Runs `seconds` and returns [[turn, late, at], ...] and the holds as [turn, at].
func _run(tick: WorkTick, seconds: float, hz: int, give_way := Callable()) -> Dictionary:
	var out := {"ticks": [], "holds": []}
	var now := [0.0]
	var on_tick := func(turn: int, late: bool): out["ticks"].append([turn, late, now[0]])
	var on_hold := func(turn: int): out["holds"].append([turn, now[0]])
	tick.struck.connect(on_tick)
	tick.held.connect(on_hold)
	for i in int(seconds * hz):
		now[0] += 1.0 / hz
		tick.step(1.0 / hz, give_way.is_valid() and give_way.call(now[0]))
	tick.struck.disconnect(on_tick)
	tick.held.disconnect(on_hold)
	return out


func _same_at_every_rate() -> void:
	var runs := RATES.map(func(hz: int) -> Dictionary: return _run(_made(), 299.6, hz))
	var turns: Array = runs[0]["ticks"].map(func(row): return row.slice(0, 2))
	t.check("five minutes tick steadily and are late more than once", turns.size() > 400 and runs[0]["holds"].size() >= 3, str(runs[0]["holds"]))
	for k in RATES.size():
		t.check("the same ticks, the same late ones at %d Hz" % RATES[k], runs[k]["ticks"].map(func(row): return row.slice(0, 2)) == turns)
		var far := 0.0
		for i in mini(turns.size(), runs[k]["ticks"].size()):
			far = maxf(far, absf(runs[k]["ticks"][i][2] - runs[0]["ticks"][i][2]))
		t.check("at the same moments, to one physics step", far <= 1.01 / RATES[0], "%.4f s" % far)
	t.check("in order, none twice, none left out", range(turns.size()).all(func(i): return turns[i][0] == i + 1))
	var first := {}
	for run_seed in 60:
		var tick := _made(run_seed)
		var holds: Array = _run(tick, 30.0, 60)["holds"]
		t.check("run %d is late once in its first half minute" % run_seed, holds.size() == 1 and holds[0][1] >= WorkTick.LATE_AFTER_S[0].x, str(holds))
		first[holds[0][0] if not holds.is_empty() else -1] = true
	t.check("and not every run at the same tick", first.size() > 5, str(first.size()))


func _a_late_one() -> void:
	for hz: int in RATES:
		var run := _run(_made(), 60.0, hz)
		var turn: int = run["holds"][0][0]
		var ticks: Array = run["ticks"].slice(turn - 2, turn + 3)
		var gaps := []
		for i in range(1, ticks.size()):
			gaps.append(ticks[i][2] - ticks[i - 1][2])
		var step := 1.01 / hz
		t.check("the late one is said to be late at %d Hz" % hz, ticks.map(func(row): return row[1]) == [false, true, false, false, false], str(ticks))
		t.check("nothing for half a second more", absf(gaps[0] - WorkTick.PERIOD_S - WorkTick.HOLD_S) <= step, str(gaps))
		t.check("then it hurries", gaps[1] < WorkTick.PERIOD_S * 0.5, str(gaps))
		t.check("and is back on the steady tick", absf(ticks[4][2] - (turn + 3) * WorkTick.PERIOD_S) <= step, str(ticks))


func _work_never_runs_back() -> void:
	var tick := _made()
	var was := 0.0
	var stood := 0.0
	var fastest := 0.0
	var back := false
	for i in 60 * 90:
		tick.step(1.0 / 90.0)
		var now := tick.work()
		back = back or now < was
		fastest = maxf(fastest, (now - was) * 90.0 * WorkTick.PERIOD_S)
		if is_equal_approx(now, was):
			stood += 1.0 / 90.0
			t.check("it stands on a whole turn", is_equal_approx(now, roundf(now)) and tick.holding()) if stood < 0.02 else null
		was = now
	t.check("work never runs back", not back)
	t.near("it stands for the hold", stood, WorkTick.HOLD_S, 0.025)
	t.near("and hurries as fast as it says", fastest, WorkTick.HURRY, 0.05)


func _gives_way() -> void:
	var plain: Dictionary = _run(_made(), 40.0, 90)
	var late_at: float = plain["holds"][0][1]
	for ahead: float in [-0.6, -0.1, 0.0, 0.1, 0.3, 0.49, 0.6]:
		var from := late_at + ahead
		var beat := func(now: float) -> bool: return now >= from and now < from + 1.9
		var run := _run(_made(), 60.0, 90, beat)
		# A double beat says it is coming a tenth of a second ahead of its first blow.
		var clear := func(at: float) -> bool: return at + WorkTick.HOLD_S < from or at > from + 1.9
		var held_through: Array = run["holds"].filter(func(row): return not clear.call(row[1]) and row[1] > from)
		t.check("no hold begins under a beat %+.2f s from it" % ahead, held_through.is_empty(), str(run["holds"]))
		var gaps := []
		for i in range(1, run["ticks"].size()):
			if run["ticks"][i][2] > from + 0.05 and run["ticks"][i][2] < from + 1.9:
				gaps.append(run["ticks"][i][2] - maxf(run["ticks"][i - 1][2], from))
		t.check("and the tick is steady all through it", gaps.size() >= 2 and gaps.max() <= WorkTick.PERIOD_S + 0.03 and gaps.slice(1).min() > WorkTick.PERIOD_S - 0.03, str(gaps))
		t.check("a late one still comes, later", run["holds"].any(func(row): return row[1] > from + 1.9 or row[1] + WorkTick.HOLD_S < from), str(run["holds"]))


func _says_when() -> void:
	for hz: int in RATES:
		var tick := _made()
		var asked := {}
		var wrong := 0
		var now := [0.0]
		var said := []
		tick.struck.connect(func(_turn: int, _late: bool): said.append(now[0]))
		var lates := [0]
		tick.held.connect(func(_turn: int): lates[0] += 1)
		for i in 60 * hz:
			now[0] += 1.0 / hz
			tick.step(1.0 / hz)
			# Somebody asks on every step of each third second.
			if i % (hz * 3) < hz:
				asked[now[0] + tick.until(1.0)] = now[0]
		for at: float in asked:
			if at < 60.0 and not said.any(func(real): return absf(real - at) <= 1.01 / hz):
				wrong += 1
			if at - asked[at] < 1.0:
				wrong += 1
		t.eq("it knows a second ahead when it will tick, at %d Hz" % hz, wrong, 0)
		t.check("and still comes late when nobody counts on it", lates[0] >= 1 and asked.size() > 20, str(lates))


func _stops() -> void:
	var tick := _made()
	var silences := [0]
	tick.silenced.connect(func(): silences[0] += 1)
	_run(tick, 5.0, 90)
	var stood := tick.work()
	tick.silence()
	tick.silence()
	t.check("silence: no tick more, everything stays where it was", _run(tick, 60.0, 90)["ticks"].is_empty()
		and tick.work() == stood and tick.kept() and not tick.going() and tick.until(0.0) == INF)
	t.eq("said once", silences[0], 1)
	tick.start(7, 6)
	t.check("the next park ticks again", tick.going() and _run(tick, 5.0, 90)["ticks"].size() == 7)
	tick.stop()
	tick.start(7, 6)
	t.check("stopped for good: no later park ticks", not tick.going() and tick.kept() and _run(tick, 5.0, 90)["ticks"].is_empty())
	tick.leave()
	t.check("a park without one", not tick.kept() and not tick.going())
	tick.reset()
	tick.start(8, 5)
	t.check("a new run ticks", tick.going())
	var cut := _made()
	var cutter := func(turn: int, _late: bool): if turn == 3: cut.stop()
	cut.struck.connect(cutter)
	t.eq("a listener may stop it", _run(cut, 5.0, 90)["ticks"].size(), 3)
	cut.struck.disconnect(cutter)
