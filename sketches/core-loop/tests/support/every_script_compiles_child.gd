extends SceneTree

const SourceScan := preload("res://tests/support/source_scan.gd")
const T := preload("res://tests/support/t.gd")


class ErrorRows extends Logger:
	var rows: Array[String] = []

	func _log_error(_function: String, file: String, line: int, code: String,
			rationale: String, _editor_notify: bool, error_type: int,
			_script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != Logger.ERROR_TYPE_WARNING:
			rows.append("%s:%d: %s" % [file, line, (code + " " + rationale).strip_edges()])


func _initialize() -> void:
	var t := T.new("every_script_compiles_child")
	var errors := ErrorRows.new()
	OS.add_logger(errors)
	var shard_idx := 0
	var shard_total := 1
	var roots: Array = []
	for arg in OS.get_cmdline_user_args():
		var s := String(arg)
		if s.begins_with("--shard="):
			var parts := s.trim_prefix("--shard=").split("/")
			if parts.size() == 2 and parts[0].is_valid_int() and parts[1].is_valid_int():
				shard_idx = int(parts[0]) - 1
				shard_total = maxi(1, int(parts[1]))
		else:
			roots.append(s)
	var paths := SourceScan.sources(t, roots).keys()
	var checked := 0
	for i in paths.size():
		if shard_total > 1 and (i % shard_total) != shard_idx:
			continue
		var path: String = paths[i]
		checked += 1
		var seen := errors.rows.size()
		var script = load(path)
		if script is Script and script.can_instantiate() and errors.rows.size() == seen:
			continue
		t.check(path, false, _first_error(errors.rows, seen, path))
	t.check("scripts read", checked > 0, "%d" % checked)
	quit(t.verdict())


static func _first_error(rows: Array[String], seen: int, path: String) -> String:
	if rows.size() > seen:
		return rows[seen]
	for row in rows:
		if row.begins_with(path + ":"):
			return row
	return "did not compile"
