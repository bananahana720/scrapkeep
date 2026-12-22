extends SceneTree

const T := preload("res://tests/support/t.gd")
const BackgroundLoads := preload("res://src/core/background_loads.gd")

# Threaded loads side by side fill the worker pool's low priority places and can freeze the game for
# good, so BackgroundLoads runs one at a time over the whole game. The files are sound samples:
# plain data, which the headless renderer can load off the main thread.

const FOLDER := "res://assets/audio/baked_sfx/"
const WAIT_FRAMES_MAX := 2000


func _initialize() -> void:
	var t := T.new("background_loads_test")
	# One load holds two places while it preloads; the shader job the main thread waits for needs a third.
	var share: float = ProjectSettings.get_setting("threading/worker_pool/low_priority_thread_ratio")
	for threads in [4, 8]:
		t.check("%d threads give low priority jobs three places or more" % threads, clampi(int(threads * share), 1, threads - 1) >= 3, str(share))
	var paths := _fresh(30)
	t.eq("there are thirty files no one has loaded yet", paths.size(), 30)

	var frame := Engine.get_process_frames()
	for path in paths:
		BackgroundLoads.request(path)
	t.eq("thirty asked in one frame start one", _with_the_engine(paths), [paths[0]])
	t.check("all of them count as in progress", paths.all(func(p): return BackgroundLoads.status(p) == ResourceLoader.THREAD_LOAD_IN_PROGRESS))

	var urgent: String = paths[15]
	var now := BackgroundLoads.take(urgent)
	t.check("an urgent take of a waiting file returns it in the same frame",
		now is AudioStream and Engine.get_process_frames() == frame)
	t.eq("and leaves the running one alone", _with_the_engine(paths), [paths[0]])
	t.eq("a taken file is nobody's any more", BackgroundLoads.status(urgent), ResourceLoader.THREAD_LOAD_INVALID_RESOURCE)

	var started := [paths[0]]
	var most := 1
	var waited := 0
	while waited < WAIT_FRAMES_MAX and paths.any(func(p): return BackgroundLoads.status(p) == ResourceLoader.THREAD_LOAD_IN_PROGRESS):
		await process_frame
		waited += 1
		var running := _with_the_engine(paths)
		most = maxi(most, running.size())
		for path in running:
			if path not in started:
				started.append(path)
	t.eq("never more than one runs", most, 1)
	var want := paths.duplicate()
	want.erase(urgent)
	t.eq("they run in the order asked", started, want)
	t.check("all arrive with nobody taking them", want.all(func(p): return BackgroundLoads.status(p) == ResourceLoader.THREAD_LOAD_LOADED),
		"after %d frames" % waited)
	t.check("each take hands over its file", want.all(func(p): return BackgroundLoads.take(p) is AudioStream))

	var more := _fresh(4)
	for path in [more[0], more[1], more[1], more[2]]:
		BackgroundLoads.request(path)
	BackgroundLoads.drop(more[2])
	t.check("two who asked for one file both get it", BackgroundLoads.take(more[1]) != null and BackgroundLoads.take(more[1]) != null
		and BackgroundLoads.status(more[1]) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE)
	BackgroundLoads.take(more[0])
	for i in 3:
		await process_frame
	t.check("a waiting file that was dropped is never loaded", not ResourceLoader.has_cached(more[2]) and _with_the_engine(more).is_empty())

	var left := _fresh(3)
	for path in left:
		BackgroundLoads.request(path)
	BackgroundLoads.reset_for_tests()
	t.check("a reset forgets every file and leaves no load with the engine",
		left.all(func(p): return BackgroundLoads.status(p) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE) and _with_the_engine(left).is_empty())
	for i in 3:
		await process_frame
	t.check("nothing starts after a reset", _with_the_engine(left).is_empty() and not ResourceLoader.has_cached(left[2]))
	quit(t.verdict())


func _fresh(count: int) -> Array:
	var out := []
	for file in DirAccess.get_files_at(FOLDER):
		var path := FOLDER + file.trim_suffix(".import")
		if file.ends_with(".import") and not ResourceLoader.has_cached(path) and BackgroundLoads.status(path) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			out.append(path)
			if out.size() == count:
				break
	return out


# The ones the engine holds a threaded load for.
func _with_the_engine(paths: Array) -> Array:
	return paths.filter(func(p): return ResourceLoader.load_threaded_get_status(p) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE)
