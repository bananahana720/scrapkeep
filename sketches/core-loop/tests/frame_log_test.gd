extends SceneTree

const ChildRuns := preload("res://tests/trees/child_runs.gd")
const FrameLog := preload("res://src/core/frame_log.gd")
const T := preload("res://tests/support/t.gd")

# --frame-log (src/core/frame_log.gd), the frame log scripts/frametime-check.mjs reads on macOS:
#   - without the flag the game is not asked for one (wanted() is false);
#   - frames before the warmup are not logged; the first one after it is timed from the frame before;
#   - the file is written once the logged frames reach --frame-log-seconds, and frames after are not;
#   - the file holds an info pair, a "frametime" header, then one row a frame in milliseconds.
# Evidence limit: headless draws no frames, so the frames here are fed to frame() by hand. That
# RenderingServer.frame_post_draw fires once a presented frame, and what the log costs on a GPU,
# is shown only by a windowed run (node scripts/frametime-check.mjs --capture=engine).

var _t := T.new("frame_log_test")


func _initialize() -> void:
	var user_args := OS.get_cmdline_user_args()
	if user_args.has("--child-empty"):
		_run_child_empty()
		return
	if user_args.has("--child-clamped"):
		_run_child_clamped()
		return
	_t.check("no --frame-log flag, no log wanted", not FrameLog.wanted(), "user args %s" % [user_args])
	var file := OS.get_user_data_dir().path_join("frame-log-test-%d.csv" % OS.get_process_id())
	var frame_log = FrameLog.new()
	frame_log.path = file
	frame_log.warmup_s = 1.0
	frame_log.seconds = 0.1
	# 0.99 s and 0.995 s are warmup; 1.005 s is the first logged frame, 10 ms after the one before.
	for usec in [990000, 995000, 1005000, 1021700, 1081700, 1091700]:
		frame_log.frame(usec)
	_t.check("not written before the logged frames reach the seconds", not frame_log.written and not FileAccess.file_exists(file), "written %s" % frame_log.written)
	frame_log.frame(1101700)
	_t.check("written once the logged frames reach the seconds", frame_log.written and FileAccess.file_exists(file), "written %s" % frame_log.written)
	frame_log.frame(1201700)
	var lines := FileAccess.get_file_as_string(file).split("\n", false)
	_t.check("an info pair before the header", lines.size() >= 2 and lines[0].begins_with(FrameLog.INFO + ",") and lines[1].begins_with(FrameLog.INFO + ","), "%s" % [lines.slice(0, 2)])
	_t.eq("one header cell, frametime", lines[2] if lines.size() > 2 else "", "frametime")
	_t.eq("one row a logged frame, in ms, none after the end", Array(lines.slice(3)), ["10.000", "16.700", "60.000", "10.000", "10.000"])
	DirAccess.remove_absolute(file)
	frame_log.free()

	# warmup_s == 0.0: first frame records baseline without emitting a row; second frame emits delta ms.
	var zero_file := OS.get_user_data_dir().path_join("frame-log-zero-%d.csv" % OS.get_process_id())
	var zero_log := FrameLog.new()
	zero_log.path = zero_file
	zero_log.warmup_s = 0.0
	zero_log.seconds = 0.025
	zero_log.frame(1000)
	_t.check("warmup_s == 0.0: first frame records baseline without emitting row",
		zero_log._frames.is_empty() and zero_log._last_usec == 1000 and not zero_log.written)
	zero_log.frame(17000)
	_t.check("warmup_s == 0.0: second frame emits 16.0 ms",
		zero_log._frames.size() == 1 and absf(zero_log._frames[0] - 16.0) < 0.001 and not zero_log.written)
	zero_log.frame(27000)
	var zero_lines := FileAccess.get_file_as_string(zero_file).split("\n", false) if FileAccess.file_exists(zero_file) else PackedStringArray()
	_t.eq("warmup_s == 0.0: writes 16.000 and 10.000 rows", Array(zero_lines.slice(3)), ["16.000", "10.000"])
	DirAccess.remove_absolute(zero_file)
	zero_log.free()

	# Child runs for CLI flags: FrameLog.wanted(), empty --frame-log= guard, clamping, and disconnect.
	var base := OS.get_user_data_dir().path_join("frame-log-children-%d" % OS.get_process_id())
	var empty_home := base.path_join("home-empty")
	ChildRuns.ensure_home_dirs(empty_home)
	var project := ProjectSettings.globalize_path("res://")
	var empty_args: Array = ChildRuns.home_env(empty_home) + [OS.get_executable_path(), "--headless", "--path", project,
		"--script", "res://tests/frame_log_test.gd", "--", "--child-empty", FrameLog.FLAG]
	var empty_out := []
	var empty_code := OS.execute("env", PackedStringArray(empty_args), empty_out, true)
	var empty_log := "".join(empty_out)
	_t.check("empty --frame-log= child passed", empty_code == 0, "code=%s" % empty_code)
	_t.check("empty --frame-log= logs path error", empty_log.contains("frame_log: --frame-log= needs a path"), "missing path error")

	var clamped_csv := base.path_join("clamped.csv")
	var results := ChildRuns.run([
		{"script": "res://tests/frame_log_test.gd", "home": base.path_join("home-clamped"),
			"args": ["--child-clamped", FrameLog.FLAG + clamped_csv, FrameLog.WARMUP_FLAG + "-1", FrameLog.SECONDS_FLAG + "0"]},
	], 30.0)
	var clamped_res: Dictionary = results[0]
	_t.check("clamped --frame-log child ran clean",
		clamped_res["code"] == 0 and not clamped_res["timed_out"] and ChildRuns.summary(clamped_res)["errors"].is_empty(),
		"code=%s errors=%s" % [clamped_res["code"], ChildRuns.summary(clamped_res)["errors"]])
	_t.check("clamped child wrote CSV", FileAccess.file_exists(clamped_csv), clamped_csv)
	ChildRuns.remove_tree(base)
	quit(_t.verdict())


func _run_child_empty() -> void:
	var t := T.new("frame_log_child_empty")
	t.check("wanted() is true even with --frame-log=", FrameLog.wanted())
	var fl := FrameLog.new()
	root.add_child(fl)
	await process_frame
	t.check("empty path sets written = true", fl.written)
	t.check("empty path does not connect frame_post_draw", not RenderingServer.frame_post_draw.is_connected(fl._on_frame_drawn))
	fl.free()
	quit(t.verdict())


func _run_child_clamped() -> void:
	var t := T.new("frame_log_child_clamped")
	t.check("wanted() is true when --frame-log=path is given", FrameLog.wanted())
	var fl := FrameLog.new()
	root.add_child(fl)
	await process_frame
	t.eq("negative --frame-log-warmup clamps to 0.0", fl.warmup_s, 0.0)
	t.near("zero --frame-log-seconds clamps to 0.001", fl.seconds, 0.001)
	t.check("_ready connects RenderingServer.frame_post_draw", RenderingServer.frame_post_draw.is_connected(fl._on_frame_drawn))
	fl.write()
	t.check("write() disconnects RenderingServer.frame_post_draw", not RenderingServer.frame_post_draw.is_connected(fl._on_frame_drawn))
	fl.free()

	var fl2 := FrameLog.new()
	root.add_child(fl2)
	await process_frame
	t.check("second FrameLog connects RenderingServer.frame_post_draw", RenderingServer.frame_post_draw.is_connected(fl2._on_frame_drawn))
	root.remove_child(fl2)
	t.check("_exit_tree() disconnects RenderingServer.frame_post_draw", not RenderingServer.frame_post_draw.is_connected(fl2._on_frame_drawn))
	fl2.free()
	quit(t.verdict())
