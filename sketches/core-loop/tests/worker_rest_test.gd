extends SceneTree

const WorkerRest := preload("res://src/core/worker_rest.gd")
const OwnJobs := preload("res://src/core/own_jobs.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const T := preload("res://tests/support/t.gd")

# Whether the worker threads have nothing to do (worker_rest.gd): free threads are noticed soon, a pool of which some
# threads are held never counts as free, and it does again once they are let go. Long jobs of the game itself do not count.
# Whoever is in a hurry gets the answer after one round, but only if nobody was working in the first one.

const FREE_LIMIT_MS := 5000
const HELD_MS := 2500
# One quiet moment between two pipelines is no rest: three rounds, so two breaks between them.
const BREAKS_LEAST := 2

var _t := T.new("worker_rest_test")
var _gate := Semaphore.new()


func _initialize() -> void:
	_run.call_deferred()


func _until(rest: WorkerRest, limit_ms: int) -> int:
	var from := SimClock.display_msec()
	while SimClock.display_msec() - from < limit_ms:
		if rest.rests():
			return SimClock.display_msec() - from
		await process_frame
	return -1


func _run() -> void:
	var threads := OS.get_processor_count()
	var took := await _until(WorkerRest.new(), FREE_LIMIT_MS)
	_t.check("free threads are noticed", took >= 0, "after %d ms" % took)
	_t.check("but not after one round", took >= WorkerRest.GAP_MS * BREAKS_LEAST, "after %d ms" % took)

	var hurried := WorkerRest.new()
	hurried.quick = true
	hurried.spare = 0
	took = await _until(hurried, FREE_LIMIT_MS)
	_t.check("whoever is in a hurry knows it after one round", took >= 0 and hurried.rounds() == 1, "%d rounds" % hurried.rounds())
	var last := WorkerThreadPool.add_task(_gate.wait, true)
	hurried = WorkerRest.new()
	hurried.quick = true
	hurried.spare = 0
	took = await _until(hurried, HELD_MS)
	_t.check("but waits for the last thread that works", took < 0, "after %d ms" % took)
	_gate.post()
	WorkerThreadPool.wait_for_task_completion(last)
	var busy_rounds: int = hurried.rounds()
	took = await _until(hurried, FREE_LIMIT_MS)
	_t.check("and then for as many rounds as anybody", took >= 0 and hurried.rounds() - busy_rounds >= WorkerRest.ROUNDS - 1, "%d rounds" % (hurried.rounds() - busy_rounds))

	# As many as a driver holds that builds pipelines.
	var held: Array[int] = []
	@warning_ignore("integer_division")
	for i in maxi(1, threads / 5):
		held.append(WorkerThreadPool.add_task(_gate.wait, true))
	var rest := WorkerRest.new()
	took = await _until(rest, HELD_MS)
	_t.check("threads held by long work are not free", took < 0, "%d of %d held, said free after %d ms" % [held.size(), threads, took])
	_gate.post(held.size())
	for id in held:
		WorkerThreadPool.wait_for_task_completion(id)
	took = await _until(rest, FREE_LIMIT_MS)
	_t.check("and are once the work is done", took >= 0, "after %d ms" % took)

	# The music bakes its bands on these threads.
	held.clear()
	@warning_ignore("integer_division")
	for i in maxi(1, threads / 5):
		held.append(WorkerThreadPool.add_task(OwnJobs.run.bind(_gate.wait), true))
	while OwnJobs.threads().size() < held.size():
		await process_frame
	took = await _until(WorkerRest.new(), FREE_LIMIT_MS)
	_t.check("the game's own long jobs count as free", took >= 0, "after %d ms" % took)
	_gate.post(held.size())
	for id in held:
		WorkerThreadPool.wait_for_task_completion(id)
	rest = null
	quit(_t.verdict())
