extends SceneTree

const T := preload("res://tests/support/t.gd")
const BackgroundLoads := preload("res://src/core/background_loads.gd")

# Threaded loads side by side can fill the worker pool's low priority places and freeze the game for
# good, so BackgroundLoads runs only as many as leave a place free. The files are sound samples and
# two small scripts, which the headless renderer can load off the main thread.

const FOLDER := "res://assets/audio/baked_sfx/"
const SCRIPTS: Array[String] = ["res://src/combat/hot_floor.gd", "res://src/combat/hitscan.gd"]
const WAIT_FRAMES_MAX := 2000


func _initialize() -> void:
	var t := T.new("background_loads_test")
	var share: float = ProjectSettings.get_setting("threading/worker_pool/low_priority_thread_ratio")
	var full := range(4, 65).filter(func(threads):
		var places := clampi(int(threads * share), 1, threads - 1)
		var lanes := BackgroundLoads.lanes_for(threads, share)
		# Two places each as measured, three each where there is room to run more than one.
		return lanes * 2 >= places or (lanes > 1 and lanes * 3 >= places))
	t.eq("on every computer from 4 to 64 threads a place stays free", full, [])
	t.eq("4 and 8 threads load one at a time", [BackgroundLoads.lanes_for(4, share), BackgroundLoads.lanes_for(8, share)], [1, 1])
	t.check("a 16 thread computer loads more than one", BackgroundLoads.lanes_for(16, share) > 1)

	BackgroundLoads.reset_for_tests(1)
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

	BackgroundLoads.reset_for_tests(3)
	var wide := _fresh(12)
	for path in wide:
		BackgroundLoads.request(path)
	t.eq("with three lanes the first three start", _with_the_engine(wide), wide.slice(0, 3))
	most = 3
	waited = 0
	while waited < WAIT_FRAMES_MAX and wide.any(func(p): return BackgroundLoads.status(p) == ResourceLoader.THREAD_LOAD_IN_PROGRESS):
		await process_frame
		waited += 1
		most = maxi(most, _with_the_engine(wide).size())
	t.check("never more than three, and all arrive", most == 3 and wide.all(func(p): return BackgroundLoads.take(p) is AudioStream), str(most))

	t.check("the two scripts are not loaded yet", SCRIPTS.all(func(p): return not ResourceLoader.has_cached(p)))
	var sound: String = _fresh(1)[0]
	for path in SCRIPTS + [sound]:
		BackgroundLoads.request(path)
	t.eq("a second script waits for the first, and the file behind it goes ahead", _with_the_engine(SCRIPTS + [sound]), [SCRIPTS[0], sound])
	t.check("an urgent take of it still returns it", BackgroundLoads.take(SCRIPTS[1]) is Script)
	BackgroundLoads.take(SCRIPTS[0])
	BackgroundLoads.take(sound)

	var mended := "user://background_loads_mended.tres"
	_write(mended, "no resource yet")
	Engine.print_error_messages = false
	BackgroundLoads.request(mended)
	await _arrived(mended)
	Engine.print_error_messages = true
	t.eq("a file that will not load says so", BackgroundLoads.status(mended), ResourceLoader.THREAD_LOAD_FAILED)
	_write(mended, "[gd_resource type=\"Resource\" format=3]\n\n[resource]\n")
	BackgroundLoads.request(mended)
	await _arrived(mended)
	t.check("asked again while the first asker still holds it, it is tried again", BackgroundLoads.take(mended) != null)
	BackgroundLoads.drop(mended)

	var left := _fresh(3)
	for path in left:
		BackgroundLoads.request(path)
	BackgroundLoads.reset_for_tests()
	t.check("a reset forgets every file and leaves no load with the engine",
		left.all(func(p): return BackgroundLoads.status(p) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE) and _with_the_engine(left).is_empty())
	for i in 3:
		await process_frame
	t.check("nothing starts after a reset", _with_the_engine(left).is_empty() and not ResourceLoader.has_cached(left[2]))

	var plain := _fresh(3)
	for path in plain:
		BackgroundLoads.request(path)
	var beside := _with_the_engine(plain)
	waited = 0
	while waited < 10 and plain.any(func(p): return BackgroundLoads.status(p) == ResourceLoader.THREAD_LOAD_IN_PROGRESS):
		await process_frame
		waited += 1
		beside.append_array(_with_the_engine(plain))
	t.eq("a headless run loads nothing beside the main thread", beside, [])
	t.check("and has one more file each frame", waited in [3, 4] and plain.all(func(p): return BackgroundLoads.take(p) is AudioStream), "%d frames" % waited)
	BackgroundLoads.reset_for_tests()
	quit(t.verdict())


func _arrived(path: String) -> void:
	for i in WAIT_FRAMES_MAX:
		if BackgroundLoads.status(path) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		await process_frame


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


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
