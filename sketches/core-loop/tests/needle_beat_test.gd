extends SceneTree

# A needle strikes on a beat of the park's tick, also when the late beat is put off or gives way while the needle warns.
#   - every strike falls on a beat that really came, freed or held kites, at 60, 90 and 120 Hz;
#   - no warning is shorter than its full second, and one whose beat moved away waits for the next;
#   - nobody disturbs the late beat: every warning is as long as ever;
#   - that costs no strike: there are as many as when nobody does it;
#   - no beat comes any more: the warning goes out and nothing strikes;
#   - with no needle in reach nobody asks for a beat, so the late one still comes.
# PLANT --plant-count-on-late -> [and no strike is lost, put off once the warning runs, free kites, 60 Hz]: the forecast counts on a late beat that then stays away
# PLANT --plant-never-wait -> [every strike falls on a beat, gives way while the park catches up, free kites, 60 Hz]: a needle strikes when its second is over, beat or not

const WorkTick := preload("res://src/core/work_tick.gd")
const Strike := preload("res://src/world/events/carried_strike.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const RUNS := 40
const RUN_S := 50.0
const CROWN := 6
# From the start of a hold until the work has caught up with the steady beat.
const CAUGHT_UP_S := WorkTick.HOLD_S * WorkTick.HURRY / (WorkTick.HURRY - 1.0)
# In the storm's reach and out of the needle's.
const BALL := Vector3(0, 1, -20)

enum PutOff {NEVER, AROUND, INSIDE, HELD, HURRIED}
const SAYS := ["nobody puts it off", "put off from 3 s before the late beat to 5 s after it", "put off once the warning runs",
	"gives way while the park stands still", "gives way while the park catches up"]

var t := T.new("needle_beat_test")
var _undisturbed := {}


# A forecast that counts on the next late beat, although asking keeps it away.
class CountsOnLate extends WorkTick:
	func _time_of(turn: int) -> float:
		var was := _late
		_late = _due if turn >= _due else _late
		var out := super(turn)
		_late = was
		return out


func _initialize() -> void:
	for how: int in PutOff.values():
		for freed: bool in [true, false]:
			for hz: int in RATES:
				_strikes(how, freed, hz)
	for hz: int in RATES:
		_goes_out(hz)
	_leaves_the_late_beat_alone()
	quit(t.verdict())


func _tick(run_seed: int) -> WorkTick:
	var tick: WorkTick = CountsOnLate.new() if T.plant_active("--plant-count-on-late") else WorkTick.new()
	tick.start(run_seed, CROWN)
	return tick


# When this run's first late beat is due, if nobody asks and nobody puts it off.
func _late_due(run_seed: int) -> float:
	var tick := WorkTick.new()
	tick.start(run_seed, CROWN)
	var turns: Array[int] = []
	tick.held.connect(func(turn: int) -> void: turns.append(turn))
	while turns.is_empty():
		tick.step(1.0 / 60.0)
	return turns[0] * tick.PERIOD_S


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
	var gave_way := 0
	var waited := 0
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
		var held_at := [INF]
		tick.held.connect(func(_turn: int) -> void: held_at[0] = now[0])
		var way_until := -INF
		for i in int(RUN_S * hz):
			now[0] = (i + 1) * step
			var humming := carry.needle().is_finite() and not carry.live()
			if how == PutOff.AROUND and absf(now[0] - due - 1.0) < 4.0:
				until = now[0]
			elif how == PutOff.INSIDE and until == -INF and humming and now[0] < due and due - now[0] < 0.9:
				until = now[0] + 5.0
			if now[0] <= until:
				tick.put_off(step * 2.0)
			var since: float = now[0] - held_at[0]
			var phase: bool = tick.holding() if how == PutOff.HELD else since >= WorkTick.HOLD_S and since < CAUGHT_UP_S
			if how >= PutOff.HELD and way_until < now[0] and humming and phase:
				way_until = now[0] + 0.5
				gave_way += 1
			tick.step(step, now[0] <= way_until)
			var was_there := carry.needle().is_finite()
			var was_live := carry.live()
			carry.step(step, BALL, Vector3.BACK)
			if not was_there and carry.needle().is_finite():
				began = now[0] - step
			waited += int(carry.waiting())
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
	if how >= PutOff.HELD:
		t.check("the late beat gave way during a warning, and a needle waited, " + label, gave_way > 0 and waited > 0, "%d times, %d steps" % [gave_way, waited])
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


func _leaves_the_late_beat_alone() -> void:
	var tick := _tick(0)
	var carry := _needle(tick, false)
	var lates := [0]
	tick.held.connect(func(_turn: int) -> void: lates[0] += 1)
	for i in int(RUN_S * 60):
		tick.step(1.0 / 60.0)
		carry.step(1.0 / 60.0, BALL * 10.0, Vector3.FORWARD)
	t.eq("the late beat comes to a ball far from every needle", lates[0], 1)
