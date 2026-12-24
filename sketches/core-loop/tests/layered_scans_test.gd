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
	var pattern := "(?m)^[^#\\n]*preload\\(\"(res://[^\"]+)\"\\)|^extends \"(res://[^\"]+)\"" if path.ends_with(".gd") else "path=\"(res://[^\"]+)\""
	for found in RegEx.create_from_string(pattern).search_all(FileAccess.get_file_as_string(path)):
		_brings(found.get_string(1) + (found.get_string(2) if path.ends_with(".gd") else ""), known)


static func _layered(path: String) -> bool:
	return path.ends_with(".webp") and FileAccess.get_file_as_string(path + ".import").contains("importer=\"2d_array_texture\"")


# BackgroundLoads knows a layered scan by its name.
func _check_names() -> void:
	var folder := "res://assets/textures/surfaces/"
	var files := Array(DirAccess.get_files_at(folder)).filter(func(file: String) -> bool: return file.ends_with(".import"))
	var paths := files.map(func(file: String) -> String: return folder + file.trim_suffix(".import"))
	t.check("there are layered scans", paths.any(_layered))
	t.eq("a layered scan and nothing else is named like one", paths.filter(func(path: String) -> bool: return _layered(path) != BackgroundLoads.is_scan(path)), [])


# With room for three loads and no pool thread free: scans go ahead of what waits, and no script starts beside them.
func _check_line(reader: Reader) -> void:
	var sounds: Array[String] = []
	for file in DirAccess.get_files_at(SOUNDS):
		if file.ends_with(".import") and sounds.size() < 4:
			sounds.append(SOUNDS + file.trim_suffix(".import"))
	var asked: Array[String] = sounds + ([SCRIPT] as Array[String]) + TROUGH
	t.check("nothing of the line is loaded yet", not asked.any(ResourceLoader.has_cached))
	BackgroundLoads.reset_for_tests(3)
	var busy: Array[int] = []
	for i in OS.get_processor_count():
		busy.append(WorkerThreadPool.add_task(_gate.wait, true))
	for path in asked:
		BackgroundLoads.request(path)
	t.eq("the first three run", BackgroundLoads.running(), sounds.slice(0, 3))
	_gate.post(busy.size())
	for task in busy:
		WorkerThreadPool.wait_for_task_completion(task)
	var started := BackgroundLoads.running()
	var side_by_side := 0
	var frames := 0
	while frames < FRAMES_MAX and asked.any(func(path: String) -> bool: return BackgroundLoads.status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS):
		var running := BackgroundLoads.running()
		side_by_side += int(running.has(SCRIPT) and running.any(BackgroundLoads.is_scan))
		for path in running:
			if path not in started:
				started.append(path)
		frames += 1
		await process_frame
	t.eq("then the scans, before the sound and the script that were asked for earlier", started.slice(3, 5), TROUGH)
	t.check("the script runs, but never beside a scan", started.has(SCRIPT) and side_by_side == 0, "%d frames" % side_by_side)
	t.eq("each scan is read once", TROUGH.map(func(path: String) -> int: return reader.reads.get(path, 0)), [1, 1])
	for path in asked:
		BackgroundLoads.drop(path)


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
		var others: Array[int] = []
		for i in OS.get_processor_count() - 1:
			others.append(WorkerThreadPool.add_task(_gate.wait, true))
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
		_gate.post(others.size())
		for task in others:
			WorkerThreadPool.wait_for_task_completion(task)
		t.eq("%s: each of its scans is read once" % id, files.map(func(path: String) -> int: return reader.reads.get(path, 0)), [1, 1])
		ground.free()
