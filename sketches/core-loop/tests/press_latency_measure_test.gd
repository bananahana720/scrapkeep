extends SceneTree

# PLANT --plant=wrong -> [the time is the frame's stamp minus the press]
const Capture := preload("res://tools/press_latency_capture.gd")
const T := preload("res://tests/support/t.gd")

# UA-08 (principle P5): the timing and first-change arithmetic behind tools/press_latency_capture.gd, on
# synthetic frame lists and tiny images, no GPU. `--plant=wrong` feeds the press time after the frame that
# answered it, a wrong input the checks must catch (the run then exits 1).

var _t := T.new("press_latency_measure_test")


func _frame(t: int, px: int, cues := 0) -> Dictionary:
	return {"t": t, "px": px, "cues": cues}


func _initialize() -> void:
	var wrong := OS.get_cmdline_user_args().has("--plant=wrong")
	var t0 := 10_000_000
	if wrong:
		t0 = 10_000_000 + 90_000
	# A press at t0: two still frames, then a frame 33 ms later with 400 changed pixels.
	var frames := [_frame(10_016_000, 0), _frame(10_024_000, 3), _frame(10_033_000, 400), _frame(10_050_000, 900)]
	var hit := Capture.first_change(t0, frames, Capture.MIN_PX)
	_t.check("the change is found", hit["answered"], str(hit))
	_t.eq("it is the third frame", hit["frame"], 2)
	_t.eq("the time is the frame's stamp minus the press", hit["us"], 33_000)
	_t.eq("a screen change answers by screen", hit["by"], "screen")

	var sound := Capture.first_change(t0, [_frame(10_016_000, 0), _frame(10_030_000, 2, 1), _frame(10_050_000, 500)], Capture.MIN_PX)
	_t.eq("a cue with a still screen answers by sound", sound["by"], "sound")
	_t.eq("and at the cue's frame, not the later screen change", sound["us"], 30_000)
	var both := Capture.first_change(t0, [_frame(10_020_000, 90, 1)], Capture.MIN_PX)
	_t.eq("both in one frame is both", both["by"], "both")

	var none := Capture.first_change(t0, [_frame(10_016_000, 0), _frame(10_032_000, Capture.MIN_PX - 1), _frame(10_048_000, 0)], Capture.MIN_PX)
	_t.check("frames under the pixel line do not answer", not none["answered"] and none["us"] == -1, str(none))
	_t.check("no frames at all do not answer", not Capture.first_change(t0, [], Capture.MIN_PX)["answered"])
	var early := Capture.first_change(t0, [_frame(9_990_000, 800), _frame(10_040_000, 0)], Capture.MIN_PX)
	_t.check("a change stamped before the press is not its answer", not early["answered"], str(early))

	_t.eq("a control with one changed frame counts one", Capture.false_changes([_frame(1, 0), _frame(2, 500), _frame(3, 1)], Capture.MIN_PX), 1)
	_t.eq("a control with a cue counts it", Capture.false_changes([_frame(1, 0, 1)], Capture.MIN_PX), 1)
	_t.eq("a still control counts none", Capture.false_changes([_frame(1, 0), _frame(2, 4)], Capture.MIN_PX), 0)

	var answered := func(us: int) -> Dictionary:
		return {"answered": true, "us": us, "by": "screen"}
	var fast := Capture.summarize([answered.call(20_000), answered.call(30_000), answered.call(25_000), answered.call(99_000), answered.call(22_000)], [0, 0, 0, 0, 0], 100.0)
	_t.near("the median of five is the middle one", fast["median_ms"], 25.0)
	_t.near("the worst is the largest", fast["worst_ms"], 99.0)
	_t.check("a worst under the line passes", fast["pass"], str(fast))
	var slow := Capture.summarize([answered.call(20_000), answered.call(150_000), answered.call(25_000)], [0, 0, 0], 100.0)
	_t.check("one press at 150 ms fails the case", not slow["pass"] and slow["worst_ms"] == 150.0, str(slow))
	var edge := Capture.summarize([answered.call(100_000)], [0], 100.0)
	_t.check("exactly the line passes", edge["pass"], str(edge))
	var miss := Capture.summarize([answered.call(20_000), {"answered": false, "us": -1, "by": "none"}], [0, 0], 100.0)
	_t.check("an unanswered press fails the case and is counted", not miss["pass"] and miss["unanswered"] == 1, str(miss))
	var noisy := Capture.summarize([answered.call(20_000)], [0, 2], 100.0)
	_t.check("a false change in a control fails the case", not noisy["pass"] and noisy["false_changes"] == 2, str(noisy))
	_t.check("no presses is not a pass", not Capture.summarize([], [], 100.0)["pass"])

	# The window is timed: a fast machine (5 ms frames) still reads to 125 ms, and a frame count never ends it early.
	_t.check("a fast machine's 13th frame at 65 ms is still read", Capture.window_open(65_000, 13, Capture.WINDOW_US, 0))
	_t.check("the window closes at its time", not Capture.window_open(Capture.WINDOW_US, 25, Capture.WINDOW_US, 0))
	_t.check("a plant's hold extends it", Capture.window_open(Capture.WINDOW_US + 10_000, 30, Capture.WINDOW_US, Capture.PLANT_HOLD_US))
	_t.check("the runaway guard ends it", not Capture.window_open(1_000, Capture.MAX_WINDOW_FRAMES, Capture.WINDOW_US, 0))
	var fast_frames: Array = []
	for i in 24:
		fast_frames.append(_frame(t0 + 5_000 * (i + 1), 400 if i == 15 else 0))
	var late := Capture.first_change(t0, fast_frames, Capture.MIN_PX)
	_t.check("an answer at 80 ms on 5 ms frames is found", late["answered"] and late["us"] == 80_000, str(late))

	# Only a "now" row is a sound that started: skips, beat-timed plans and duck rows are not an answer.
	var rows := [["jump", "hop", "skip", -1, 1.0], ["landed", "drop", "beat", 9000, 1.0], ["k", "hop", "duck", 1, 1, -6.0],
		["boss", "track", "bar", 9000, 1.0], ["jump", "hop", "now", 100, 1.0, -3.0]]
	var started := Capture.sounds_started(rows)
	_t.eq("one row of five started a sound", started.size(), 1)
	_t.eq("and it is the now row", str(started[0][1]), "hop")
	_t.eq("skips and plans alone start nothing", Capture.sounds_started(rows.slice(0, 4)).size(), 0)

	_t.eq("every case name is known", Capture.unknown_cases(["roll", "pilots_back", "title_to_pilots", "pilot_confirm"]).size(), 0)
	_t.eq("a misspelt case is caught", Capture.unknown_cases(["pilot_back", "roll"]), ["pilot_back"])

	_t.check("a user folder under artifacts/local is scratch", Capture.scratch_user_dir("/r/artifacts/local/ua08/home/Library/x", "/r"))
	_t.check("the real saves folder is not", not Capture.scratch_user_dir("/Users/someone/Library/Application Support/Godot/app_userdata/core-loop", "/r"))
	_t.check("a sibling folder named like it is not", not Capture.scratch_user_dir("/r/artifacts/local-other/x", "/r"))
	_check_symlink_guard()

	var a := Image.create(64, 36, false, Image.FORMAT_RGB8)
	a.fill(Color8(50, 50, 50))
	var b := a.duplicate() as Image
	_t.eq("identical pictures differ in no pixel", Capture.differing_pixels(a, b, Capture.DIFFER), 0)
	b.fill_rect(Rect2i(10, 10, 5, 4), Color8(200, 50, 50))
	_t.eq("a 5 by 4 patch is 20 pixels", Capture.differing_pixels(a, b, Capture.DIFFER), 20)
	var faint := a.duplicate() as Image
	faint.fill_rect(Rect2i(0, 0, 64, 36), Color8(53, 50, 50))
	_t.eq("a 3-level drift is under the threshold", Capture.differing_pixels(a, faint, Capture.DIFFER), 0)

	_t.check("cards_settled accepts settled opennesses", Capture.cards_settled([0.0, 1.0, 0.0005, 0.9995]))
	_t.check("cards_settled rejects mid-tween openness", not Capture.cards_settled([0.0, 0.42, 1.0]))
	_t.check("ball_settled requires grounded and low linear/angular speed", Capture.ball_settled(true, 0.01, 0.02))
	_t.check("ball_settled rejects airborne ball", not Capture.ball_settled(false, 0.0, 0.0))
	_t.check("ball_settled rejects moving or spinning ball",
		not Capture.ball_settled(true, 0.2, 0.0) and not Capture.ball_settled(true, 0.0, 0.2))
	quit(_t.verdict())


func _check_symlink_guard() -> void:
	var base := OS.get_user_data_dir().path_join("press-latency-link-%d" % OS.get_process_id())
	var fake_repo := base.path_join("repo")
	var scratch_dir := fake_repo.path_join("artifacts/local")
	var outside := base.path_join("outside")
	DirAccess.make_dir_recursive_absolute(scratch_dir)
	DirAccess.make_dir_recursive_absolute(outside)
	var real_sub := scratch_dir.path_join("real_home")
	DirAccess.make_dir_recursive_absolute(real_sub)
	_t.check("real subdir under artifacts/local is accepted", Capture.scratch_user_dir(real_sub.path_join("saves"), fake_repo))
	var link := scratch_dir.path_join("escape_link")
	var ln_out := []
	var ln_rc := OS.execute("ln", ["-s", outside, link], ln_out, true)
	if ln_rc == 0:
		_t.check("symlink inside artifacts/local pointing outside is rejected",
			not Capture.scratch_user_dir(link.path_join("home"), fake_repo), link)
		DirAccess.remove_absolute(link)
	else:
		_t.skip("symlink scratch guard check", "ln -s returned %d" % ln_rc)
	_rm_tree(base, OS.get_user_data_dir())


func _rm_tree(path: String, guard_root: String) -> void:
	if path == "" or not path.begins_with(guard_root) or path.contains("..") or not DirAccess.dir_exists_absolute(path):
		return
	for sub in DirAccess.get_directories_at(path):
		_rm_tree(path.path_join(sub), guard_root)
	for file in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)
