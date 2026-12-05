extends SceneTree

const T := preload("res://tests/support/t.gd")
const Warden := preload("res://src/combat/warden.gd")
const Roster := preload("res://src/combat/roster.gd")

func _initialize() -> void:
	var t := T.new("warden_driver_ahead_test")
	var paths: Array = []
	for fam in Roster.WARDEN_FAMILIES:
		var path: String = Warden._driver_path(fam)
		if ResourceLoader.exists(path):
			paths.append(path)
	t.check("the session starts with no driver requested", not Warden._drivers_requested)
	Warden._request_drivers()
	var started := paths.filter(func(path: String): return ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE)
	t.eq("every family driver starts loading on a worker", started.size(), paths.size())
	t.check("there is a driver to load", paths.size() >= 2, str(paths))
	var got := paths.map(func(path: String): return ResourceLoader.load_threaded_get(path))
	t.eq("every driver finishes loading", got.filter(func(script): return script is GDScript).size(), paths.size())
	var same := range(paths.size()).filter(func(i: int): return load(paths[i]) == got[i])
	t.eq("a Warden's load() takes the script the worker loaded", same.size(), paths.size())
	quit(t.verdict())
