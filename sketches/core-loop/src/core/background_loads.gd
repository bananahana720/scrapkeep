extends RefCounted

# The one door for loading files in the background. Godot runs each threaded load as a low priority
# worker job, and only a few workers may run those at once. Loads that wait for the renderer can
# fill every such place while the main thread waits for a shader job queued behind them, and the
# game freezes for good. So one load runs at a time over the whole game, in the order asked.
# Main thread only.

class Ask:
	var type_hint: String
	var cache_mode: ResourceLoader.CacheMode
	var askers := 1
	var status := ResourceLoader.THREAD_LOAD_IN_PROGRESS
	var resource: Resource

	func _init(hint: String, mode: ResourceLoader.CacheMode) -> void:
		type_hint = hint
		cache_mode = mode

	func arrived(loaded: Resource) -> void:
		resource = loaded
		status = ResourceLoader.THREAD_LOAD_LOADED if loaded != null else ResourceLoader.THREAD_LOAD_FAILED


# path -> Ask, kept until everyone who asked has taken or dropped it.
static var _asks := {}
static var _waiting: Array[String] = []
static var _running := ""


static func request(path: String, type_hint := "", cache_mode := ResourceLoader.CACHE_MODE_REUSE) -> void:
	if _asks.has(path):
		_asks[path].askers += 1
		return
	_asks[path] = Ask.new(type_hint, cache_mode)
	_waiting.append(path)
	_watch()
	_start_next()


# INVALID_RESOURCE when nobody asked for it, IN_PROGRESS while it waits or loads.
static func status(path: String) -> ResourceLoader.ThreadLoadStatus:
	return _asks[path].status if _asks.has(path) else ResourceLoader.THREAD_LOAD_INVALID_RESOURCE


# The caller needs it now: a file still waiting loads on this thread, ahead of the queue.
static func take(path: String) -> Resource:
	var ask: Ask = _asks.get(path)
	if ask == null:
		return null
	if path == _running:
		_receive()
	elif ask.status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		_waiting.erase(path)
		ask.arrived(ResourceLoader.load(path, ask.type_hint, ask.cache_mode))
	_leave(path)
	return ask.resource


# The caller no longer wants it. A file still waiting is never loaded.
static func drop(path: String) -> void:
	var ask: Ask = _asks.get(path)
	if ask == null:
		return
	if ask.askers == 1:
		if path == _running:
			_receive()
		else:
			_waiting.erase(path)
	_leave(path)


# Ends the running load and forgets the waiting ones: the engine aborts when it quits mid-load.
static func settle() -> void:
	for path in _waiting:
		_asks.erase(path)
	_waiting.clear()
	if not _running.is_empty():
		_receive()


static func _leave(path: String) -> void:
	_asks[path].askers -= 1
	if _asks[path].askers <= 0:
		_asks.erase(path)


static func _receive() -> void:
	_asks[_running].arrived(ResourceLoader.load_threaded_get(_running))
	_running = ""


static func _start_next() -> void:
	while _running.is_empty() and not _waiting.is_empty():
		var path: String = _waiting.pop_front()
		var ask: Ask = _asks[path]
		if ask.cache_mode == ResourceLoader.CACHE_MODE_REUSE and ResourceLoader.has_cached(path):
			ask.arrived(load(path))
		elif ResourceLoader.load_threaded_request(path, ask.type_hint, false, ask.cache_mode) == OK:
			_running = path
		else:
			ask.arrived(null)


# Once a frame, so a file arrives even if whoever asked never looks again.
static func _step() -> void:
	if not _running.is_empty():
		if ResourceLoader.load_threaded_get_status(_running) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		_receive()
	_start_next()


static func _watch() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.process_frame.is_connected(_step):
		return
	tree.process_frame.connect(_step)
	tree.root.tree_exiting.connect(settle)


static func reset_for_tests() -> void:
	_reset()


static func _reset() -> void:
	settle()
	_asks.clear()
	_waiting.clear()
	_running = ""
