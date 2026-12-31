extends SceneTree

const Game := preload("res://src/game.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const StageDefs := preload("res://src/core/stage_defs.gd")
const Worlds := preload("res://src/core/worlds.gd")
const T := preload("res://tests/support/t.gd")

# KD7 launch default: a bare launch (no --table, not a test) plays the park table, with the stages behind the first
# six when LAUNCH_BEYOND says so; test_mode keeps the legacy maps, and a named table still wins either way.

var _t := T.new("launch_table_test")


func _pick(test_mode: bool, table: String):
	var game := Game.new()
	game.test_mode = test_mode
	game.table = table
	var picked = game._chosen_table()
	game.free()
	return picked


func _initialize() -> void:
	var args := OS.get_cmdline_args()
	args.append_array(OS.get_cmdline_user_args())
	_t.check("this run passes no --table", not Array(args).any(func(a): return String(a).begins_with("--table=")), str(args))
	_t.eq("the launch default is the park table", Game.LAUNCH_TABLE, "park")
	ParkDefs.reset()
	_t.check("the park table by its name has the first six stages", _pick(false, "park") == ParkDefs and ParkDefs.COUNT == ParkDefs.PARKS.size(), str(ParkDefs.COUNT))
	_t.check("a bare launch picks the park table", _pick(false, "") == ParkDefs)
	var _r1 := _t.eq("with every stage there is once the launch goes beyond the first six", ParkDefs.COUNT, (ParkDefs.ALL if Game.LAUNCH_BEYOND else ParkDefs.PARKS).size())
	if not Game.LAUNCH_BEYOND:
		var _r3 := _t.check("and the signs of the stages being built stay out of the run", not ParkDefs.worlds().any(func(world: int) -> bool: return Worlds.row(world).has("foe_signs")))
	_t.check("a test with no table keeps the legacy maps", _pick(true, "") == StageDefs)
	_t.check("--table=default still reaches the legacy maps from a launch", _pick(false, "default") == StageDefs)
	var _r2 := _t.check("a test can still pick the park table", _pick(true, "park") == ParkDefs)
	quit(_t.verdict())
