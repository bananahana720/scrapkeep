extends RefCounted

# Long jobs of the game's own on the worker threads. Whoever waits until no thread compiles shaders any more must not
# wait for these as well, so a job that can take seconds runs through here.

static var _lock := Mutex.new()
static var _threads := {}


static func run(job: Callable) -> void:
	var thread := OS.get_thread_caller_id()
	_lock.lock()
	_threads[thread] = true
	_lock.unlock()
	job.call()
	_lock.lock()
	_threads.erase(thread)
	_lock.unlock()


# The threads that are inside such a job right now.
static func threads() -> Array:
	_lock.lock()
	var now := _threads.keys()
	_lock.unlock()
	return now


static func reset_for_tests() -> void:
	_lock.lock()
	_threads.clear()
	_lock.unlock()
