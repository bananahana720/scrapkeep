extends RefCounted

# The file beside the saved run that holds what has changed since the last entrance. The saved run stays valid without
# it: a missing, damaged or foreign file means that Continue starts from the entrance.
#
# Building the text and writing it happen on a worker. The worker looks at the saved run first and leaves the disk
# alone unless that run is still alive there, so nothing can come back after its end.
#
# The text begins with a seal over all that follows it. A file that was changed or cut anywhere is refused whole, so no
# owner has to doubt what it finds in its part.

const SafeStore := preload("res://src/core/safe_store.gd")

const SCHEMA := 1
const SUFFIX := ".park"
const SEAL := "{\"seal\":\"%s\","

var path := ""
var last_error := ""
var _run_path := ""
var _task := -1
var _next := {}
var _out := {}


func _init(run_path: String) -> void:
	_run_path = run_path
	path = run_path + SUFFIX


# Give a document that nobody changes afterwards: the worker reads it.
func write(doc: Dictionary) -> void:
	_next = doc
	poll()


func poll() -> void:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			# A newer document must not wait for the next write: a paused game asks for none.
			var frame: Signal = (Engine.get_main_loop() as SceneTree).process_frame
			if not _next.is_empty() and not frame.is_connected(poll):
				frame.connect(poll, CONNECT_ONE_SHOT)
			return
		_end_task()
	if _next.is_empty():
		return
	var doc := _next
	_next = {}
	_out = {}
	_task = WorkerThreadPool.add_task(_put.bind(path, _run_path, doc, _out), false, "run progress")


func busy() -> bool:
	return not _next.is_empty() or (_task >= 0 and not WorkerThreadPool.is_task_completed(_task))


# Everything asked for so far is on the disk, or refused, when this returns.
func flush() -> void:
	if _task >= 0:
		_end_task()
	if not _next.is_empty():
		var doc := _next
		_next = {}
		_put(path, _run_path, doc, _out)
		last_error = String(_out.get("error", ""))


func drop() -> void:
	_next = {}
	if _task >= 0:
		_end_task()
	_out = {}
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


# What was written for this stage of this run, or nothing.
func read(run_id: String, stage: int) -> Dictionary:
	flush()
	if run_id.is_empty():
		return {}
	var held := SafeStore.read_json(path)
	if held.state != "ok":
		last_error = "" if held.state == "missing" else "%s: %s" % [path, held.state]
		return {}
	if not _seal_holds(held.bytes):
		last_error = "%s is damaged" % path
		return {}
	var doc: Dictionary = held.doc
	if not doc.get("schema") in [SCHEMA, float(SCHEMA)] or not doc.get("run_id") is String or doc.run_id != run_id \
			or not doc.get("stage") is float or int(doc.stage) != stage:
		last_error = "%s belongs to something else" % path
		return {}
	last_error = ""
	return doc


func _end_task() -> void:
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	last_error = String(_out.get("error", ""))


static func sealed(doc: Dictionary) -> String:
	var rest := JSON.stringify(doc, "", true, true).substr(1)
	return SEAL % rest.md5_text() + rest


static func _seal_holds(bytes: PackedByteArray) -> bool:
	var text := bytes.get_string_from_utf8()
	var length := (SEAL % "".md5_text()).length()
	return text.left(length) == SEAL % text.substr(length).md5_text()


# Runs on a worker.
static func _put(to: String, run_path: String, doc: Dictionary, out: Dictionary) -> void:
	out["error"] = ""
	if not _alive_on_disk(run_path, String(doc.run_id)):
		out["error"] = "the saved run is not this one"
		return
	if not SafeStore.all_finite(doc):
		out["error"] = "a number is not finite"
		return
	var err := SafeStore.write_atomic(to, sealed(doc))
	if err != OK:
		out["error"] = error_string(err)


static func _alive_on_disk(run_path: String, run_id: String) -> bool:
	var held := SafeStore.read_json(run_path)
	return String(held.state) == "ok" and held.doc.get("run") is Dictionary and not run_id.is_empty() \
		and String(held.doc.run.get("run_id", "")) == run_id and not bool(held.doc.get("ended", false)) \
		and not bool(held.doc.run.get("cleared", false))
