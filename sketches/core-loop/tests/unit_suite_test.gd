# smoke: timeout=360s (pure unit cases; no wall-clock checks)
# PLANT --plant-legacy-save -> [legacy save compat: RunState accepts sparse legacy entrance doc]
# PLANT --plant-listed-trick -> [a player without them is not shown the unlisted tricks]
# PLANT --plant-lost-page -> [nothing else is left out]
# PLANT --plant-line-comes-straight-back -> [cut off before it could be read, it comes back 3 s later]
extends SceneTree

const T := preload("res://tests/support/t.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const BotFairness := preload("res://tools/bot_fairness.gd")
const CASE_DIR := "res://tests/unit/"
const MIN_CASES := 3
const REQUIRED_CASES: Array[String] = ["weight_table_case.gd", "save_legacy_compat_case.gd"]


func _check_full_alpha_sitting(t: T) -> void:
	var implicit_full := Tuning.new()
	implicit_full.apply_args(PackedStringArray(["--profile=sitting-earned"]))
	t.check("full-alpha sitting earned sets sitting_earned", implicit_full.sitting_earned())
	t.eq("full-alpha sitting earned heat", implicit_full.option("heat"), "on")
	t.eq("full-alpha sitting earned overtime", implicit_full.option("overtime"), "on")
	t.eq("ruling es sitting earned defaults final_world to 0 (all worlds)", implicit_full.final_world(), 0)
	var explicit_full := Tuning.new()
	explicit_full.apply_args(PackedStringArray(["--profile=sitting-earned", "--final-world=last"]))
	t.eq("explicit --final-world=last keeps final_world 0", explicit_full.final_world(), 0)
	var world1 := Tuning.new()
	world1.apply_args(PackedStringArray(["--profile=sitting-earned", "--final-world=1"]))
	t.eq("world 1 sitting override sets final_world 1", world1.final_world(), 1)


func _check_bot_fairness_config(t: T) -> void:
	var repo_root := ProjectSettings.globalize_path("res://").path_join("../..").simplify_path()
	var want := repo_root.path_join(BotFairness.CONFIG_FILE).simplify_path()
	t.eq(
		"bot_fairness resolves from env_root with empty res_root",
		BotFairness.resolve_config_path(repo_root, "", ""),
		want,
	)
	var win_proof_cwd := repo_root.path_join("artifacts/local/core-loop-export/sample-win-proof")
	t.eq(
		"bot_fairness resolves by walking up from win-proof cwd with empty res_root",
		BotFairness.resolve_config_path("", "", win_proof_cwd),
		want,
	)
	BotFairness._config = {}
	var cfg := BotFairness.config()
	t.check(
		"bot_fairness config loads cleanly",
		cfg is Dictionary and cfg.has("tellS") and cfg.has("contactM"),
	)


func _initialize() -> void:
	var t := T.new("unit_suite_test")
	var names: Array[String] = REQUIRED_CASES.duplicate()
	for file in DirAccess.get_files_at(CASE_DIR):
		if file.ends_with("_case.gd") and not file in names:
			names.append(file)
	names.sort()
	t.check("enough cases", names.size() >= MIN_CASES, "%d cases found, need %d" % [names.size(), MIN_CASES])
	var ran := 0
	for file in names:
		var script = load(CASE_DIR + file)
		var instance = script.new() if script is GDScript and script.can_instantiate() else null
		if instance == null or not instance.has_method("run"):
			t.check("case loads " + file, false, "no loadable script with a run method")
			continue
		var before := t.checks
		instance.run(t)
		ran += 1
		print("case %s: %d checks" % [file.trim_suffix("_case.gd"), t.checks - before])
	_check_full_alpha_sitting(t)
	_check_bot_fairness_config(t)
	if t.failures > 0:
		quit(t.verdict())
		return
	print("unit_suite_test: PASS (%d cases, %d checks)" % [ran, t.checks])
	quit(0)
