extends SceneTree

const SafeStore := preload("res://src/core/safe_store.gd")
const T := preload("res://tests/support/t.gd")
const PREFIX := "user://short_write_"
const GOOD := '{"run":"saved"}'
var payload := '{"run":"' + "è".repeat(1300) + '"}'


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "--short-write" and args[1].is_valid_int():
		_try_writes(PREFIX + args[1])
		return
	var t := T.new("safe_store_short_write_test")
	if OS.get_name() not in ["Linux", "macOS"]:
		t.skip("short writes", "requires a child process with a file size limit")
		quit(t.verdict())
		return
	var owner := str(OS.get_process_id())
	var path := PREFIX + owner
	var log_path := path + ".ndjson"
	t.eq("create the original save", SafeStore.write_atomic(path, GOOD), OK)
	t.eq("write the first journal row", SafeStore.append_line(log_path, GOOD), OK)
	# Limit only the child. The payload fits the stream buffer but cannot fit on disk.
	var output := []
	var code := OS.execute("/bin/bash", ["-c", "trap '' XFSZ && ulimit -f 1 && exec \"\\$@\"", "save",
		OS.get_executable_path(), "--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--log-file", ProjectSettings.globalize_path(path + ".log"), "--script", get_script().resource_path,
		"--", "--short-write", owner], output, true)
	t.check("a partial write reports failure and removes the temporary file", code == 0 and "SHORT_WRITE_OK" in str(output), "code=%d %s" % [code, output])
	t.eq("the original save survives", FileAccess.get_file_as_string(path), GOOD)
	t.eq("only complete journal rows remain", FileAccess.get_file_as_string(log_path), GOOD + "\n")
	t.eq("saving recovers when space returns", SafeStore.write_atomic(path, payload), OK)
	t.eq("the replacement is complete", FileAccess.get_file_as_string(path), payload)
	t.eq("appending recovers when space returns", SafeStore.append_line(log_path, payload), OK)
	t.eq("the next row stays separate", FileAccess.get_file_as_string(log_path), GOOD + "\n" + payload + "\n")
	for file in [path, log_path, path + ".log"]:
		DirAccess.remove_absolute(file)
	quit(t.verdict())


func _try_writes(path: String) -> void:
	var err := SafeStore.write_atomic(path, payload)
	var log_err := SafeStore.append_line(path + ".ndjson", payload)
	if err == OK or log_err == OK or FileAccess.file_exists(SafeStore.tmp_path(path)):
		print("save=%d journal=%d" % [err, log_err])
		quit(1)
		return
	print("SHORT_WRITE_OK")
	quit(0)
