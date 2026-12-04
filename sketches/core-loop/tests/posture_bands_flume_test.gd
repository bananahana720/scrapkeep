# smoke: bots timeout=1800s (fifteen park bot runs in child processes, eight at a time, about 135 s each alone)
extends SceneTree

const ChildRuns := preload("res://tests/trees/child_runs.gd")
const PostureSweep := preload("res://tools/posture_sweep.gd")
const T := preload("res://tests/support/t.gd")
const PlatformPin := preload("res://tests/support/platform_pin.gd")

const SEEDS := [0, 1, 2, 3, 4]
const ARMS := ["small", "grown", "camper"]
const CAP := 120.0
const TICKS := 24000
const WALL_S := 1100.0
const EXPECT_SMALL_S := 120.0
const EXPECT_SMALL_S_MAC := 120.0
const EXPECT_GROWN_S := 29.10
const EXPECT_GROWN_S_MAC := 30.10
const EXPECT_GROWN_OPEN_S := 29.10
const EXPECT_GROWN_OPEN_S_MAC := 30.10
const TOLERANCE := 0.10


func _initialize() -> void:
	var t := T.new("posture_bands_flume_test")
	var folder := OS.get_user_data_dir().path_join("posture-bands-flume-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	var jobs := []
	for arm in ARMS:
		var row := PostureSweep.arm_named(arm)
		for run_seed in SEEDS:
			var args := ["--out=" + folder.path_join("%s-%d" % [arm, run_seed]), "--policy=" + String(row["policy"]),
				"--seeds=%d" % run_seed, "--table=park", "--from-stage=2", "--stages=2", "--ticks=%d" % TICKS,
				"--start-mass=%d" % int(row["mass"])]
			jobs.append({"script": "res://tools/bot_run.gd", "args": args})
	var results := ChildRuns.run(jobs, WALL_S, 8)
	var fights := {}
	var opened := []
	var broke := {}
	var pilots := {}
	for i in jobs.size():
		var arm: String = ARMS[i / SEEDS.size()]
		var run_seed: int = SEEDS[i % SEEDS.size()]
		var record := _record(folder.path_join("%s-%d" % [arm, run_seed]))
		var note := _stage_note(record, 2)
		t.check("%s seed %d ran and engaged the stage-2 Warden" % [arm, run_seed], results[i]["code"] == 0
				and not results[i]["timed_out"] and note.get("warden_engaged_s") != null,
			"exit %s, timed out %s, stage 2 note %s" % [results[i]["code"], results[i]["timed_out"], note])
		var engaged = note.get("warden_engaged_s")
		var broken = note.get("warden_broken_s")
		var fight := CAP
		if engaged != null and broken != null:
			fight = minf(CAP, float(broken) - float(engaged))
		if arm == "grown":
			var gate_open = note.get("gate_open_s")
			var from := maxf(float(engaged), float(gate_open)) if engaged != null and gate_open != null else float(engaged if engaged != null else 0.0)
			opened.append(minf(CAP, float(broken) - from) if broken != null and engaged != null else CAP)
		if not fights.has(arm):
			fights[arm] = []
			broke[arm] = 0
			pilots[arm] = []
		fights[arm].append(fight)
		pilots[arm].append(String(record.get("class", "?")))
		if broken != null:
			broke[arm] += 1
	var small := PostureSweep.median(fights.get("small", [CAP]))
	var grown := PostureSweep.median(fights.get("grown", [CAP]))
	var grown_open := PostureSweep.median(opened if not opened.is_empty() else [CAP])
	print("[report] medians small %.1f s, grown %.1f s, ratio %.2f; small %s, grown %s, camper %s; pilots %s" % [small, grown,
		small / grown if grown > 0.0 else 0.0, fights.get("small", []), fights.get("grown", []), fights.get("camper", []),
		pilots.get("small", [])])
	print("[report] small broke it in %d of %d runs, grown in %d; grown after the clamp %s" % [broke.get("small", 0), SEEDS.size(),
		broke.get("grown", 0), opened])
	t.check("grown breaks it 15 to 35 s after the clamp opens", grown_open >= 15.0 and grown_open <= 35.0, "grown post-clamp median %.1f s" % grown_open)
	t.check("small takes at least grown's time", grown > 0.0 and small >= grown, "small %.1f s, grown %.1f s" % [small, grown])
	t.eq("the camper never breaks it", broke.get("camper", -1), 0)
	t.check("small median within 10 percent of the pin", absf(small - PlatformPin.pick(EXPECT_SMALL_S, EXPECT_SMALL_S_MAC)) <= TOLERANCE * PlatformPin.pick(EXPECT_SMALL_S, EXPECT_SMALL_S_MAC),
		"small %.1f s, pin %.1f s" % [small, PlatformPin.pick(EXPECT_SMALL_S, EXPECT_SMALL_S_MAC)])
	t.check("grown median within 10 percent of the pin", absf(grown - PlatformPin.pick(EXPECT_GROWN_S, EXPECT_GROWN_S_MAC)) <= TOLERANCE * PlatformPin.pick(EXPECT_GROWN_S, EXPECT_GROWN_S_MAC),
		"grown %.1f s, pin %.1f s" % [grown, PlatformPin.pick(EXPECT_GROWN_S, EXPECT_GROWN_S_MAC)])
	t.check("grown post-clamp median within 10 percent of the pin", absf(grown_open - PlatformPin.pick(EXPECT_GROWN_OPEN_S, EXPECT_GROWN_OPEN_S_MAC)) <= TOLERANCE * PlatformPin.pick(EXPECT_GROWN_OPEN_S, EXPECT_GROWN_OPEN_S_MAC),
		"grown post-clamp %.1f s, pin %.1f s" % [grown_open, PlatformPin.pick(EXPECT_GROWN_OPEN_S, EXPECT_GROWN_OPEN_S_MAC)])
	if t.failures == 0:
		PostureSweep._remove_tree(folder)
	quit(t.verdict())


func _record(out: String) -> Dictionary:
	var path := out.path_join("bots.ndjson")
	var lines := FileAccess.get_file_as_string(path).split("\n", false) if FileAccess.file_exists(path) else PackedStringArray()
	var record = JSON.parse_string(lines[0]) if not lines.is_empty() else null
	return record if record is Dictionary else {}


func _stage_note(record: Dictionary, stage: int) -> Dictionary:
	var found := {}
	for note in record.get("stages", []):
		if int(note.get("stage", 0)) == stage:
			found = note
	return found
