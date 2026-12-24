extends RefCounted

# The one door for loading files in the background. Godot runs each threaded load as a low priority
# worker job, and only a few workers may run those at once. Loads that wait for the renderer can
# fill every such place while the main thread waits for a shader job queued behind them, and the
# game freezes for good. So loads start here, and only as many run at once as leave a place free
# (lanes_for). Main thread only.

const AppShell := preload("res://src/core/app_shell.gd")
const LayeredTextures := preload("res://src/core/layered_textures.gd")
const ThreadGuard := preload("res://src/core/thread_guard.gd")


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
		if loaded is TextureLayered:
			LayeredTextures.keep(loaded.resource_path, loaded)


# path -> Ask, kept until everyone who asked has taken or dropped it.
static var _asks := {}
static var _waiting: Array[String] = []
static var _running: Array[String] = []
static var _lanes := 0


# A load holds two places while it preloads and three when what it preloads preloads again, so each
# load at once is given three and one place stays free for the job the main thread waits for.
static func lanes_for(threads: int, share: float) -> int:
	var places := clampi(int(threads * share), 1, maxi(1, threads - 1))
	@warning_ignore("integer_division")
	return maxi(1, (places - 1) / 3)


# 0 in a headless run: its renderer loses meshes that a load makes while the main thread makes
# others, so there _step loads the files itself.
static func lanes() -> int:
	if _lanes == 0:
		if AppShell.headless():
			return 0
		var threads := int(ProjectSettings.get_setting_with_override("threading/worker_pool/max_threads"))
		if threads <= 0:
			threads = OS.get_processor_count()
		_lanes = lanes_for(threads,
			ProjectSettings.get_setting_with_override("threading/worker_pool/low_priority_thread_ratio"))
	return _lanes


static func request(path: String, type_hint := "", cache_mode := ResourceLoader.CACHE_MODE_REUSE) -> void:
	var ask: Ask = _asks.get(path)
	if ask == null:
		_asks[path] = Ask.new(type_hint, cache_mode)
	else:
		ask.askers += 1
		# A failed load is tried again: an asker that never releases it would block the path for good.
		if ask.status != ResourceLoader.THREAD_LOAD_FAILED:
			return
		ask.status = ResourceLoader.THREAD_LOAD_IN_PROGRESS
	if is_scan(path):
		_waiting.insert(_waiting.filter(is_scan).size(), path)
	else:
		_waiting.append(path)
	_watch()
	_start_next()


# INVALID_RESOURCE when nobody asked for it, IN_PROGRESS while it waits or loads.
static func status(path: String) -> ResourceLoader.ThreadLoadStatus:
	return _asks[path].status if _asks.has(path) else ResourceLoader.THREAD_LOAD_INVALID_RESOURCE


static func running() -> Array[String]:
	return _running.duplicate()


# The caller needs it now: a file still waiting loads on this thread, ahead of the queue.
static func take(path: String) -> Resource:
	var ask: Ask = _asks.get(path)
	if ask == null:
		return null
	if path in _running:
		_receive(path)
	elif ask.status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		_waiting.erase(path)
		ask.arrived(ResourceLoader.load(path, ask.type_hint, ask.cache_mode))
	_leave(path)
	return ask.resource


# A layered scan, now. Everybody who wants one comes here or asks for it above, so it is read once and
# LayeredTextures lets go of it (lint L61). Not off the main thread: a pool thread can read a file twice.
static func scan(path: String) -> TextureLayered:
	if not ThreadGuard.main_only("BackgroundLoads.scan"):
		return null
	if path in _running:
		_receive(path)
	var texture := ResourceLoader.load(path) as TextureLayered
	LayeredTextures.keep(path, texture)
	return texture


# The caller no longer wants it. A file still waiting is never loaded.
static func drop(path: String) -> void:
	var ask: Ask = _asks.get(path)
	if ask == null:
		return
	if ask.askers == 1:
		if path in _running:
			_receive(path)
		else:
			_waiting.erase(path)
	_leave(path)


# take and drop release one ask, whoever calls them. An owner that may not be the only one to ask
# for a path keeps its asks in claims, so it never releases another's.
static func claim(claims: Dictionary, path: String) -> void:
	if not claims.has(path):
		claims[path] = true
		request(path)


static func take_claimed(claims: Dictionary, path: String) -> Resource:
	return take(path) if claims.erase(path) else null


static func drop_claims(claims: Dictionary) -> void:
	for path: String in claims:
		drop(path)
	claims.clear()


# Ends the running loads and forgets the waiting ones: the engine aborts when it quits mid-load.
static func settle() -> void:
	for path in _waiting:
		_asks.erase(path)
	_waiting.clear()
	for path in _running.duplicate():
		_receive(path)


static func _leave(path: String) -> void:
	_asks[path].askers -= 1
	if _asks[path].askers <= 0:
		_asks.erase(path)


static func _receive(path: String) -> void:
	_asks[path].arrived(ResourceLoader.load_threaded_get(path))
	_running.erase(path)


# Starts what has a lane, in the order asked, scans first: the ground of a park waits for them. One
# script at a time, because Godot can deadlock on scripts loaded side by side; other files pass a
# script that has to wait. No script beside a scan either: a script that preloads it could read it
# a second time (see WorldSurface.ask).
static func _start_next() -> void:
	var at := 0
	while _running.size() < lanes() and at < _waiting.size():
		var path := _waiting[at]
		var ask: Ask = _asks[path]
		var cached := ask.cache_mode == ResourceLoader.CACHE_MODE_REUSE and ResourceLoader.has_cached(path)
		if not cached and _is_script(path) and _running.any(func(other: String) -> bool: return _is_script(other) or is_scan(other)):
			at += 1
			continue
		_waiting.remove_at(at)
		if cached:
			ask.arrived(load(path))
		elif ResourceLoader.load_threaded_request(path, ask.type_hint, false, ask.cache_mode) == OK:
			_running.append(path)
		else:
			ask.arrived(null)


static func _is_script(path: String) -> bool:
	return path.ends_with(".gd")


# A picture with several layers. Their names end alike.
static func is_scan(path: String) -> bool:
	return path.ends_with("_ah.webp") or path.ends_with("_nr.webp")


# Once a frame, so a file arrives even if whoever asked never looks again.
static func _step() -> void:
	for path in _running.duplicate():
		if ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_receive(path)
	if lanes() == 0 and not _waiting.is_empty():
		var path: String = _waiting.pop_front()
		var ask: Ask = _asks[path]
		ask.arrived(ResourceLoader.load(path, ask.type_hint, ask.cache_mode))
	_start_next()


static func _watch() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.process_frame.is_connected(_step):
		return
	tree.process_frame.connect(_step)
	tree.root.tree_exiting.connect(settle)


# 0 lanes: as many as this run allows.
static func reset_for_tests(lane_count := 0) -> void:
	_reset()
	_lanes = lane_count


static func _reset() -> void:
	settle()
	_asks.clear()
	_waiting.clear()
	_running.clear()
	_lanes = 0
