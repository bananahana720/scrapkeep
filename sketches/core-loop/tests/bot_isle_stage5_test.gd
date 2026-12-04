# smoke: bots timeout=1200s (one bot child: Tarn completionist through stage 5, about 9 to 14 min wall)
extends SceneTree

const ChildRuns := preload("res://tests/trees/child_runs.gd")
const T := preload("res://tests/support/t.gd")
const STAGE := 5
const SEED := 36003


func _initialize() -> void:
	var t := T.new("bot_isle_stage5_test")
	var folder := OS.get_user_data_dir().path_join("bot-isle-stage5-%d" % OS.get_process_id())
	var args := ["--out=" + folder, "--policy=completionist", "--seeds=%d" % SEED, "--pilot=tarn", "--late-offer=take", "--stages=%d" % STAGE]
	var result: Dictionary = ChildRuns.run([{"script": "res://tools/bot_run.gd", "home": folder, "args": args}], 1080.0)[0]
	t.check("the run ran", result["code"] == 0 and not result["timed_out"], "exit %s, timed out %s" % [result["code"], result["timed_out"]])
	var lines := FileAccess.get_file_as_string(folder.path_join("bots.ndjson")).split("\n", false)
	var row = JSON.parse_string(lines[0]) if lines.size() == 1 else null
	var note := {}
	if row is Dictionary:
		for stage_note in row.get("stages", []):
			if int(stage_note.get("stage", 0)) == STAGE:
				note = stage_note
	var broken = note.get("warden_broken_s")
	print("stage %d: outcome %s, engaged at %s, broken at %s, stuck detours %s, stall state %s" % [STAGE,
		row.get("outcome") if row is Dictionary else null, note.get("warden_engaged_s"), broken, note.get("stuck_detours"), note.get("stall_state")])
	t.check("the stage-%d Warden breaks" % STAGE, broken != null, "broken at %s; evidence %s" % [broken, folder])
	t.check("the run clears stage %d" % STAGE, row is Dictionary and row.get("outcome") == "stages_done",
		"outcome %s" % [row.get("outcome") if row is Dictionary else null])
	if t.failures == 0:
		_remove(folder)
	quit(t.verdict())


func _remove(path: String) -> void:
	for file in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	for sub in DirAccess.get_directories_at(path):
		_remove(path.path_join(sub))
	DirAccess.remove_absolute(path)
