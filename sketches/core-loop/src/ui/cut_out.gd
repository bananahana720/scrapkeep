extends SubViewport

# A few things of the world seen alone, through the lens the player looks through. For a picture that stands
# still: it draws once each time it is asked.

const PictureLayers := preload("res://src/core/picture_layers.gd")

# No light and no camera of the game leaves this layer out, and nothing else is on it.
const LAYER := 1 << 18

var _lens := Camera3D.new()
var _was := {}


func _init() -> void:
	name = "CutOut"
	transparent_bg = true
	handle_input_locally = false
	gui_disable_input = true
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	_lens.cull_mask = LAYER
	add_child(_lens)


func take(views: Array) -> void:
	let_go()
	for view: GeometryInstance3D in views:
		_was[view] = view.layers
		PictureLayers.put(view, view.layers | LAYER)


func views() -> Array:
	return _was.keys()


func draw_through(cam: Camera3D, frame: Vector2i) -> void:
	if _was.is_empty() or not is_inside_tree():
		return
	size = frame
	msaa_3d = cam.get_viewport().msaa_3d
	_lens.global_transform = cam.global_transform
	_lens.keep_aspect = cam.keep_aspect
	_lens.fov = cam.fov
	_lens.near = cam.near
	_lens.far = cam.far
	_lens.h_offset = cam.h_offset
	_lens.v_offset = cam.v_offset
	_lens.attributes = cam.attributes
	_lens.environment = cam.environment
	_lens.current = true
	render_target_update_mode = SubViewport.UPDATE_ONCE


func let_go() -> void:
	for view in _was:
		if is_instance_valid(view):
			PictureLayers.put(view, _was[view])
	_was.clear()
	render_target_update_mode = SubViewport.UPDATE_DISABLED
