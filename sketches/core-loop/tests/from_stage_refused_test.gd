extends SceneTree

# Run: godot --headless --path sketches/core-loop --script res://tests/from_stage_refused_test.gd
# A tool asked to start in a park its table lacks must fail with exit code 2 and leave no result: it used to play the
# table's last park and report it. One real launch of bot_run, cut short after a second of the game should it play after
# all. That --table=beyond still enters stage 8 is held by warden_names_stage_test.gd and safe_return_great_test.gd.
# guards: src/core/flow.gd enter_stage

const T := preload("res://tests/support/t.gd")

const STAGE := 8
const TICKS := 90

var _t := T.new("from_stage_refused_test")


func _initialize() -> void:
	var refused := _launch("park")
	var result: String = refused.result
	var _a := _t.eq("a park the table lacks: exit code", refused.code, 2)
	var _b := _t.check("and no result", result == "", result.left(200))
	quit(_t.verdict())


# The exit code of the run and the result rows it left. Its saves go under this test's own folder.
func _launch(table: String) -> Dictionary:
	var out := OS.get_user_data_dir().path_join("from_stage_refused/%s-%d" % [table, OS.get_process_id()])
	var args := PackedStringArray()
	for pair: Array in [["XDG_DATA_HOME", "data"], ["XDG_CONFIG_HOME", "config"], ["XDG_CACHE_HOME", "cache"]]:
		var _made := DirAccess.make_dir_recursive_absolute(out.path_join(pair[1]))
		args = args + PackedStringArray(["%s=%s" % [pair[0], out.path_join(pair[1])]])
	if OS.get_name() == "macOS":
		args = args + PackedStringArray(["HOME=" + out.path_join("data")])
	args.append_array(PackedStringArray([OS.get_executable_path(), "--headless", "--fixed-fps", "90", "--path",
		ProjectSettings.globalize_path("res://"), "--script", "res://tools/bot_run.gd", "--", "--out=" + out,
		"--policy=skipper", "--seeds=1", "--warm-opening=0", "--table=" + table, "--from-stage=%d" % STAGE, "--ticks=%d" % TICKS]))
	var output := []
	var code := OS.execute("env", args, output, true)
	var result := FileAccess.get_file_as_string(out.path_join("bots.ndjson")) if FileAccess.file_exists(out.path_join("bots.ndjson")) else ""
	return {"code": code, "result": result}
