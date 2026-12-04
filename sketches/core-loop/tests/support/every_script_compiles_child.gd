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
	var paths := SourceScan.sources(t, Array(OS.get_cmdline_user_args())).keys()
	for path in paths:
		var seen := errors.rows.size()
		var script = load(path)
		if script is Script and script.can_instantiate() and errors.rows.size() == seen:
			continue
		t.check(path, false, _first_error(errors.rows, seen, path))
	t.check("scripts read", not paths.is_empty(), "%d" % paths.size())
	quit(t.verdict())


static func _first_error(rows: Array[String], seen: int, path: String) -> String:
	if rows.size() > seen:
		return rows[seen]
	for row in rows:
		if row.begins_with(path + ":"):
			return row
	return "did not compile"
