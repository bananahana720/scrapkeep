extends SubViewport

# A few things of the world seen alone, through the lens the player looks through. For a picture that stands
# still: it draws once each time it is asked.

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
		view.layers |= LAYER


func views() -> Array:
	return _was.keys()


func draw_through(cam: Camera3D, frame: Vector2i) -> void:
	if _was.is_empty() or not is_inside_tree():
		return
	size = frame
	var src := cam.get_viewport()
	if src != null:
		msaa_3d = src.msaa_3d
		var src_temporal := src.use_taa or src.scaling_3d_mode == Viewport.SCALING_3D_MODE_FSR2
		screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if (src.msaa_3d == Viewport.MSAA_DISABLED and src_temporal) else src.screen_space_aa
		use_debanding = src.use_debanding
	use_taa = false
	scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	scaling_3d_scale = 1.0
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
			view.layers = _was[view]
	_was.clear()
	render_target_update_mode = SubViewport.UPDATE_DISABLED
