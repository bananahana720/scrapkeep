extends SceneTree
# guards: src/world/scatter.gd chunk_batches

const BackgroundLoads := preload("res://src/core/background_loads.gd")
const Scatter := preload("res://src/world/scatter.gd")
const T := preload("res://tests/support/t.gd")
const MESH := "res://assets/models/dig_mechanical/strut_bent.glb"
const MATERIAL := "res://assets/materials/dig_mechanical/steel.tres"

# A park's scatter asks the background door for its mesh and stone. A park left while they load gives
# them up, and it asks as everybody else does, so another asker of the same file gets the shared copy.

func _initialize() -> void:
	var t := T.new("scatter_loads_test")
	BackgroundLoads.reset_for_tests(1)
	var left := _park()
	t.check("the park asks for its mesh and its stone", _asked(MESH) and _asked(MATERIAL))
	left.free()
	t.check("a park left while they load gives both up", not _asked(MESH) and not _asked(MATERIAL))

	var park := _park()
	BackgroundLoads.request(MESH)
	var got := BackgroundLoads.take(MESH)
	t.check("whoever else asks for the mesh gets the shared copy", got != null and got == load(MESH))
	park.free()
	BackgroundLoads.reset_for_tests()
	quit(t.verdict())


func _park() -> Node3D:
	var node := Scatter.Chunked.new()
	node.ask_when_headless = true
	root.add_child(node)
	node.start(RefCounted.new(), Callable(), [{"kind": "scrap", "mesh": "glb:" + MESH, "slot": "steel"}], true)
	return node


func _asked(path: String) -> bool:
	return BackgroundLoads.status(path) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE
