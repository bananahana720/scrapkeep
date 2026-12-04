extends SceneTree

const T := preload("res://tests/support/t.gd")
const Core := preload("res://tools/attack_sheet_core.gd")


func _initialize() -> void:
	var t := T.new("attack_sheet_test")
	var dir := OS.get_user_data_dir().path_join("attack-sheet-%d" % OS.get_process_id())
	var sheet: Dictionary = Core.new().write(dir)
	t.eq("map reads every constant it names", sheet["problems"], [])
	for group in Core.BOSS_GROUPS:
		var count := 0
		for row in sheet["rows"]:
			count += 1 if row["group"] == group else 0
		t.check("%s has at least 3 rows" % group, count >= 3, "%d rows" % count)
	var md := FileAccess.get_file_as_string(dir.path_join("attack-sheet.md"))
	t.check("markdown written", md.contains("## Brindle") and md.contains("## Mobs"), "%d bytes" % md.length())
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("attack-sheet.json")))
	t.check("json parses to the same rows", parsed is Dictionary and parsed["rows"].size() == sheet["rows"].size(), "%d rows" % sheet["rows"].size())
	var bad := 0
	for row in sheet["rows"]:
		if row["damage"] > 0.0 and (row["hits_to_kill"] == null or row["pct_hull_max"] <= 0.0 or row["tell_s"] == null):
			bad += 1
			print("incomplete damage row: %s / %s" % [row["group"], row["attack"]])
	t.eq("every damage row has a tell, a share of hull and a hit count", bad, 0)
	t.check("hulls read from the classes", sheet["header"]["hull_min"] > 0.0 and sheet["header"]["hull_max"] >= sheet["header"]["hull_min"],
		"%s to %s" % [sheet["header"]["hull_min"], sheet["header"]["hull_max"]])
	var brindle_damage := 0
	var short_tells: Array = []
	var tuned_seen := false
	for row in sheet["rows"]:
		if row["group"] != "Brindle" or row["damage"] <= 0.0:
			continue
		brindle_damage += 1
		tuned_seen = tuned_seen or row["damage"] > row["damage_base"] + 1e-6
		if row["tell_s"] == null or row["tell_s"] < Core.LETHAL_FLOOR - Core.EPS:
			short_tells.append("%s tell %s" % [row["attack"], str(row["tell_s"])])
	t.check("Brindle has damaging attacks on the sheet", brindle_damage >= 2, "%d" % brindle_damage)
	t.check("the sheet carries the tuned Brindle damage (above the base)", tuned_seen)
	t.eq("no Brindle attack that deals damage has a tell under 0.6 s at the tuned values", short_tells, [])
	var boss_flagged: Array = []
	for row in sheet["rows"]:
		if Core.BOSS_GROUPS.has(row["group"]) and row["flags"].has(Core.LETHAL_FLAG):
			boss_flagged.append("%s / %s" % [row["group"], row["attack"]])
	t.eq("no boss attack (Brindle, Waking, Mind) carries LETHAL TELL < 0.6 s", boss_flagged, [])
	ChallengeDials.set_overrides({"brindle.damage_mult": 2.0})
	var doubled: Dictionary = Core.new().build()
	ChallengeDials.reset()
	var slag_now := 0.0
	var slag_x2 := 0.0
	for row in sheet["rows"]:
		if row["group"] == "Brindle" and str(row["attack"]).begins_with("slag"):
			slag_now = row["damage"]
	for row in doubled["rows"]:
		if row["group"] == "Brindle" and str(row["attack"]).begins_with("slag"):
			slag_x2 = row["damage"]
	t.near("the sheet reads the effective dials (damage_mult 2 doubles the slag row)", slag_x2, slag_now * 2.0, 1e-6)
	ChallengeDials.set_overrides({"mobs.damage_by_stage": [2.0, 1.0, 1.0, 1.0, 1.0, 1.0]})
	var dialled: Dictionary = Core.new().build()
	ChallengeDials.reset()
	var undialled_groups := {}
	var wrongly_dialled := {}
	var chaser_x2 := -1.0
	for row in dialled["rows"]:
		var has: bool = row.has("stage_damage")
		if Core.STAGE_DIALLED.has(row["group"]) and row["damage"] > 0.0:
			if not has or row["stage_damage"].keys() != ["1"]:
				undialled_groups[row["group"]] = true
		elif has:
			wrongly_dialled[row["group"]] = true
		if row["group"] == "Mobs" and str(row["attack"]).begins_with("chaser") and has:
			chaser_x2 = float(row["stage_damage"]["1"]["damage"])
	t.eq("every damaging row of a dialled group carries stage 1 only", undialled_groups.keys(), [])
	t.eq("no Warden, Mind hand or boss row takes the mob dial", wrongly_dialled.keys(), [])
	t.near("the chaser lunge at stage 1 x2 is 18 (base 9)", chaser_x2, 18.0, 1e-3)
	t.check("the markdown explains the stage dials", md.contains("Stage dials"))
	ChallengeDials.set_overrides({"mobs.damage_by_stage": ChallengeDials.ONES6})
	var identity: Dictionary = Core.new().build()
	ChallengeDials.reset()
	var any_stage := 0
	for row in identity["rows"]:
		any_stage += 1 if row.has("stage_damage") else 0
	t.eq("at identity no row carries stage damage", any_stage, 0)
	var flagged := 0
	for row in sheet["rows"]:
		if not row["flags"].is_empty():
			flagged += 1
			print("REPORT %s / %s: tell %s s, damage %s: %s" % [row["group"], row["attack"], row["tell_s"], row["damage"], ", ".join(row["flags"])])
	for row in sheet["rows"]:
		for n in row.get("notices", []):
			print("NOTICE %s / %s: %s" % [row["group"], row["attack"], n])
	print("attack_sheet_test: %d rows, %d flagged (reported, not failed)" % [sheet["rows"].size(), flagged])
	quit(t.verdict())
