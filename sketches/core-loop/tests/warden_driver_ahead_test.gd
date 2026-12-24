# smoke: solo timeout=60s (asserts fresh session ResourceLoader state)
extends SceneTree

const BackgroundLoads := preload("res://src/core/background_loads.gd")
const T := preload("res://tests/support/t.gd")
const Warden := preload("res://src/combat/warden.gd")
const Roster := preload("res://src/combat/roster.gd")
const WAIT_FRAMES_MAX := 2000

# A later world's first Warden loaded its family driver (warden_swarm.gd) on the main thread, 20 ms of
# the Dig's entry tick (cloud, 13 Nov 2026). The first Warden set up starts every family's driver
# loading on a worker, once a session; each is taken as it arrives and kept, so none stays asked for.

func _initialize() -> void:
	var t := T.new("warden_driver_ahead_test")
	var paths: Array = []
	for fam in Roster.WARDEN_FAMILIES:
		var path: String = Warden._driver_path(fam)
		if ResourceLoader.exists(path):
			paths.append(path)
	t.check("the session starts with no driver requested", not Warden._drivers_requested)
	var uncached := paths.filter(func(path: String): return not ResourceLoader.has_cached(path))
	Warden._request_drivers()
	var started := uncached.filter(func(path: String): return BackgroundLoads.status(path) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE)
	t.eq("every family driver is asked for in the background", started.size(), uncached.size())
	t.check("there is a driver to load", paths.size() >= 2, str(paths))
	# Nobody calls for them: they arrive one by one over the frames.
	var waited := 0
	var asked := func(path: String): return BackgroundLoads.status(path) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE
	while waited < WAIT_FRAMES_MAX and uncached.any(asked):
		await process_frame
		waited += 1
	t.eq("no driver stays asked for once it has arrived", uncached.filter(asked), [])
	t.eq("and each is kept, so a Warden reads it without loading",
		uncached.filter(func(path: String): return ResourceLoader.has_cached(path)).size(), uncached.size())
	var cached_ok := paths.filter(func(path: String): return not uncached.has(path)).all(func(path: String): return load(path) is GDScript)
	t.check("already-cached drivers remain valid scripts", cached_ok)
	quit(t.verdict())
