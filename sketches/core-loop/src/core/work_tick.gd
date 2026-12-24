extends RefCounted

# The one tick a whole park works to. Whatever moves to it reads work() or listens here and keeps no
# clock of its own:
#   struck(turn, late)  on the physics step of each tick
#   held(turn)          when a tick is due and does not come: all work stands still for HOLD_S, then
#                       runs HURRY times as fast until it has caught up with the steady tick
#   work()              turns done so far: whole at each tick, the share of the next turn in between
#   until(least_s)      seconds to the first tick at least that far away. No tick comes late from the question until
#                       that one, so ask only with something to strike. A hold that gives way moves the ticks behind
#                       it all the same: ask again before acting on the answer.
# silence() stops it in this park, stop() for the rest of the run.
signal struck(turn: int, late: bool)
signal held(turn: int)
signal silenced

# Two beats of the band at 172, three eighths of the fight's 129.
const PERIOD_S := 120.0 / 172.0
const HOLD_S := 0.5
const HURRY := 2.5
# How long after a park begins, and then after the one before, a tick may come late. It waits for as long as it is
# put off. The last pair repeats.
const LATE_AFTER_S := [Vector2(18.0, 28.0), Vector2(55.0, 80.0), Vector2(120.0, 180.0)]
# No tick comes late so soon after anything that has the right of way.
const CLEAR_S := 4.0
const NONE := -1

var _kept := false
var _over := false
var _going := false
var _clock := 0.0
var _was := 0.0
var _next := 1
var _late := NONE
var _due := NONE
var _lates := 0
var _told := NONE
var _clear_s := 0.0
var _rng := RandomNumberGenerator.new()


func reset() -> void:
	_over = false
	_kept = false
	_going = false


# A park with a tick begins. The run's number decides which of its ticks come late.
func start(run_seed: int, stage: int) -> void:
	_rng.seed = hash("work_tick:%d:%d" % [run_seed, stage])
	_kept = true
	_going = not _over
	_clock = 0.0
	_was = 0.0
	_next = 1
	_late = NONE
	_lates = 0
	_told = NONE
	_clear_s = 0.0
	_due = _draw_late(0)


# A park without one begins.
func leave() -> void:
	_kept = false
	_going = false


func silence() -> void:
	if not _going:
		return
	_going = false
	_was = work()
	silenced.emit()


func stop() -> void:
	_over = true
	silence()


# True in a park that has a tick, also after it fell silent.
func kept() -> bool:
	return _kept


func going() -> bool:
	return _going


func holding() -> bool:
	return _going and _late != NONE and _clock < _late * PERIOD_S + HOLD_S


func work() -> float:
	var steady := _clock / PERIOD_S
	if _late == NONE:
		return steady
	return minf(steady, _late + maxf(_clock - _late * PERIOD_S - HOLD_S, 0.0) * HURRY / PERIOD_S)


# The same between two physics steps, for whatever is drawn.
func drawn_work() -> float:
	return lerpf(_was, work(), Engine.get_physics_interpolation_fraction())


func until(least_s: float) -> float:
	if not _going:
		return INF
	var turn := _next
	while _time_of(turn) - _clock < least_s:
		turn += 1
	_told = maxi(_told, turn)
	return _time_of(turn) - _clock


# No tick comes late for so long, for whoever sees something coming.
func put_off(seconds: float) -> void:
	_clear_s = maxf(_clear_s, seconds)


# `give_way` is true while something falls that no late tick may fall on. A hold under way ends at once
# and nothing is caught up, the tick simply goes on from there. The late one comes another time.
func step(delta: float, give_way := false) -> void:
	if not _going:
		return
	_was = work()
	_clear_s = CLEAR_S if give_way else maxf(_clear_s - delta, 0.0)
	if give_way and _late != NONE:
		if holding():
			_due = _late + 1
		_clock = work() * PERIOD_S
		_late = NONE
	_clock += delta
	while _going and _clock >= _due * PERIOD_S:
		if _clear_s > 0.0 or _due <= _told:
			_due += 1
			continue
		_late = _due
		_due = _draw_late(_late)
		held.emit(_late)
	while _going and _clock >= _time_of(_next):
		_next += 1
		struck.emit(_next - 1, _next - 1 == _late)


func _time_of(turn: int) -> float:
	var steady := turn * PERIOD_S
	if _late == NONE or turn < _late:
		return steady
	return maxf(steady, _late * PERIOD_S + HOLD_S + (turn - _late) * PERIOD_S / HURRY)


func _draw_late(from: int) -> int:
	var wait: Vector2 = LATE_AFTER_S[mini(_lates, LATE_AFTER_S.size() - 1)]
	_lates += 1
	return from + ceili(_rng.randf_range(wait.x, wait.y) / PERIOD_S)
