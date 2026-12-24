extends SceneTree

# A layered scan must reach the card once. A pool thread that loads a file for itself can read it twice (Godot 4.7.2), and
# the freed second copy crashes the graphics driver. So the main thread asks for every such scan first.

const T := preload("res://tests/support/t.gd")
const BackgroundLoads := preload("res://src/core/background_loads.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const WorldSurface := preload("res://src/presentation/world_surface.gd")
const FRAMES_MAX := 2000
const TROUGH: Array[String] = ["res://assets/textures/surfaces/trough_staves_ah.webp", "res://assets/textures/surfaces/trough_staves_nr.webp"]
const SCRIPT := "res://src/combat/hot_floor.gd"
const SOUNDS := "res://assets/audio/baked_sfx/"


# Stands in for the engine's reader of the scans and counts how often each is read.
class Reader:
	extends ResourceFormatLoader

	var reads := {}
	var lock := Mutex.new()

	func _recognize_path(path: String, _type: StringName) -> bool:
		return BackgroundLoads.is_scan(path)

	func _handles_type(_type: StringName) -> bool:
		return true

	func _get_resource_type(path: String) -> String:
		return "Texture2DArray" if _recognize_path(path, &"") else ""

	func _load(path: String, _original: String, _threads: bool, _mode: int) -> Variant:
		lock.lock()
		reads[path] = reads.get(path, 0) + 1
		lock.unlock()
		return PlaceholderTexture2DArray.new()


var t := T.new("layered_scans_test")
var _gate := Semaphore.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_names()
	_check_order()
	var reader := Reader.new()
	ResourceLoader.add_resource_format_loader(reader, true)
	await _check_line(reader)
	await _check_reads(reader)
	ResourceLoader.remove_resource_format_loader(reader)
	BackgroundLoads.reset_for_tests()
	quit(t.verdict())


# What reading a script brings along: what it preloads or extends, and what those name in turn.
static func _brings(path: String, known: Dictionary) -> void:
	if known.has(path):
		return
	known[path] = true
	if path.get_extension() not in ["gd", "tres", "tscn", "gdshader"]:
		return
	var script := path.ends_with(".gd")
	var text := RegEx.create_from_string("(?m)^\\s*#.*$").sub(FileAccess.get_file_as_string(path), "", true)
	var pattern := "(?m)preload\\(\"(res://[^\"]+)\"\\)|^extends \"(res://[^\"]+)\"" if script else "path=\"(res://[^\"]+)\""
	for found in RegEx.create_from_string(pattern).search_all(text):
		_brings(found.get_string(1) + (found.get_string(2) if script else ""), known)


static func _layered(path: String) -> bool:
	return path.ends_with(".webp") and FileAccess.get_file_as_string(path + ".import").contains("importer=\"2d_array_texture\"")


# BackgroundLoads knows a layered scan by its name.
func _check_names() -> void:
	var folder := "res://assets/textures/surfaces/"
	var files := Array(DirAccess.get_files_at(folder)).filter(func(file: String) -> bool: return file.ends_with(".import"))
	var paths := files.map(func(file: String) -> String: return folder + file.trim_suffix(".import"))
	t.check("there are layered scans", paths.any(_layered))
	t.eq("a layered scan and nothing else is named like one", paths.filter(func(path: String) -> bool: return _layered(path) != BackgroundLoads.is_scan(path)), [])


# While no pool thread is free, what was started stays started, so nothing here hangs on how fast a file loads.
func _check_line(reader: Reader) -> void:
	var sounds: Array[String] = []
	for file in DirAccess.get_files_at(SOUNDS):
		if file.ends_with(".import") and sounds.size() < 2:
			sounds.append(SOUNDS + file.trim_suffix(".import"))
	t.check("nothing of the line is loaded yet", not (sounds + TROUGH + ([SCRIPT] as Array[String])).any(ResourceLoader.has_cached))

	BackgroundLoads.reset_for_tests(3)
	var busy := _hold_threads(OS.get_processor_count())
	BackgroundLoads.request(TROUGH[0])
	BackgroundLoads.request(SCRIPT)
	t.eq("with room for three, a script waits while a scan loads", BackgroundLoads.running(), [TROUGH[0]])
	_free_threads(busy)
	t.eq("then it loads too", await _starts([TROUGH[0], SCRIPT]), [TROUGH[0], SCRIPT])

	BackgroundLoads.reset_for_tests(1)
	busy = _hold_threads(OS.get_processor_count())
	var asked: Array[String] = [sounds[0], sounds[1], TROUGH[1]]
	for path in asked:
		BackgroundLoads.request(path)
	_free_threads(busy)
	t.eq("a scan goes ahead of what still waits", await _starts(asked), [sounds[0], TROUGH[1], sounds[1]])
	t.eq("each scan is read once", TROUGH.map(func(path: String) -> int: return reader.reads.get(path, 0)), [1, 1])


# The order in which these start, until all have arrived.
func _starts(asked: Array[String]) -> Array[String]:
	var started := BackgroundLoads.running()
	for i in FRAMES_MAX:
		if not asked.any(func(path: String) -> bool: return BackgroundLoads.status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS):
			break
		await process_frame
		for path in BackgroundLoads.running():
			if path not in started:
				started.append(path)
	for path in asked:
		BackgroundLoads.drop(path)
	return started


func _hold_threads(count: int) -> Array[int]:
	var busy: Array[int] = []
	for i in count:
		busy.append(WorkerThreadPool.add_task(_gate.wait, true))
	return busy


func _free_threads(busy: Array[int]) -> void:
	_gate.post(busy.size())
	for task in busy:
		WorkerThreadPool.wait_for_task_completion(task)


func _check_order() -> void:
	var game: Dictionary = (load("res://src/game.gd") as Script).get_script_constant_map()
	var queue: Array = game.PARK_BG_PATHS + game.SCENERY_PATHS.values() + game.GAMEPLAY_BG_PATHS + game.MENU_PATHS
	var start := {}
	_brings("res://src/game.gd", start)
	t.eq("the game's own script brings no layered scan along", start.keys().filter(_layered), [])
	var asked := {}
	var late: Array[String] = []
	var brought := {}
	for path: String in queue:
		asked[path] = true
		var known := {}
		_brings(path, known)
		for scan: String in known.keys().filter(_layered):
			brought[scan] = true
			if not asked.has(scan):
				late.append("%s by %s" % [scan.get_file(), path.get_file()])
	t.check("scripts bring layered scans along", brought.size() >= 4, str(brought.keys()))
	t.eq("each is asked for before the first script that brings it", late, [])


func _check_reads(reader: Reader) -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.current = true
	BackgroundLoads.reset_for_tests(1)
	for id: String in ["park_pit", "park_islands"]:
		var files := WorldSurface.files(id)
		t.check("%s: nobody holds its scans yet" % id, not files.any(ResourceLoader.has_cached))
		# Like the shaders of a first start: they leave one pool thread to the ground.
		var others := _hold_threads(OS.get_processor_count() - 1)
		var ground := ParkTerrain.new()
		root.add_child(ground)
		ground.start(id, null, true, ParkTerrain.make_render(root, "Render_" + id, id))
		var frames := 0
		while ground.phase == ParkTerrain.Phase.LOADING and frames < FRAMES_MAX:
			frames += 1
			await process_frame
		t.check("%s: its ground is read" % id, ground.phase != ParkTerrain.Phase.LOADING, "after %d frames" % frames)
		# The last free thread takes its jobs in order, so whatever the engine had queued is done before this one.
		WorkerThreadPool.wait_for_task_completion(WorkerThreadPool.add_task(func() -> void: pass))
		_free_threads(others)
		t.eq("%s: each of its scans is read once" % id, files.map(func(path: String) -> int: return reader.reads.get(path, 0)), [1, 1])
		ground.free()
