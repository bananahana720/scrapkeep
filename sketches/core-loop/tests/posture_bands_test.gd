# smoke: bots timeout=1800s (51 bot runs in child processes, up to six at once: small and grown on 24 seeds since 2026-10-27, the camper on three since 2026-10-17; a loaded machine slows them past the 180 s default cap, measured 2026-10-11 w13-wardens at load 36 to 78)
extends SceneTree

const ChildRuns := preload("res://tests/trees/child_runs.gd")
const BotDriver := preload("res://tools/bot_driver.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const SliceDefs := preload("res://src/core/slice_defs.gd")
const PlatformPin := preload("res://tests/support/platform_pin.gd")
const T := preload("res://tests/support/t.gd")

const SEEDS := "0,1,2"
const GROWTH_SEEDS := "0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23"
const PILOTS := {0: "pylon_engineer", 1: "runner_gunner", 2: "demolitions_caster"}
const PICK := {"plating": 110.0, "curve": 2.0, "ram_shatters": false}
const GROWTH := 1.85
const EXPECT_SMALL_S := 63.3
const EXPECT_SMALL_S_MAC := 62.0
const EXPECT_GROWN_S := 25.6
const SWEEP := "res://tools/posture_sweep.tsv"
const TOLERANCE := 0.10


func _initialize() -> void:
	var t := T.new("posture_bands_test")
	var row: Dictionary = SliceDefs.of(1)
	var posture: Dictionary = row.get("posture", {})
	var plating := float(row["warden_plating"])
	var curve := float(posture.get("curve", 1.0))
	var shatters := bool(posture.get("ram_shatters", true))
	t.check("the row is the picked cell", is_equal_approx(plating, float(PICK["plating"])) and is_equal_approx(curve, float(PICK["curve"]))
		and shatters == bool(PICK["ram_shatters"]), "row plating %s curve %s shatter %s, pick %s" % [plating, curve, shatters, PICK])
	for run_seed in PILOTS:
		t.eq("seed %d plays %s" % [run_seed, PILOTS[run_seed]], ClassDef.all()[BotDriver.class_index_for(run_seed)].id, PILOTS[run_seed])
	var folder := OS.get_user_data_dir().path_join("posture-bands-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	var cells := folder.path_join("cells.tsv")
	var camper_cells := folder.path_join("camper-cells.tsv")
	var cell_args := ["--cap=150", "--plating=%s" % plating, "--curve=%s" % curve, "--shatter=%s" % shatters]
	var results := ChildRuns.run([
		{"script": "res://tools/posture_sweep.gd", "args": ["--out=" + cells, "--runs=" + folder.path_join("runs.tsv"),
			"--procs=4", "--seeds=" + GROWTH_SEEDS, "--arms=small,grown"] + cell_args},
		{"script": "res://tools/posture_sweep.gd", "args": ["--out=" + camper_cells, "--runs=" + folder.path_join("camper-runs.tsv"),
			"--procs=2", "--seeds=" + SEEDS, "--arms=camper"] + cell_args}], 1700.0)
	for result in results:
		t.check("the sweep ran", result["code"] == 0 and not result["timed_out"], "exit %s, timed out %s" % [result["code"], result["timed_out"]])
	var swept := _picked(SWEEP, plating, curve, shatters)
	var swept_grown := float(swept.get("grown_median_s", "0"))
	t.check("the sweep table holds the picked cell and it passes every band", swept.get("pass", "") == "pass",
		"cell %s" % swept)
	t.check("the saved table's grown median sits in 25 to 45 s", swept_grown >= 25.0 and swept_grown <= 45.0, "grown median %.1f s" % swept_grown)
	var cell := _cell(cells)
	var small := float(cell.get("small_median_s", "0"))
	var grown := float(cell.get("grown_median_s", "0"))
	t.check("over the sweep seeds grown breaks it in 25 to 45 s", grown >= 25.0 and grown <= 45.0, "live grown median %.1f s" % grown)
	t.check("over the sweep seeds small takes at least %.2f times grown's time" % GROWTH, grown > 0.0 and small >= GROWTH * grown,
		"small %.1f s, grown %.1f s" % [small, grown])
	t.eq("small breaks it in every run", cell.get("small_broke", ""), str(GROWTH_SEEDS.count(",") + 1))
	t.eq("the camper never breaks it", _cell(camper_cells).get("camper_broke", ""), "0")
	var expect_small: float = PlatformPin.pick(EXPECT_SMALL_S, EXPECT_SMALL_S_MAC)
	t.check("small median within 10 percent of the sweep's", absf(small - expect_small) <= TOLERANCE * expect_small,
		"small %.1f s, sweep %.1f s" % [small, expect_small])
	t.check("grown median within 10 percent of the sweep's", absf(grown - EXPECT_GROWN_S) <= TOLERANCE * EXPECT_GROWN_S,
		"grown %.1f s, sweep %.1f s" % [grown, EXPECT_GROWN_S])
	if t.failures == 0:
		for file in DirAccess.get_files_at(folder):
			DirAccess.remove_absolute(folder.path_join(file))
		DirAccess.remove_absolute(folder)
	quit(t.verdict())


func _picked(path: String, plating: float, curve: float, shatters: bool) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var lines := FileAccess.get_file_as_string(path).split("\n", false)
	var head := lines[0].split("\t")
	for line in lines.slice(1):
		var cols := line.split("\t")
		var row := {}
		for i in mini(head.size(), cols.size()):
			row[head[i]] = cols[i]
		if is_equal_approx(float(row.get("plating", "0")), plating) and is_equal_approx(float(row.get("curve", "0")), curve) \
				and row.get("ram_shatters", "") == str(shatters):
			return row
	return {}


func _cell(path: String) -> Dictionary:
	var out := {}
	if not FileAccess.file_exists(path):
		return out
	var lines := FileAccess.get_file_as_string(path).split("\n", false)
	if lines.size() < 2:
		return out
	var head := lines[0].split("\t")
	var cols := lines[1].split("\t")
	for i in mini(head.size(), cols.size()):
		out[head[i]] = cols[i]
	return out
