# smoke: bots timeout=1800s (48 bot runs on stage 3, small and grown, in child processes, as many at once as memory and cores allow, each cut at RUN_CAP_S)
extends "res://tools/bot_run.gd"

const ChildRuns := preload("res://tests/trees/child_runs.gd")
const T := preload("res://tests/support/t.gd")
const PlatformPin := preload("res://tests/support/platform_pin.gd")

const PILOTS := ["pylon_engineer", "runner_gunner", "demolitions_caster"]
const SEED_COUNT := 24
const CAMPER_SEEDS := 8
const ARM_ROWS := {"small": {"policy": "skipper", "mass": 0}, "grown": {"policy": "skipper", "mass": 540},
	"camper": {"policy": "camper", "mass": 0}}
const STAGE := 3
const GROWN_BAND_S := Vector2(25.0, 45.0)
const FIRST_STAGGER_BAND_S := Vector2(40.32, 60.32)
const FIRST_STAGGER_BAND_S_MAC := Vector2(38.45, 58.45)
const SMALL_FACTOR := 2.0
const HOIST_TOP := 29.0
const RUN_CAP_S := 300.0
const TURN_S := 30.0
const LOW_DWELL_M := 0.01
const DRIVER_PATH := "res://src/combat/warden_swarm.gd"
const EXPECT_SMALL_S := 68.27
const EXPECT_GROWN_S := 30.33
const TOLERANCE := 0.10
const CHILD_MEMORY_B := 1024 * 1024 * 1024
const CHILDREN_PER_CORE := 2

var _child := false
var _hoisted = null
var _hoist_top := 0.0
var _swarm_driver = null
var _was_staggered := false
var _staggers := []
var _first_stagger_s := -1.0


func _initialize() -> void:
	if _parse(OS.get_cmdline_user_args()).get("swarm-hoist", "") == "1":
		_child = true
		super._initialize()
		return
	var t := T.new(_suite())
	var folder := OS.get_user_data_dir().path_join("posture-bands-swarm-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	var sweep := _sweep(t, folder)
	_judge(t, sweep)
	if t.failures == 0:
		_remove_tree(folder)
	quit(t.verdict())


func _arm_seeds() -> Dictionary:
	return {"small": SEED_COUNT, "grown": SEED_COUNT}


func _suite() -> String:
	return "posture_bands_swarm_test"


func _sweep(t, folder: String) -> Dictionary:
	var arms := _arm_seeds()
	var jobs := []
	var names := []
	for arm in arms:
		for run_seed in int(arms[arm]):
			var out := folder.path_join("%s-%d" % [arm, run_seed])
			var args := ["--swarm-hoist=1", "--out=" + out, "--policy=" + String(ARM_ROWS[arm]["policy"]), "--seeds=%d" % run_seed,
				"--pilot=" + String(PILOTS[run_seed % PILOTS.size()]), "--table=alpha", "--from-stage=%d" % STAGE, "--until=%d" % STAGE,
				"--ticks=%d" % roundi((RUN_CAP_S + TURN_S) * Engine.physics_ticks_per_second)]
			if int(ARM_ROWS[arm]["mass"]) > 0:
				args.append("--start-mass=%d" % int(ARM_ROWS[arm]["mass"]))
			jobs.append({"script": "res://tests/posture_bands_swarm_test.gd", "args": args})
			names.append([arm, run_seed, out])
	t.check("the sweep has runs", not jobs.is_empty(), "%d jobs" % jobs.size())
	var parallel := _parallel(jobs.size())
	print("swarm sweep: %d children, %d at once" % [jobs.size(), parallel])
	var results := ChildRuns.run(jobs, 900.0, parallel)
	var sweep := {"fights": {}, "low_staggers": {}, "latch_finishes": {}, "first_staggers": {}}
	for key in sweep:
		for arm in arms:
			sweep[key][arm] = []
	var unrecorded := []
	for i in results.size():
		var arm: String = names[i][0]
		var run_seed: int = names[i][1]
		var out: String = names[i][2]
		t.check("%s seed %d ran" % [arm, run_seed], results[i]["code"] == 0 and not results[i]["timed_out"],
			"exit %s, timed out %s" % [results[i]["code"], results[i]["timed_out"]])
		var record := _record(out)
		t.check("%s seed %d wrote a record" % [arm, run_seed], not record.is_empty(),
			"child killed / no record, exit %s, timed out %s" % [results[i]["code"], results[i]["timed_out"]])
		if record.is_empty():
			unrecorded.append("%s %d (exit %s)" % [arm, run_seed, results[i]["code"]])
		var pilot: String = PILOTS[run_seed % PILOTS.size()]
		t.eq("%s seed %d plays %s" % [arm, run_seed, pilot], record.get("class", ""), pilot)
		var hoist = JSON.parse_string(FileAccess.get_file_as_string(out.path_join("hoist.json"))) if FileAccess.file_exists(out.path_join("hoist.json")) else null
		var top: float = float(hoist.get("top", 0.0)) if hoist is Dictionary else 0.0
		t.check("%s seed %d fought the live hoist" % [arm, run_seed], hoist is Dictionary and hoist.get("driver", "") == DRIVER_PATH
				and top >= HOIST_TOP, "hoist %s" % [hoist])
		if not record.is_empty():
			sweep["fights"][arm].append(_fight(record))
			sweep["first_staggers"][arm].append(_first_stagger(record, hoist))
		var heights: Array = hoist.get("staggers", []) if hoist is Dictionary else []
		sweep["low_staggers"][arm].append(heights.filter(func(h): return float(h) < LOW_DWELL_M).size())
		sweep["latch_finishes"][arm].append(_latch_chunks(record))
		var note := _stage_note(record)
		print("swarm latch arm %s seed %d: latches %d, ride %.1f s, shots from the line %d, hauls %d, chunks from a haul %d, drop hauls %d, drop chunks %d, drop break %s, fight %.2f s" % [
			arm, run_seed, int(note.get("latch_bites", 0)), float(note.get("latch_ride_s", 0.0)), int(note.get("latch_shots", 0)),
			int(note.get("latch_hauls", 0)), int(note.get("latch_chunks", 0)), int(note.get("drop_hauls", 0)), int(note.get("drop_chunks", 0)),
			note.get("drop_break", false) == true, _fight(record)])
	print("swarm runs with no record (left out of the medians): %s" % [unrecorded])
	t.eq("each arm ran its seeds", arms.keys().map(func(arm): return sweep["fights"][arm].size()), arms.values())
	return sweep


func _judge(t, sweep: Dictionary) -> void:
	var fights: Dictionary = sweep["fights"]
	var low_staggers: Dictionary = sweep["low_staggers"]
	var latch_finishes: Dictionary = sweep["latch_finishes"]
	var grown: float = _median(fights["grown"])
	var small: float = _median(fights["small"])
	var grown_low: int = low_staggers["grown"].filter(func(n): return n > 0).size()
	print("swarm band stage %d: small %.2f s of %s, grown %.2f s of %s" % [STAGE, small, fights["small"], grown, fights["grown"]])
	print("swarm low-dwell staggers per seed: small %s, grown %s" % [low_staggers["small"], low_staggers["grown"]])
	var first_small: float = _median(sweep["first_staggers"]["small"])
	print("swarm first stagger: small %.2f s of %s, grown %s" % [first_small, sweep["first_staggers"]["small"], sweep["first_staggers"]["grown"]])
	t.check("half the grown seeds stagger the hive in a low dwell", grown_low * 2 >= SEED_COUNT,
		"%d of %d grown seeds, per seed %s" % [grown_low, SEED_COUNT, low_staggers["grown"]])
	print("swarm finishes from a latch per seed: small %s, grown %s" % [latch_finishes["small"], latch_finishes["grown"]])
	var grown_latched: int = latch_finishes["grown"].filter(func(n): return n > 0).size()
	t.check("one finish from a latch", grown_latched >= 1,
		"%d of %d grown seeds took a chunk with a haul from a latch, per seed %s" % [grown_latched, SEED_COUNT, latch_finishes["grown"]])
	t.check("grown breaks the hive in 25 to 45 s", grown >= GROWN_BAND_S.x and grown <= GROWN_BAND_S.y, "grown median %.2f s" % grown)
	t.check("small takes at least twice grown's time", grown > 0.0 and small >= SMALL_FACTOR * grown, "small %.2f s, grown %.2f s" % [small, grown])
	var first_band: Vector2 = PlatformPin.pick(FIRST_STAGGER_BAND_S, FIRST_STAGGER_BAND_S_MAC)
	t.check("an ordinary pilot first staggers the hive within 10 s of the measured %.2f s" % (first_band.x + 10.0), first_small >= first_band.x
		and first_small <= first_band.y, "small first-stagger median %.2f s" % first_small)
	t.check("small and grown medians are measured under the run cap", small < RUN_CAP_S and grown < RUN_CAP_S,
		"small %.2f s, grown %.2f s, cap %.0f s" % [small, grown, RUN_CAP_S])
	t.check("small median within 10 percent of the pin", EXPECT_SMALL_S > 0.0 and absf(small - EXPECT_SMALL_S) <= TOLERANCE * EXPECT_SMALL_S,
		"small %.2f s, pin %.2f s" % [small, EXPECT_SMALL_S])
	t.check("grown median within 10 percent of the pin", EXPECT_GROWN_S > 0.0 and absf(grown - EXPECT_GROWN_S) <= TOLERANCE * EXPECT_GROWN_S,
		"grown %.2f s, pin %.2f s" % [grown, EXPECT_GROWN_S])


func _physics_process(delta: float) -> bool:
	if not _child:
		return false
	_hoist_live()
	return super._physics_process(delta)


func _hoist_live() -> void:
	if _game == null or _game.flow == null or _game.run.stage != STAGE:
		return
	var warden = _game.flow.get("warden")
	if not is_instance_valid(warden) or warden.get("family") != "swarm":
		return
	if warden != _hoisted:
		if not ResourceLoader.exists(DRIVER_PATH):
			return
		warden.set_harpoon_anchor(true)
		_swarm_driver = load(DRIVER_PATH).new()
		warden.set_mount_driver(_swarm_driver)
		_hoisted = warden
		_was_staggered = false
		_write_hoist()
	var staggered: bool = warden.staggered()
	if staggered and not _was_staggered:
		_staggers.append(float(_swarm_driver.height))
		if _first_stagger_s < 0.0:
			_first_stagger_s = float(_game.run.stage_time)
		_write_hoist()
	_was_staggered = staggered
	var top: float = warden.global_position.y - warden.home.y
	if top > _hoist_top + 1.0:
		_hoist_top = top
		_write_hoist()


func _write_hoist() -> void:
	var file := FileAccess.open(_out.path_join("hoist.json"), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"driver": DRIVER_PATH, "top": _hoist_top, "staggers": _staggers,
			"first_stagger_s": _first_stagger_s}))


func _record(out: String) -> Dictionary:
	var path := out.path_join("bots.ndjson")
	if not FileAccess.file_exists(path):
		return {}
	var lines := FileAccess.get_file_as_string(path).split("\n", false)
	var record = JSON.parse_string(lines[0]) if not lines.is_empty() else null
	return record if record is Dictionary else {}


func _latch_chunks(record: Dictionary) -> int:
	return int(_stage_note(record).get("latch_chunks", 0))


func _stage_note(record: Dictionary) -> Dictionary:
	for note in record.get("stages", []):
		if int(note.get("stage", 0)) == STAGE:
			return note
	return {}


func _fight(record: Dictionary) -> float:
	for note in record.get("stages", []):
		if int(note.get("stage", 0)) == STAGE and note.get("warden_broken_s") != null:
			return minf(RUN_CAP_S, float(note["warden_broken_s"]) - _fight_start(note))
	return RUN_CAP_S


func _first_stagger(record: Dictionary, hoist) -> float:
	var at: float = float(hoist.get("first_stagger_s", -1.0)) if hoist is Dictionary else -1.0
	if at < 0.0:
		return RUN_CAP_S
	return minf(RUN_CAP_S, at - _fight_start(_stage_note(record)))


func _fight_start(note: Dictionary) -> float:
	var start = note.get("warden_fight_s")
	if start == null:
		start = BotDriver.fight_start_of(note)
	return float(start if start != null else 0.0)


static func _parallel(jobs: int) -> int:
	var available := int(OS.get_memory_info().get("available", -1))
	var by_memory := jobs if available <= 0 else maxi(1, available / CHILD_MEMORY_B)
	return clampi(mini(by_memory, OS.get_processor_count() * CHILDREN_PER_CORE), 1, jobs)


static func _median(values: Array) -> float:
	var sorted := values.duplicate()
	sorted.sort()
	return float(sorted[sorted.size() / 2]) if not sorted.is_empty() else -1.0


static func _remove_tree(path: String) -> void:
	for sub in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(sub))
	for file in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)
