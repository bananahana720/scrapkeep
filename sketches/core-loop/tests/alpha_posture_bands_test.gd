# smoke: bots timeout=1200s (four bot runs in child processes at once, 30000 ticks each; a loaded machine slows them: 128 s alone, over 180 s beside a gate on 2026-10-08, one child 366.9 s wall and the parent killed at the 360 s solo ceiling on 2026-10-15; moved to the bot tier with run_tier_test, RT-CAP)
extends SceneTree

const ChildRuns := preload("res://tests/trees/child_runs.gd")
const T := preload("res://tests/support/t.gd")
const AlphaDefs := preload("res://src/core/alpha_defs.gd")

const PILOTS := {"runner_gunner": 1, "demolitions_caster": 2}
const ALPHA_TICKS := 30000
const SPILLWAY_SKIPPER_S := Vector2(45.0, 90.0)
const REACH_SKIPPER_S := Vector2(35.0, 80.0)
const REACH_COMPLETIONIST_FACTOR := 1.25


func _initialize() -> void:
	var t := T.new("alpha_posture_bands_test")
	var folder := OS.get_user_data_dir().path_join("alpha-posture-bands-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	var jobs := []
	for policy in ["skipper", "completionist"]:
		for pilot in PILOTS:
			jobs.append({"script": "res://tools/bot_run.gd", "args": ["--out=" + folder.path_join("alpha-%s-%s" % [policy, pilot]),
				"--policy=" + policy, "--seeds=%d" % PILOTS[pilot], "--pilot=" + pilot, "--ticks=%d" % ALPHA_TICKS,
				"--table=alpha"]})
	var results := ChildRuns.run(jobs, 900.0)
	_alpha(t, folder, results)
	if t.failures == 0:
		_remove_tree(folder)
	quit(t.verdict())


func _record(folder: String, policy: String, pilot: String) -> Dictionary:
	var path := folder.path_join("alpha-%s-%s" % [policy, pilot]).path_join("bots.ndjson")
	var line := FileAccess.get_file_as_string(path).split("\n", false)
	var record = JSON.parse_string(line[0]) if not line.is_empty() else null
	return record if record is Dictionary else {}


func _fights(folder: String, policy: String, stage: int) -> Array:
	var out := []
	for pilot in PILOTS:
		var fight := -1.0
		for note in _record(folder, policy, pilot).get("stages", []):
			if int(note.get("stage", 0)) == stage and note.get("warden_broken_s") != null:
				fight = float(note["warden_broken_s"]) - float(note.get("warden_fight_s", 0.0))
		out.append(fight)
	return out


static func _median(values: Array) -> float:
	var sorted := values.duplicate()
	sorted.sort()
	return float(sorted[sorted.size() / 2]) if not sorted.is_empty() else -1.0


func _alpha(t, folder: String, results: Array) -> void:
	for i in range(results.size()):
		t.check("alpha bot run %d ran" % i, results[i]["code"] == 0 and not results[i]["timed_out"],
			"exit %s, timed out %s" % [results[i]["code"], results[i]["timed_out"]])
	for policy in ["skipper", "completionist"]:
		for pilot in PILOTS:
			t.eq("%s %s plays %s" % [policy, pilot, pilot], _record(folder, policy, pilot).get("class", ""), pilot)
	var spillway := _fights(folder, "skipper", 1)
	var reach := _fights(folder, "skipper", 2)
	var reach_full := _fights(folder, "completionist", 2)
	t.check("every alpha fight broke its Warden", not spillway.has(-1.0) and not reach.has(-1.0) and not reach_full.has(-1.0),
		"spillway %s, reach %s, reach completionist %s" % [spillway, reach, reach_full])
	var posture_rows := AlphaDefs.DEFS.all(func(row): return not row.has("warden_fight"))
	t.check("both alpha Wardens are posture rows", posture_rows, "alpha rows")
	var spillway_median := _median(spillway)
	var reach_median := _median(reach)
	var full_median := _median(reach_full)
	t.check("Spillway skipper breaks it in %d to %d s" % [SPILLWAY_SKIPPER_S.x, SPILLWAY_SKIPPER_S.y],
		spillway_median >= SPILLWAY_SKIPPER_S.x and spillway_median <= SPILLWAY_SKIPPER_S.y, "median %.1f s of %s" % [spillway_median, spillway])
	t.check("Reach skipper breaks it in %d to %d s" % [REACH_SKIPPER_S.x, REACH_SKIPPER_S.y],
		reach_median >= REACH_SKIPPER_S.x and reach_median <= REACH_SKIPPER_S.y, "median %.1f s of %s" % [reach_median, reach])
	t.check("Reach completionist is no slower than %.2f times the skipper" % REACH_COMPLETIONIST_FACTOR,
		reach_median > 0.0 and full_median > 0.0 and full_median <= REACH_COMPLETIONIST_FACTOR * reach_median,
		"completionist median %.1f s of %s, skipper %.1f s" % [full_median, reach_full, reach_median])


static func _remove_tree(path: String) -> void:
	for sub in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(sub))
	for file in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)
