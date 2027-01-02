extends RefCounted

const DEFAULT_QUALITY: int = 2
const DEFAULT_DEPTH_SCALE: float = 1.0
const DEFAULT_SUN_DIR: Vector3 = Vector3(0.47, 0.59, -0.66)

const ARCHETYPES: Dictionary = {
	"salvage_riveted_plate": "res://assets/materials/pbr_pom/salvage_riveted_plate.tres",
	"board_poured_concrete": "res://assets/materials/pbr_pom/board_poured_concrete.tres",
	"canyon_sandstone_strata": "res://assets/materials/pbr_pom/canyon_sandstone_strata.tres",
	"kiln_industrial_brick": "res://assets/materials/pbr_pom/kiln_industrial_brick.tres",
	"quarry_cobble_paving": "res://assets/materials/pbr_pom/quarry_cobble_paving.tres",
}

const TIER_QUALITY: Dictionary = {
	"high": 2,
	"target": 2,
	"medium": 1,
	"low": 0,
}

const TIER_DEPTH_SCALE: Dictionary = {
	"high": 1.0,
	"target": 1.0,
	"medium": 0.85,
	"low": 0.0,
}

static var _cache: Dictionary[String, ShaderMaterial] = {}
static var _viewport_ref: WeakRef = null
static var _pre_draw_connected: bool = false


static func ids() -> Array[String]:
	var out: Array[String] = []
	for key: Variant in ARCHETYPES.keys():
		out.append(String(key))
	return out


static func material(id: String) -> ShaderMaterial:
	if not ARCHETYPES.has(id):
		return null
	if _cache.has(id):
		return _cache[id]
	var path: String = String(ARCHETYPES[id])
	if not ResourceLoader.exists(path):
		return null
	var loaded: Resource = ResourceLoader.load(path, "ShaderMaterial")
	if not (loaded is ShaderMaterial):
		return null
	var mat: ShaderMaterial = loaded
	_cache[id] = mat
	return mat


static func apply_tier(tier: String) -> void:
	var key: String = tier.strip_edges().to_lower()
	var quality: int = int(TIER_QUALITY.get(key, DEFAULT_QUALITY))
	var depth_scale: float = float(TIER_DEPTH_SCALE.get(key, DEFAULT_DEPTH_SCALE))
	RenderingServer.global_shader_parameter_set(&"pom_quality", quality)
	set_depth_scale(depth_scale)


static func set_depth_scale(scale: float) -> void:
	var safe_scale: float = 0.0 if is_nan(scale) else clampf(scale, 0.0, 2.0)
	RenderingServer.global_shader_parameter_set(&"pom_depth_scale", safe_scale)


static func sync_sun(toward_sun: Vector3) -> void:
	var dir: Vector3 = toward_sun.normalized() if toward_sun.length_squared() > 0.0001 else DEFAULT_SUN_DIR.normalized()
	RenderingServer.global_shader_parameter_set(&"pom_sun_dir", dir)


static func sync_camera(world_pos: Vector3) -> void:
	RenderingServer.global_shader_parameter_set(&"pom_cam_pos", Vector4(world_pos.x, world_pos.y, world_pos.z, 1.0))


static func bind_viewport(viewport: Viewport) -> void:
	if viewport == null:
		return
	if viewport is SubViewport and _has_live_main_viewport():
		return
	_viewport_ref = weakref(viewport)
	if not _pre_draw_connected:
		if not RenderingServer.frame_pre_draw.is_connected(_on_frame_pre_draw):
			var err: int = RenderingServer.frame_pre_draw.connect(_on_frame_pre_draw)
			_pre_draw_connected = err == OK
		else:
			_pre_draw_connected = true
	_on_frame_pre_draw()


static func _has_live_main_viewport() -> bool:
	if _viewport_ref == null:
		return false
	var ref_obj: Variant = _viewport_ref.get_ref()
	if not (ref_obj is Viewport) or not is_instance_valid(ref_obj):
		return false
	return not (ref_obj is SubViewport)


static func _camera_of_viewport(vp: Viewport) -> Camera3D:
	if vp == null or not is_instance_valid(vp):
		return null
	if vp is SubViewport:
		var svp: SubViewport = vp
		if svp.render_target_update_mode == SubViewport.UPDATE_DISABLED:
			return null
	var cam: Camera3D = vp.get_camera_3d()
	if cam != null and is_instance_valid(cam) and cam.is_inside_tree():
		return cam
	return null


static func _on_frame_pre_draw() -> void:
	var cam: Camera3D = null
	if _viewport_ref != null:
		var ref_obj: Variant = _viewport_ref.get_ref()
		if ref_obj is Viewport and is_instance_valid(ref_obj):
			var bound_vp: Viewport = ref_obj
			cam = _camera_of_viewport(bound_vp)
		else:
			_viewport_ref = null
	if cam == null:
		var main_loop: MainLoop = Engine.get_main_loop()
		if main_loop is SceneTree:
			var tree: SceneTree = main_loop
			if tree.root != null and is_instance_valid(tree.root):
				cam = _camera_of_viewport(tree.root)
	if cam != null:
		sync_camera(cam.global_position)
		return
	RenderingServer.global_shader_parameter_set(&"pom_cam_pos", Vector4.ZERO)


static func warm_materials() -> Array[Material]:
	var out: Array[Material] = []
	for id: String in ids():
		var mat: ShaderMaterial = material(id)
		if mat != null:
			out.append(mat)
	return out


static func reset_for_tests() -> void:
	_cache.clear()
	_viewport_ref = null
	if _pre_draw_connected:
		if RenderingServer.frame_pre_draw.is_connected(_on_frame_pre_draw):
			RenderingServer.frame_pre_draw.disconnect(_on_frame_pre_draw)
		_pre_draw_connected = false
	RenderingServer.global_shader_parameter_set(&"pom_quality", DEFAULT_QUALITY)
	RenderingServer.global_shader_parameter_set(&"pom_depth_scale", DEFAULT_DEPTH_SCALE)
	RenderingServer.global_shader_parameter_set(&"pom_sun_dir", DEFAULT_SUN_DIR.normalized())
	RenderingServer.global_shader_parameter_set(&"pom_cam_pos", Vector4.ZERO)


static func _reset() -> void:
	reset_for_tests()
