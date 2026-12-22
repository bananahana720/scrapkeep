extends SceneTree

# A held stage row is a park in the making: the bake and the schema know it, and no run, list or count does.

const ParkDefs := preload("res://src/core/park_defs.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")
const Worlds := preload("res://src/core/worlds.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("held_stage_test")


func _initialize() -> void:
	var held := ParkDefs.PARKS.filter(func(row: Dictionary) -> bool: return row.get("held", false))
	var open := ParkDefs.PARKS.size() - held.size()
	_t.check("a normal run has no held stage", ParkDefs.DEFS.size() == open and ParkDefs.COUNT == open, str(ParkDefs.COUNT))
	_t.check("its worlds are the listed ones", ParkDefs.worlds() == Worlds.ROWS.map(func(row): return row.id), str(ParkDefs.worlds()))
	_t.check("the last open stage ends it", ParkDefs.is_run_last(open), "")
	for row: Dictionary in held:
		var context := ParkSchema.stage_context(row.map)
		_t.check("%s is known to the schema" % row.map, context.get("stage") == row.stage, str(context))
		_t.check("%s names a world" % row.map, not Worlds.row(row.world).is_empty(), str(row.world))
	ParkDefs.reset(ParkDefs.PARKS, true)
	_t.check("opened, they follow the others", ParkDefs.COUNT == ParkDefs.PARKS.size(), str(ParkDefs.COUNT))
	for i in ParkDefs.COUNT:
		var keys: Array = ParkDefs.DEFS[0].keys().filter(func(key): return not ParkDefs.DEFS[i].has(key) and key != "warden_hint")
		_t.check("stage %d is a whole row" % (i + 1), keys.is_empty() and int(ParkDefs.DEFS[i].stage) == i + 1, str(keys))
	ParkDefs.reset()
	_t.check("and are held again", ParkDefs.COUNT == open, str(ParkDefs.COUNT))
	quit(_t.verdict())
