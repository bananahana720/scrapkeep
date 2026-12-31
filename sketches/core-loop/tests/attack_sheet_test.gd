extends SceneTree

const T := preload("res://tests/support/t.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const Core := preload("res://tools/attack_sheet_core.gd")

# The attack sheet generator (tools/attack_sheet.gd) run in-process into a temp dir:
# - every constant its map names exists (a renamed constant fails here, loudly, naming it);
# - each boss (Brindle, the Waking, the Mind) has at least three rows;
# - both output files are written, and the JSON parses back to the same row count;
# - damage rows carry a hull share and a hit count;
# - the sheet reads the effective dials (ChallengeDials), so Brindle's rows carry the tuned damage;
# - HARD: no Brindle attack that deals damage (the sheet's lethal-class definition: damage above 0)
#   has a tell under 0.6 s at the tuned values. Other groups' LETHAL TELL flags are still reported only;
# - the per-stage mob dial reaches exactly the groups the hit door scales, and nothing at identity.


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
	var off_rule: Array = []
	for row in sheet["rows"]:
		if row["group"] != "Brindle" or row["damage"] <= 0.0:
			continue
		brindle_damage += 1
		if not is_equal_approx(row["damage"], row["damage_base"]):
			off_rule.append("%s %s of %s" % [row["attack"], row["damage"], row["damage_base"]])
		if row["tell_s"] == null or row["tell_s"] < Core.LETHAL_FLOOR - Core.EPS:
			short_tells.append("%s tell %s" % [row["attack"], str(row["tell_s"])])
	t.check("Brindle has damaging attacks on the sheet", brindle_damage >= 2, "%d" % brindle_damage)
	t.eq("every damaging Brindle row is a marked blow at the shipped dials", off_rule, [])
	t.eq("no Brindle attack that deals damage has a tell under 0.6 s at the tuned values", short_tells, [])
	var boss_flagged: Array = []
	for row in sheet["rows"]:
		if Core.BOSS_GROUPS.has(row["group"]) and row["flags"].has(Core.LETHAL_FLAG):
			boss_flagged.append("%s / %s" % [row["group"], row["attack"]])
	t.eq("no boss attack (Brindle, Waking, Mind) carries LETHAL TELL < 0.6 s", boss_flagged, [])
	# The sheet follows the dials: a doubled Brindle damage_mult doubles the slag row.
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
	# The stage dial: hits in the groups combat's hit door scales (Swarm, Miniboss, Elite affixes, Mobs) carry
	# each stage's dial on top of that stage's ordinary share; Wardens, the Mind's hand and the bosses never do. Set explicitly, so a
	# retune of the shipped dam value does not move this check.
	ChallengeDials.set_overrides({"mobs.damage_by_stage": [2.0, 1.0, 1.0, 1.0, 1.0, 1.0]})
	var dialled: Dictionary = Core.new().build()
	ChallengeDials.reset()
	var undialled_groups := {}
	var wrongly_dialled := {}
	var chaser_x2 := -1.0
	for row in dialled["rows"]:
		var has: bool = row.has("stage_damage")
		if Core.STAGE_DIALLED.has(row["group"]) and row["damage"] > 0.0:
			if not _stages_follow(row, 2.0):
				undialled_groups[row["group"]] = true
		elif has:
			wrongly_dialled[row["group"]] = true
		if row["group"] == "Mobs" and str(row["attack"]).begins_with("chaser") and has:
			chaser_x2 = float(row["stage_damage"]["1"]["damage"])
	t.eq("every damaging row of a dialled group carries the stage 1 dial and each stage's share", undialled_groups.keys(), [])
	t.eq("no Warden, Mind hand or boss row takes the mob dial", wrongly_dialled.keys(), [])
	t.near("the chaser lunge at stage 1 x2 is 20 (base 10)", chaser_x2, 20.0, 1e-3)
	t.check("the markdown explains the stage dials", md.contains("Stage dials"))
	ChallengeDials.set_overrides({"mobs.damage_by_stage": ChallengeDials.ONES6})
	var identity: Dictionary = Core.new().build()
	ChallengeDials.reset()
	var off_stage: Array = []
	for row in identity["rows"]:
		var dialled_row: bool = Core.STAGE_DIALLED.has(row["group"]) and row["damage"] > 0.0
		if (not _stages_follow(row, 1.0)) if dialled_row else row.has("stage_damage"):
			off_stage.append("%s %s" % [row["group"], row["attack"]])
	t.eq("at identity only the ordinary share moves by stage", off_stage, [])
	var flagged := 0
	for row in sheet["rows"]:
		if not row["flags"].is_empty():
			flagged += 1
			print("REPORT %s / %s: tell %s s, damage %s: %s" % [row["group"], row["attack"], row["tell_s"], row["damage"], ", ".join(row["flags"])])
	for row in sheet["rows"]:
		for n in row.get("notices", []):
			print("NOTICE %s / %s: %s" % [row["group"], row["attack"], n])
	print("attack_sheet_test: %d rows, %d flagged (reported, not failed)" % [sheet["rows"].size(), flagged])
	if DirAccess.dir_exists_absolute(dir):
		for f in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(f))
		DirAccess.remove_absolute(dir)
	quit(t.verdict())


# Stage 1 takes `first`; a later stage takes its ordinary share over stage 1's, or nothing on a marked blow.
func _stages_follow(row: Dictionary, first: float) -> bool:
	var by_stage: Dictionary = row.get("stage_damage", {})
	var marked: bool = row["damage"] > DamageRule.ordinary(LandingBook.hit_share(1)) + 1e-3
	for stage in range(1, Core.STAGES + 1):
		var want := first if stage == 1 else (1.0 if marked else LandingBook.hit_share(stage) / LandingBook.hit_share(1))
		var got: float = by_stage[str(stage)]["mult"] if by_stage.has(str(stage)) else 1.0
		if absf(got - want) > 1e-3:
			return false
	return true
