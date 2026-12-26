extends RefCounted
# One run's file. Rows are turned into text and written on a worker thread, one batch at a time.

const SafeStore := preload("res://src/core/safe_store.gd")
const NAME_PATTERN := "^run-\\d{8}T\\d{6}-[A-Za-z0-9_-]+\\.jsonl$"
const KEEP := 40
const MAX_BYTES := 1000000
# Kept free under the cap, so the row that ends the run always fits.
const END_ROOM := 1024

var path := ""
var dropped := 0
var error := OK

var _bytes := 0


func _init(dir: String, stamp: String, run_id: String) -> void:
	var id := RegEx.create_from_string("[^A-Za-z0-9_-]").sub(run_id, "_", true)
	path = dir.path_join("run-%s-%s.jsonl" % [stamp, id])


func write(rows: Array) -> void:
	if error != OK:
		return
	var opening := _bytes == 0
	if opening:
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var lines := PackedStringArray()
	for row in rows:
		var last: bool = row["k"] == "end"
		if last:
			row["dropped"] = dropped
		var line := JSON.stringify(row, "", false)
		var size := line.to_utf8_buffer().size() + 1
		if _bytes + size > MAX_BYTES - (0 if last else END_ROOM):
			dropped += 1
			continue
		_bytes += size
		lines.append(line)
	if lines.is_empty():
		return
	error = SafeStore.append_line(path, "\n".join(lines))
	if error != OK:
		push_warning("run telemetry: cannot write %s (%s)" % [path, error_string(error)])
	elif opening:
		prune(path.get_base_dir())


# Only files this recorder could have named are ever removed.
static func prune(dir: String) -> void:
	var pattern := RegEx.create_from_string(NAME_PATTERN)
	var ours: Array[String] = []
	for file in DirAccess.get_files_at(dir):
		if pattern.search(file) != null:
			ours.append(file)
	ours.sort()
	for i in ours.size() - KEEP:
		DirAccess.remove_absolute(dir.path_join(ours[i]))
