extends Logger

# The engine can return success after a failed draw. Watch the rendering
# server while the bot owns the scene, including runs stopped by --quit-after.
var _lock := Mutex.new()
var _count := 0
var _first := ""


func start() -> void:
	if DisplayServer.get_name() != "headless":
		OS.add_logger(self)


func _log_error(function: String, file: String, line: int, code: String,
		rationale: String, _notify: bool, kind: int, _traces: Array[ScriptBacktrace]) -> void:
	if kind == ERROR_TYPE_WARNING:
		return
	if kind != ERROR_TYPE_SHADER and not (file.begins_with("servers/rendering/") or file.begins_with("drivers/metal/") \
			or file.begins_with("drivers/vulkan/") or file.begins_with("drivers/gles3/")):
		return
	_lock.lock()
	_count += 1
	if _count == 1:
		_first = "%s (%s:%d) %s" % [function, file, line, rationale if rationale != "" else code]
	_lock.unlock()


func finish(tree: SceneTree) -> void:
	if DisplayServer.get_name() == "headless":
		return
	OS.remove_logger(self)
	_lock.lock()
	var count := _count
	var first := _first
	_lock.unlock()
	print("render errors: %d%s" % [count, " first: " + first if count > 0 else ""])
	if count > 0:
		tree.quit(1)
