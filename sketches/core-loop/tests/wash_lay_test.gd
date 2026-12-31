extends SceneTree
# guards: src/world/park/park_recipes.gd drape_jobs Drape Laid _lay_all

# A park is laid out behind the fight before it. Its washes lie on the ground corner by corner, and a worker lays them
# there, so that they cost the picture nothing.
#   same    they lie as those of a park that is laid out at once: every corner, every face, paint and place
#   unseen  none is seen before it lies
#   spread  the main thread does not ask for the ground under them
#   gone    a park that is given up on the way takes nothing with it
@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access", "unsafe_call_argument", "untyped_declaration", "unsafe_cast")
const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const Terrain := preload("res://src/world/terrain.gd")
const T := preload("res://tests/support/t.gd")

const PARK := 4
const STEPS := 30000

var _t := T.new("wash_lay_test")
var _asked_on_main := 0
var _land: Terrain


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_land = Terrain.new(ParkDefs)
	var world := Node3D.new()
	root.add_child(world)
	await _land.build(world)
	_land.use(PARK)
	var map = _land.map_for(PARK)
	var at_once := Node3D.new()
	root.add_child(at_once)
	ParkRecipes.build_placed(at_once, map.park, _ground, Callable(), false, map.line_within)
	var behind := Node3D.new()
	root.add_child(behind)
	var placer = ParkRecipes.build_placed(behind, map.park, _ground, Callable(), true, map.line_within)
	var whole := _asked_on_main
	_asked_on_main = 0
	var seen := 0
	var waited := 0
	for i in STEPS:
		await process_frame
		# The worker needs time and an empty picture takes none.
		OS.delay_msec(1)
		if placer.is_ready():
			break
		for view in _pieces(behind):
			if _not_yet(view):
				waited += 1
				seen += int(view.is_visible_in_tree())
	_t.check("the park stands", placer.is_ready())
	_t.check("some of them wait for the worker", waited > 20, str(waited))
	_t.check("the main thread does not ask for the ground under them", whole > 10000 and _asked_on_main < whole / 5.0, "%d of %d" % [_asked_on_main, whole])
	_t.eq("none of them is seen before it lies", seen, 0)
	var want := _washes(at_once)
	var got := _washes(behind)
	_t.eq("the same pieces lie there", got.keys(), want.keys())
	var wrong := []
	for path in want:
		if got.get(path) != want[path]:
			wrong.append(path)
	_t.check("and they lie the same", wrong.is_empty() and want.size() > 20, "%d of %d differ: %s" % [wrong.size(), want.size(), wrong.slice(0, 3)])
	await _given_up(map)
	quit(_t.verdict())


func _given_up(map) -> void:
	var behind := Node3D.new()
	root.add_child(behind)
	var placer = ParkRecipes.build_placed(behind, map.park, _ground, Callable(), true, map.line_within)
	var met := false
	for i in STEPS:
		await process_frame
		# The worker needs time and an empty picture takes none.
		OS.delay_msec(1)
		if _pieces(behind).any(_not_yet):
			met = true
			break
	behind.free()
	await process_frame
	_t.check("a park given up on the way goes", met and not is_instance_valid(placer))


func _ground(x: float, z: float) -> float:
	if OS.get_thread_caller_id() == OS.get_main_thread_id():
		_asked_on_main += 1
	return _land.height(x, z)


func _pieces(under: Node3D) -> Array:
	return under.find_children("*", "MeshInstance3D", true, false).filter(func(view: MeshInstance3D) -> bool:
		return view.mesh != null and String(view.get_parent().get_meta("park_recipe", "")) in ParkRecipes.DRAPED)


# One that does not lie yet still wears the picture of its file. Those the ground itself draws are never laid.
func _not_yet(view: MeshInstance3D) -> bool:
	return not view.mesh.resource_path.is_empty() and view.get_parent().get_meta("park_recipe") != "lava_channel"


func _washes(under: Node3D) -> Dictionary:
	var out := {}
	for view: MeshInstance3D in _pieces(under):
		var faces := []
		for i in view.mesh.get_surface_count():
			var arrays := view.mesh.surface_get_arrays(i)
			var paint := view.get_active_material(i)
			faces.append([hash(arrays), paint.resource_name if paint != null else ""])
		out[String(under.get_path_to(view))] = [faces, view.transform, view.visible]
	return out
