extends Logger
# Lists the places where a script made the game wait for the drawing, when the drawing has a thread of its own.
# Start the engine with --render-thread separate. Godot warns of a wait only when the five pictures before it had one too.
# An engine made with scripts/drawing-thread/build.sh --count warns of every one, without a screen too.
# OS.add_logger(RenderWaits.new()) starts it, rows() gives the places, most pictures first: waits, pictures, first and last picture.

const SAID := "causing RenderingServer synchronizations"

var _seen: Dictionary[String, PackedInt32Array] = {}
var _lock := Mutex.new()


func _log_error(_function: String, _file: String, _line: int, code: String, rationale: String, _notify: bool, _type: int, traces: Array[ScriptBacktrace]) -> void:
	var said := rationale if rationale else code
	if not said.contains(SAID):
		return
	var steps := PackedStringArray()
	for trace in traces:
		for i in mini(trace.get_frame_count(), 4):
			var _added := steps.append("%s:%d %s" % [trace.get_frame_file(i).get_file(), trace.get_frame_line(i), trace.get_frame_function(i)])
	var key := "%s  %s" % [said.trim_prefix("Call to ").get_slice(" ", 0), " < ".join(steps)]
	_lock.lock()
	var now := Engine.get_process_frames()
	var row: PackedInt32Array = _seen.get(key, PackedInt32Array([0, 0, now, -1]))
	row[0] += 1
	row[1] += int(row[3] != now)
	row[3] = now
	_seen[key] = row
	_lock.unlock()


func rows() -> Array[String]:
	_lock.lock()
	var keys := _seen.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return _seen[a][1] > _seen[b][1])
	var out: Array[String] = []
	out.assign(keys.map(func(key: String) -> String: return "%5d in %5d, %d to %d  %s" % (Array(_seen[key]) + [key])))
	_lock.unlock()
	return out
