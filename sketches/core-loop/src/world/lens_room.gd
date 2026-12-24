extends Node

# A thing beside the way makes room for the lens: all of it is gone when any of it is this near to the lens, and whole
# again from the second distance on. Its paints must know `rout_fade` (ClearViewProps.mark).
const LENS_M := Vector2(4.5, 6.5)

# What the thing fills, in its own space, each with "low", "high" and "half" (across and along).
var _blocks: Array[Dictionary] = []
var _views: Array[MeshInstance3D] = []
var _thing: Node3D
var _faded := 0.0


static func mount(thing: Node3D, blocks: Array[Dictionary], views: Array[MeshInstance3D]) -> void:
	var room := new()
	room.name = "LensRoom"
	room._thing = thing
	room._blocks = blocks
	room._views = views
	thing.add_child(room)


func _physics_process(_delta: float) -> void:
	var lens := get_viewport().get_camera_3d()
	if not is_instance_valid(lens):
		return
	var fade := snappedf(1.0 - smoothstep(LENS_M.x, LENS_M.y, _nearest(_thing.to_local(lens.global_position))), 0.02)
	if fade == _faded:
		return
	_faded = fade
	for view in _views:
		if is_instance_valid(view):
			view.set_instance_shader_parameter("rout_fade", fade)


func _nearest(seen: Vector3) -> float:
	var near := INF
	for block in _blocks:
		var half: Vector2 = block["half"]
		var low: float = block["low"]
		var high: float = block["high"]
		near = minf(near, seen.distance_to(seen.clamp(Vector3(-half.x, low, -half.y), Vector3(half.x, high, half.y))))
	return near
