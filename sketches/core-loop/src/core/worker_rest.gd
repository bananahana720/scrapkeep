extends RefCounted

const OwnJobs := preload("res://src/core/own_jobs.gd")
const SimClock := preload("res://src/core/sim_clock.gd")

# Whether the worker threads have nothing to do. The engine does not say when its pipelines are done, but a driver that
# builds them holds several threads without a break. Loading holds one or two, with gaps. The game's own long jobs hold
# theirs for seconds, so their threads count as free.

# A round is this many short tasks for every thread, so each free thread gets one however busy the machine is.
const TASKS := 4
const TASK_US := 5000
# So many rounds in a row have to be answered.
const ROUNDS := 3
# Between two rounds the threads belong to whoever has work for them.
const GAP_MS := 90

# So many threads may be held all the same.
@warning_ignore("integer_division")
var spare := OS.get_processor_count() / 16
# Whether one round is enough when it is the first and every thread answers it: nobody was working then.
var quick := false

var _threads := OS.get_processor_count()
var _round: Array[int] = []
var _lock := Mutex.new()
var _answered := {}
var _good := 0
var _asked := 0
var _next_ms := 0


# Ask once a frame. True as soon as nearly every thread has answered several rounds in a row.
func rests() -> bool:
	if not _round.all(WorkerThreadPool.is_task_completed):
		return false
	if not _round.is_empty():
		_collect()
		for thread in OwnJobs.threads():
			_answered[thread] = true
		_good = _good + 1 if _answered.size() >= _threads - spare else 0
		_asked += 1
		_next_ms = SimClock.display_msec() + GAP_MS
	if _good >= ROUNDS or quick and _good == 1 and _asked == 1:
		return true
	if SimClock.display_msec() < _next_ms:
		return false
	_answered = {}
	for i in _threads * TASKS:
		_round.append(WorkerThreadPool.add_task(_answer.bind(_lock, _answered), true, "WorkerRest"))
	return false


# How many rounds were answered so far, by however many threads.
func rounds() -> int:
	return _asked


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		# An object on its way out cannot call its own functions any more.
		for id in _round:
			WorkerThreadPool.wait_for_task_completion(id)


func _collect() -> void:
	for id in _round:
		WorkerThreadPool.wait_for_task_completion(id)
	_round.clear()


static func _answer(lock: Mutex, answered: Dictionary) -> void:
	lock.lock()
	answered[OS.get_thread_caller_id()] = true
	lock.unlock()
	OS.delay_usec(TASK_US)
