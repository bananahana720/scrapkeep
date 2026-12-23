extends SceneTree

# A needle strikes on a beat of the park's tick, also when somebody puts the late beat off while the needle warns.
#   - every strike falls on a beat that really came, freed or held kites, at 60, 90 and 120 Hz;
#   - no warning is shorter than its full second, and one whose beat was put off waits for the next;
#   - nobody puts anything off: every warning is as long as ever;
#   - putting off costs no strike: there are as many as when nobody does it;
#   - no beat comes any more: the warning goes out and nothing strikes.
# Planted faults, each must fail: `-- --plant-count-on-late` (the forecast counts on a beat that is being put off),
# `-- --plant-never-wait` (a needle strikes when its second is over, beat or not).

const WorkTick := preload("res://src/core/work_tick.gd")
const Strike := preload("res://src/world/events/carried_strike.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const RUNS := 40
const RUN_S := 50.0
const CROWN := 6
# In the storm's reach and out of the needle's.
const BALL := Vector3(0, 1, -20)

enum PutOff {NEVER, AROUND, INSIDE}
const SAYS := ["nobody puts it off", "put off from 3 s before the late beat to 5 s after it", "put off once the warning runs"]

var t := T.new("needle_beat_test")
var _undisturbed := {}


# The forecast as it was: it goes on counting on the late beat.
class CountsOnLate extends WorkTick:
	func until(least_s: float) -> float:
		var clear := _clear_s
		_clear_s = 0.0
		var out := super(least_s)
		_clear_s = clear
		return out


func _initialize() -> void:
	for how: int in PutOff.values():
		for freed: bool in [true, false]:
			for hz: int in RATES:
				_strikes(how, freed, hz)
	for hz: int in RATES:
		_goes_out(hz)
	quit(t.verdict())


func _tick(run_seed: int) -> WorkTick:
	var tick: WorkTick = CountsOnLate.new() if T.plant_active("--plant-count-on-late") else WorkTick.new()
	tick.start(run_seed, CROWN)
	return tick


# When this run's first late beat is due: the first that comes more than a turn after the one before.
func _late_due(run_seed: int) -> float:
	var tick := WorkTick.new()
	tick.start(run_seed, CROWN)
	var turn := 1
	while is_equal_approx(tick.until((turn - 0.5) * tick.PERIOD_S), turn * tick.PERIOD_S):
		turn += 1
	return turn * tick.PERIOD_S


func _needle(tick: WorkTick, freed: bool) -> Strike:
	var carry := Strike.new([Vector3.ZERO] as Array[Vector3])
	carry.on_tick = func(hum_s: float, step_s: float) -> bool:
		if T.plant_active("--plant-never-wait") and hum_s < Strike.HUM_S * 0.5:
			return true
		return tick.until(hum_s) < hum_s + step_s
	if freed:
		carry.free_kites()
	return carry


func _strikes(how: int, freed: bool, hz: int) -> void:
	var step := 1.0 / hz
	var strikes := 0
	var off_beat := 0
	var furthest := 0.0
	var shortest := INF
	var longest := 0.0
	for run_seed in RUNS:
		var due := _late_due(run_seed)
		var tick := _tick(run_seed)
		var carry := _needle(tick, freed)
		var beats: Array[float] = []
		var hits: Array[float] = []
		var now := [0.0]
		tick.struck.connect(func(_turn: int, _late: bool) -> void: beats.append(now[0]))
		var began := 0.0
		var until := -INF
		for i in int(RUN_S * hz):
			now[0] = (i + 1) * step
			var humming := carry.needle().is_finite() and not carry.live()
			if how == PutOff.AROUND and absf(now[0] - due - 1.0) < 4.0:
				until = now[0]
			elif how == PutOff.INSIDE and until == -INF and humming and now[0] < due and due - now[0] < 0.9:
				until = now[0] + 5.0
			if now[0] <= until:
				tick.put_off(step * 2.0)
			tick.step(step)
			var was_there := carry.needle().is_finite()
			var was_live := carry.live()
			carry.step(step, BALL, Vector3.BACK)
			if not was_there and carry.needle().is_finite():
				began = now[0] - step
			if carry.live() and not was_live:
				hits.append(now[0])
				shortest = minf(shortest, now[0] - began)
				longest = maxf(longest, now[0] - began)
		for at in hits:
			if at > beats[-1]:
				continue
			strikes += 1
			var beside: float = beats.map(func(beat: float) -> float: return absf(beat - at)).min()
			furthest = maxf(furthest, beside)
			off_beat += int(beside > step * 2.0 + 0.001)
	var label := "%s, %s kites, %d Hz" % [SAYS[how], "free" if freed else "held", hz]
	print("  %s: %d strikes, %d off the beat, furthest %.3f s, warnings %.3f to %.3f s" % [label, strikes, off_beat, furthest, shortest, longest])
	t.check("every strike falls on a beat, " + label, strikes > 0 and off_beat == 0, "%d of %d beside it, by up to %.3f s" % [off_beat, strikes, furthest])
	var crew := "%s %d" % [freed, hz]
	if how == PutOff.NEVER:
		_undisturbed[crew] = strikes
	t.eq("and no strike is lost, " + label, strikes, _undisturbed[crew])
	t.check("no warning is too short, " + label, shortest > Strike.HUM_S - step * 0.5, "%.3f s" % shortest)
	var most := Strike.HUM_S if how == PutOff.NEVER else Strike.HUM_S + WorkTick.PERIOD_S
	t.check("nor longer than the wait for the next beat, " + label, longest < most + step * 1.5, "%.3f s" % longest)


func _goes_out(hz: int) -> void:
	var step := 1.0 / hz
	var carry := Strike.new([Vector3.ZERO] as Array[Vector3])
	var asked := [0]
	carry.on_tick = func(_hum_s: float, _step_s: float) -> bool:
		asked[0] += 1
		return asked[0] == 1
	var hummed := 0
	var struck := false
	var waited := false
	carry.step(step, BALL, Vector3.BACK)
	while carry.needle().is_finite() and hummed < 10 * hz:
		hummed += 1
		carry.step(step, BALL, Vector3.BACK)
		struck = struck or carry.live()
		waited = waited or carry.waiting()
	var seconds := (hummed + 1) * step
	t.check("a warning no beat comes for goes out without a strike, %d Hz" % hz, not struck and waited and not carry.waiting(), "%.3f s" % seconds)
	t.check("one second after its full warning, %d Hz" % hz, absf(seconds - Strike.HUM_S - Strike.WAIT_S) < step * 2.5, "%.3f s" % seconds)
