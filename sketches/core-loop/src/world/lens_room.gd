extends Node

# A thing beside the way makes room for the lens: all of it is gone when any of it is this near to the lens, and whole
# again from the second distance on. Its paints must know `rout_fade` (ClearViewProps.mark). A slender thing may say
# distances of its own.
const LENS_M := Vector2(4.5, 6.5)

# What the thing fills, in its own space, each with "low", "high" and "half" (across and along).
var _blocks: Array[Dictionary] = []
var _views: Array[MeshInstance3D] = []
var _thing: Node3D
var _lens_m := LENS_M
var _faded := 0.0


static func mount(thing: Node3D, blocks: Array[Dictionary], views: Array[MeshInstance3D], lens_m := LENS_M) -> void:
	var room := new()
	room.name = "LensRoom"
	room._thing = thing
	room._blocks = blocks
	room._views = views
	room._lens_m = lens_m
	thing.add_child(room)


func _physics_process(_delta: float) -> void:
	var lens := get_viewport().get_camera_3d()
	if not is_instance_valid(lens):
		return
	var fade := snappedf(1.0 - smoothstep(_lens_m.x, _lens_m.y, _nearest(_thing.to_local(lens.global_position))), 0.02)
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
