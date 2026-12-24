extends RefCounted

# Says what a long frame was busy with: the two nodes that entered the tree around its longest
# pause, how many entered in all, and which files were still loading.

const BackgroundLoads := preload("res://src/core/background_loads.gd")

var _count := 0
var _last := "frame start"
var _last_at := 0
var _pause := 0
var _around := ""


# Reads nothing: it is asked about every file first, on the thread that loads it, and notes it.
class LoadTrace extends ResourceFormatLoader:
	var aloud := false
	var scenes := {}
	var _lock := Mutex.new()

	func _recognize_path(path: String, _type: StringName) -> bool:
		if aloud:
			print("LIVE_LOAD us=%d thread=%d %s" % [Time.get_ticks_usec(), OS.get_thread_caller_id(), path])
		if path.ends_with(".scn"):
			_lock.lock()
			scenes[path] = true
			_lock.unlock()
		return false

	func scene_files() -> PackedStringArray:
		_lock.lock()
		var files := PackedStringArray(scenes.keys())
		_lock.unlock()
		return files


static var trace: LoadTrace


func _init() -> void:
	var flags := OS.get_cmdline_user_args()
	if "--trace-loads" in flags or "--collect-materials" in flags:
		trace = LoadTrace.new()
		trace.aloud = "--trace-loads" in flags
		ResourceLoader.add_resource_format_loader(trace, true)


static func reset_for_tests() -> void:
	trace = null


func watch(tree: SceneTree) -> void:
	tree.node_added.connect(_arrived)
	begin()


func begin() -> void:
	_count = 0
	_last = "frame start"
	_last_at = Time.get_ticks_usec()
	_pause = 0
	_around = ""


func told() -> String:
	_note("frame end")
	return "nodes=%d pause_ms=%d between=%s loading=%s" % [_count, _pause / 1000.0, _around, BackgroundLoads.running()]


func _arrived(node: Node) -> void:
	_count += 1
	_note(str(node.get_path()))


func _note(what: String) -> void:
	var now := Time.get_ticks_usec()
	if now - _last_at > _pause:
		_pause = now - _last_at
		_around = "%s | %s" % [_last, what]
	_last = what
	_last_at = now
