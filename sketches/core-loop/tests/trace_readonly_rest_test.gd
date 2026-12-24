# smoke: solo timeout=360s (the three capped park lines trace_readonly_test leaves out, traced and untraced)
extends "res://tests/trace_readonly_test.gd"

const REST := ["tally", "cannon", "floor"]


func _run() -> void:
	var t := T.new("trace_readonly_rest_test")
	var base := OS.get_user_data_dir().path_join("trace-readonly-rest-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(base)
	_check_lines(t, base, REST)
	quit(t.verdict())
