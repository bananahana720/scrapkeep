extends SceneTree
@warning_ignore_start("return_value_discarded")

# Rule: every park of the run, the ones a longer run goes on to as well, is a place of its own. It has air that no other
# world has, things lying where people work, creatures, marks in its ground in a colour for its world, and a landmark that
# is a model and no grey stand-in.

const T := preload("res://tests/support/t.gd")
const AmbientKinds := preload("res://src/core/ambient_kinds.gd")
const GroundTraces := preload("res://src/presentation/ground_traces.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ParkProps := preload("res://src/presentation/park_props.gd")
const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const Specs := preload("res://src/presentation/world_fx/world_fx_specs.gd")

var _t := T.new("park_life_test")


func _initialize() -> void:
	var air_of := {}
	for row: Dictionary in ParkDefs.ALL:
		var id := String(row["map"])
		var world := int(row["world"])
		var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % id))
		var air := Specs.air_set_for_park(id)
		_t.check("%s has air" % id, Specs.all_sets().has(air), air)
		_t.eq("%s shares its air with no other world" % id, int(air_of.get(air, world)), world)
		air_of[air] = world
		var spots: Array = ParkProps.load_json(ParkProps.file_path(id)).get("spots", [])
		_t.check("%s has things lying where people work" % id, not spots.is_empty())
		var kinds := AmbientKinds.for_park(id)
		_t.check("%s has creatures of its world" % id, not kinds.is_empty()
			and kinds.all(func(kind: String) -> bool: return AmbientKinds.row(kind).get("world") == world), str(kinds))
		var marks: Array = park.get("trace_rows", [])
		_t.check("%s has marks in its ground" % id, not marks.is_empty())
		for ground: String in GroundTraces.COLOURS:
			var colours: Dictionary = GroundTraces.COLOURS[ground]
			_t.check("a mark on %s has a colour in world %d" % [ground, world], colours.has(world))
		var paths := ParkRecipes.paths(String(park["landmark"]["recipe"]), "hero_landmark")
		for view: String in ["base", "mid", "far"]:
			_t.check("%s's landmark is a model (%s)" % [id, view], ResourceLoader.exists(paths[view]), paths[view])
	quit(_t.verdict())
