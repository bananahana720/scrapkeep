# smoke: solo timeout=600s (twenty-one stage-5 bot runs in child processes, scaled to processor count)
extends SceneTree

const ChildRuns := preload("res://tests/trees/child_runs.gd")
const BotOptions := preload("res://tools/bot_options.gd")
const BotDriver := preload("res://tools/bot_driver.gd")
const PostureSweep := preload("res://tools/posture_sweep.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const Game := preload("res://src/game.gd")
const T := preload("res://tests/support/t.gd")
const PlatformPin := preload("res://tests/support/platform_pin.gd")

# Stage 5's suspended hand, using the alpha table and the live driver. Each arm starts in a fresh
# process. Time runs from the later of the turn and first contact until the break, capped at CAP_S.
# Pin a platform's medians only after three matching sweeps. The design bands apply separately.
const SEEDS := [0, 1, 2, 3, 4, 5, 6, 7, 8]
const CAMPER_SEEDS := [0, 1, 2]
const PILOTS := {0: "pylon_engineer", 1: "runner_gunner", 2: "demolitions_caster"}
const ARMS := {"small": {"policy": "skipper", "mass": 0}, "grown": {"policy": "skipper", "mass": 540},
	"camper": {"policy": "camper", "mass": 0}}
const STAGE := 5
const CAP_S := 150.0
const DRIVER_PATH := "res://src/combat/warden_mind.gd"
const EXPECT_SMALL_S := 90.2
const EXPECT_SMALL_S_MAC := 87.9
const EXPECT_GROWN_S := 34.9
const EXPECT_GROWN_S_MAC := 36.2
const TOLERANCE := 0.10

var _settings := {}
var _bot_options
# Child state.
var _game
var _driver
var _run_seed := 0
var _arm := ""
var _struck_s := -1.0
var _tilts := 0
var _attached := false
var _entered := false
var _done := false
var _mounting := ""


func _initialize() -> void:
	_settings = PostureSweep._parse(OS.get_cmdline_user_args())
	_bot_options = BotOptions.new(_settings, self)
	if _settings.has("arm"):
		_begin_child()
		return
	_parent()


# ---- Parent ----------------------------------------------------------------------------

func _parent() -> void:
	var t := T.new("posture_bands_mind_test")
	var folder := OS.get_user_data_dir().path_join("posture-bands-mind-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	var jobs := []
	var keys := []
	for arm in ARMS:
		var arm_seeds: Array = CAMPER_SEEDS if arm == "camper" else SEEDS
		for run_seed in arm_seeds:
			var home := folder.path_join("%s-%d" % [arm, run_seed])
			DirAccess.make_dir_recursive_absolute(home)
			var args := ["--arm=" + arm, "--run-seed=%d" % run_seed, "--result=" + home.path_join("result.tsv"), "--home=" + home,
				"--anchor=%s" % OS.get_environment("KF4_BANDS_ANCHOR") if OS.has_environment("KF4_BANDS_ANCHOR") else "--anchor=1",
				"--driver=%s" % OS.get_environment("KF4_BANDS_DRIVER") if OS.has_environment("KF4_BANDS_DRIVER") else "--driver=1"]
			if int(ARMS[arm]["mass"]) > 0:
				args.append("--start-mass=%d" % int(ARMS[arm]["mass"]))
			jobs.append({"script": "res://tests/posture_bands_mind_test.gd", "args": args})
			keys.append([arm, run_seed, home])
	var results := ChildRuns.run(jobs, 540.0, maxi(8, mini(21, OS.get_processor_count() - 4)))
	var fights := {}
	var broke := {}
	var tilted := {}
	var mountings := {}
	var ran := 0
	for i in keys.size():
		var arm: String = keys[i][0]
		var path: String = String(keys[i][2]).path_join("result.tsv")
		var line := FileAccess.get_file_as_string(path).strip_edges() if FileAccess.file_exists(path) else ""
		var cols := line.split("\t")
		if not fights.has(arm):
			fights[arm] = []
			broke[arm] = 0
			tilted[arm] = 0
		if cols.size() < 6 or results[i]["timed_out"]:
			print("  %s seed %d: no result (exit %s, timed out %s)" % [arm, keys[i][1], results[i]["code"], results[i]["timed_out"]])
			fights[arm].append(CAP_S)
			continue
		ran += 1
		print("  %s seed %d: %s" % [arm, keys[i][1], line.replace("\t", " ")])
		fights[arm].append(float(cols[3]))
		if cols[2] == "true":
			broke[arm] += 1
		if int(cols[4]) > 0:
			tilted[arm] += 1
		mountings[cols[5]] = true
	t.check("every run reported", ran == keys.size(), "%d of %d runs wrote a result" % [ran, keys.size()])
	t.check("every run fought the under_island hand with its driver", mountings.keys() == ["under_island"],
		"mountings %s" % [mountings.keys()])
	t.check("the tilt was live in every skipper run", tilted.get("small", 0) == SEEDS.size() and tilted.get("grown", 0) == SEEDS.size(),
		"runs that saw a tilt: small %d, grown %d of %d" % [tilted.get("small", 0), tilted.get("grown", 0), SEEDS.size()])
	var small := PostureSweep.median(fights.get("small", []))
	var grown := PostureSweep.median(fights.get("grown", []))
	print("  medians: small %.1f s, grown %.1f s, camper %.1f s; fights %s" % [small, grown,
		PostureSweep.median(fights.get("camper", [])), fights])
	t.check("grown breaks it in 25 to 45 s (median)", grown >= 25.0 and grown <= 45.0, "grown median %.1f s" % grown)
	t.check("small takes at least twice grown's time (median)", grown > 0.0 and small >= 2.0 * grown,
		"small %.1f s, grown %.1f s, ratio %.2f" % [small, grown, small / grown if grown > 0.0 else 0.0])
	t.eq("the camper never breaks it", broke.get("camper", -1), 0)
	var expect_small: float = PlatformPin.pick(EXPECT_SMALL_S, EXPECT_SMALL_S_MAC)
	var expect_grown: float = PlatformPin.pick(EXPECT_GROWN_S, EXPECT_GROWN_S_MAC)
	if expect_small > 0.0:
		t.check("small median within 10 percent of the pin", absf(small - expect_small) <= TOLERANCE * expect_small,
			"small %.1f s, pin %.1f s" % [small, expect_small])
	else:
		print("[report] small median %.1f s (unpinned)" % small)
	if expect_grown > 0.0:
		t.check("grown median within 10 percent of the pin", absf(grown - expect_grown) <= TOLERANCE * expect_grown,
			"grown %.1f s, pin %.1f s" % [grown, expect_grown])
	else:
		print("[report] grown median %.1f s (unpinned)" % grown)
	if t.failures == 0:
		PostureSweep._remove_tree(folder)
	quit(t.verdict())


# ---- Child: one run ----------------------------------------------------------------------

func _begin_child() -> void:
	SimClock.ticks = true
	_arm = String(_settings["arm"])
	_run_seed = int(_settings.get("run-seed", "0"))
	Engine.time_scale = 1.0
	seed(_run_seed)
	_game = Game.new()
	_game.test_mode = true
	_game.table = "alpha"
	root.add_child(_game)


func _physics_process(delta: float) -> bool:
	if not _settings.has("arm") or _done or _game == null or _game.flow == null:
		return false
	if _driver == null:
		var home := String(_settings["home"])
		_game.codex.storage_dir = home
		_game.run_log.storage_dir = home
		_driver = BotDriver.new(_game, String(ARMS[_arm]["policy"]), _run_seed)
		_driver.class_index = BotDriver.class_index_for(_run_seed, String(PILOTS[_run_seed % 3]))
		_driver.stage_limit = CAP_S * 4.0
		_driver.fight_limit = CAP_S
		_game.presentation.audio.bake_now()
		_bot_options.apply_audio(_game.presentation.audio)
		_game.events.enemy_struck.connect(_on_struck)
		_game.run.run_seed_override = _run_seed
		_driver.start()
		_game.flow.enter_stage(STAGE, Vector3.ZERO, false)
		_entered = true
		return false
	_attach()
	var over: bool = _driver.tick(delta)
	if not over and _driver.warden_broken():
		_driver._end("broken")
		over = true
	if not over:
		return false
	_done = true
	_record()
	_game.free()
	_game = null
	quit(0)
	return false


# The stage's Warden becomes a park Warden: a harpoon anchor driven by the kind's file.
func _attach() -> void:
	if _attached or _game.run.stage != STAGE:
		return
	var warden = _game.flow.warden
	if not is_instance_valid(warden):
		return
	if String(_settings.get("anchor", "1")) == "1":
		warden.set_harpoon_anchor(true)
	var script = load(DRIVER_PATH) if ResourceLoader.exists(DRIVER_PATH) and String(_settings.get("driver", "1")) != "0" else null
	if script != null:
		var driver = script.new()
		warden.set_mount_driver(driver)
		if driver.has_signal("island_tilted"):
			driver.island_tilted.connect(func(_d: float, _a: Vector3): _tilts += 1)
	_mounting = String(warden.mounting) if warden.mount_driver != null else "none"
	_attached = true


func _on_struck(enemy: Node3D, _kind: String, _force: float) -> void:
	if _struck_s >= 0.0 or not is_instance_valid(enemy) or _game.flow == null or enemy != _game.flow.warden:
		return
	if _game.run.stage != STAGE:
		return
	_struck_s = _game.run.stage_time


func _record() -> void:
	var note := {}
	for each in _driver.stage_notes:
		if int(each.get("stage", 0)) == STAGE:
			note = each
	var run := PostureSweep.measure(note, CAP_S, _struck_s)
	var line := "\t".join([_arm, str(_run_seed), str(run["broke"]), "%.2f" % float(run["fight"]), str(_tilts),
		_mounting if _mounting != "" else "none", _driver.outcome])
	var file := FileAccess.open(String(_settings["result"]), FileAccess.WRITE)
	file.store_string(line + "\n")
	file.close()
