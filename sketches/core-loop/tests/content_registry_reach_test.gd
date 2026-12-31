extends SceneTree

const ContentRegistry := preload("res://src/core/content_registry.gd")
const T := preload("res://tests/support/t.gd")

# BUGFIX-CORE F005 (2026-10-09): tree reachability follows the whole heap chain. A blank
# root id cuts off every node below it, grandchildren included, not only its two children.

const TABLE := "upgrade_tree.TREES"

var _t := T.new("content_registry_reach_test")


func _reach_rows(issues: Array, pilot: String) -> Array:
	var rows: Array = []
	for issue in issues:
		if issue.rule == "reachable" and String(issue.row).begins_with(pilot + "/"):
			rows.append(int(String(issue.row).get_slice("/", 1)))
	rows.sort()
	return rows


func _initialize() -> void:
	var tables := ContentRegistry.snapshot()
	var rows: Dictionary = (tables[TABLE] as Dictionary).duplicate(true)
	var pilot = rows.keys()[0]
	var nodes: Array = rows[pilot]
	_t.eq("the shipped tree has no reachability issue", _reach_rows(ContentRegistry.validate_table(TABLE, rows, tables, false), str(pilot)), [])
	nodes[0]["id"] = "  "
	# Every heap descendant of node 0 is cut off; node 1's side stays reachable.
	var below_zero := {0: true}
	var want: Array = []
	for index in range(2, nodes.size()):
		var parent: int = (index - 2) / 2
		if below_zero.has(parent):
			below_zero[index] = true
			want.append(index)
	_t.check("the probe reaches a grandchild", want.has(6), "descendants %s" % [want])
	_t.eq("a blank root cuts off its whole subtree", _reach_rows(ContentRegistry.validate_table(TABLE, rows, tables, false), str(pilot)), want)
	_scaling_table_checks(tables)
	quit(_t.verdict())


func _scaling_table_checks(tables: Dictionary) -> void:
	var bad_world := (tables["worlds.ROWS"] as Array).duplicate(true)
	bad_world[0]["boss"] = "missing_boss"
	_t.check("invalid world boss caught", ContentRegistry.validate_table("worlds.ROWS", bad_world, tables, false).any(func(i): return i.rule == "references"))

	var bad_stage := (tables["park_defs.DEFS"] as Array).duplicate(true)
	bad_stage[0]["packs"][0]["kinds"] = ["missing_enemy"]
	_t.check("invalid stage pack kind caught", ContentRegistry.validate_table("park_defs.DEFS", bad_stage, tables, false).any(func(i): return i.rule == "references"))

	var bad_stage_world := (tables["alpha_defs.DEFS"] as Array).duplicate(true)
	bad_stage_world[0]["world"] = 99
	_t.check("invalid stage world caught", ContentRegistry.validate_table("alpha_defs.DEFS", bad_stage_world, tables, false).any(func(i): return i.rule == "references"))

	var bad_roster := (tables["roster.ROWS"] as Dictionary).duplicate(true)
	bad_roster["chaser"]["faction"] = "missing_faction"
	_t.check("invalid roster faction caught", ContentRegistry.validate_table("roster.ROWS", bad_roster, tables, false).any(func(i): return i.rule == "references"))

	var bad_pocket := (tables["pockets.ROWS"] as Array).duplicate(true)
	bad_pocket[0]["pack"] = ["missing_enemy"]
	_t.check("invalid pocket pack kind caught", ContentRegistry.validate_table("pockets.ROWS", bad_pocket, tables, false).any(func(i): return i.rule == "references"))
	var assigned_idx := -1
	for i in bad_pocket.size():
		if bad_pocket[i].has("assigned") and bad_pocket[i]["assigned"].has("map"):
			assigned_idx = i
			break
	if assigned_idx >= 0:
		var bad_map_pocket := (tables["pockets.ROWS"] as Array).duplicate(true)
		bad_map_pocket[assigned_idx]["assigned"]["map"] = "missing_map"
		_t.check("invalid pocket assigned.map caught", ContentRegistry.validate_table("pockets.ROWS", bad_map_pocket, tables, false).any(func(i): return i.rule == "references"))

	var bad_parts := (tables["parts.rows"] as Dictionary).duplicate(true)
	bad_parts["unlisted_probe"] = (bad_parts["hot_rivets"] as Dictionary).duplicate(true)
	var lost: Array = ContentRegistry.validate_table("parts.rows", tables["parts.rows"], tables, false) \
		.filter(func(i: Dictionary) -> bool: return i.rule == "reachable").map(func(i: Dictionary) -> String: return i.row)
	var _lost := _t.eq("no finished part is missing from the parks unnoticed", lost, [])
	_t.check("unaccounted parts.rows entry caught by SG-10 cross-check", ContentRegistry.validate_table("parts.rows", bad_parts, tables, false).any(func(i): return i.rule == "reachable" and i.row == "unlisted_probe"))
