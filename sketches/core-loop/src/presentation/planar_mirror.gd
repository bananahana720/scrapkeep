extends Node3D
## Budget-guarded, frustum- and hysteresis-culled real-time planar reflection rig.
## Keeps at most ONE half-resolution SubViewport + reflected Camera3D active across the whole
## session, shared across ponds, pit brine pools, camp rain puddles, and flooded concrete floors.
## Creates zero Light3D nodes and shuts off completely off-screen, outside hysteresis range, or on low preset.

const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")

const SHOW_RANGE_M := 110.0
const HIDE_RANGE_M := 130.0
const SWITCH_BONUS_M := 12.0
const MIRROR_SHARE := 0.5
## Dedicated unused 1-based visual layer bit so water meshes never reflect themselves.
const DEFAULT_MIRROR_LAYER := 15
const FADE_IN_S := 0.25
const FADE_OUT_S := 0.20
const MIN_CAMERA_ABOVE_M := 0.05
const BOX_HEIGHT_M := 0.2

const GLOBAL_TEX := &"planar_mirror_tex"
const GLOBAL_ACTIVE := &"planar_mirror_active"
const GLOBAL_VP := &"planar_mirror_vp"
const GLOBAL_BOX := &"planar_mirror_box"
const LOCAL_UNIFORMS := ["planar_mirror_tex", "planar_mirror_active", "planar_mirror_vp", "planar_mirror_box"]

static var _instance: Node3D
static var _surfaces: Dictionary = {}
static var _owner_ids: Dictionary = {}
static var _active_surface_id := ""
static var _focus_override := Callable()

var _ctx
var _player
var _view: SubViewport
var _eye: Camera3D
var _active_id := ""
var _active_fade := 0.0
var _last_vp := Projection.IDENTITY
var _last_box := Vector4.ZERO
var _globals_dirty := true
var _published_tex: Texture2D
var _published_active := -1.0
var _published_vp := Projection.IDENTITY
var _published_box := Vector4.ZERO


func _ready() -> void:
	name = "PlanarMirror"
	process_priority = 1000
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_ensure_rig()


func _enter_tree() -> void:
	_instance = self


func _exit_tree() -> void:
	if _instance == self:
		_instance = null
	_active_id = ""
	_active_surface_id = ""
	_active_fade = 0.0
	_published_tex = null
	_published_active = -1.0
	_clear_globals()
	_clear_material_uniforms()


func setup(ctx_ref) -> void:
	_ctx = ctx_ref
	_player = ctx_ref.player if ctx_ref != null else null
	_ensure_rig()


func bind(player) -> void:
	_player = player
	_ensure_rig()


func viewport() -> SubViewport:
	_ensure_rig()
	return _view


func reflection_camera() -> Camera3D:
	_ensure_rig()
	return _eye


func active_blend() -> float:
	return _active_fade


func reflected_vp() -> Projection:
	return _last_vp


func active_box() -> Vector4:
	return _last_box


## Converts a 1-based visual layer index (1..20) or pre-shifted mask into a Godot layers bitmask.
static func layer_mask_for(layer_bit: int) -> int:
	if layer_bit <= 0:
		return 1 << (DEFAULT_MIRROR_LAYER - 1)
	if layer_bit <= 20:
		return 1 << (layer_bit - 1)
	return layer_bit


## Registers a planar reflective surface owned by `owner`. Cleans up automatically on `owner.tree_exiting`.
## spec keys: id (String), plane_y (float), box (Rect2), materials (Array[ShaderMaterial]),
## mirror_layer_bit (int, optional), exclude_nodes (Array, optional), surface_node (Node3D, optional).
static func register_surface(surface_owner: Node3D, spec: Dictionary) -> void:
	if surface_owner == null or not is_instance_valid(surface_owner):
		return
	var id := String(spec.get("id", ""))
	if id.is_empty():
		return
	var owner_id := surface_owner.get_instance_id()
	var layer_bit := int(spec.get("mirror_layer_bit", DEFAULT_MIRROR_LAYER))
	var exclude_mask := layer_mask_for(layer_bit)
	var materials: Array[ShaderMaterial] = []
	for item in spec.get("materials", []):
		if item is ShaderMaterial:
			materials.append(item)
	var exclude_nodes: Array[WeakRef] = []
	for node in spec.get("exclude_nodes", []):
		if node is VisualInstance3D and is_instance_valid(node):
			node.layers = exclude_mask
			exclude_nodes.append(weakref(node))
	var surface_node: Node3D = spec.get("surface_node", null) as Node3D
	var surface_ref: WeakRef = null
	if surface_node != null:
		surface_ref = weakref(surface_node)
	var existing: Dictionary = _surfaces.get(id, {})
	var was_in_range := bool(existing.get("in_range", false))
	_surfaces[id] = {
		"id": id,
		"owner": weakref(surface_owner),
		"owner_id": owner_id,
		"plane_y": float(spec.get("plane_y", 0.0)),
		"box": spec.get("box", Rect2()) as Rect2,
		"materials": materials,
		"local_params": _local_param_map(materials),
		"mirror_layer_bit": layer_bit,
		"exclude_nodes": exclude_nodes,
		"surface_node": surface_ref,
		"in_range": was_in_range,
		"distance_m": INF,
	}
	var first_for_owner := not _owner_ids.has(owner_id)
	var owned: Array = _owner_ids.get(owner_id, [])
	if not owned.has(id):
		owned.append(id)
	_owner_ids[owner_id] = owned
	if first_for_owner:
		var on_exit := unregister_owner.bind(owner_id)
		if not surface_owner.tree_exiting.is_connected(on_exit):
			surface_owner.tree_exiting.connect(on_exit, CONNECT_ONE_SHOT)


static func unregister_surface(id: String) -> void:
	if not _surfaces.has(id):
		return
	var entry: Dictionary = _surfaces[id]
	var owner_id := int(entry.get("owner_id", 0))
	_surfaces.erase(id)
	if _owner_ids.has(owner_id):
		var owned: Array = _owner_ids[owner_id]
		owned.erase(id)
		if owned.is_empty():
			_owner_ids.erase(owner_id)
	if _active_surface_id == id:
		_active_surface_id = ""
	if is_instance_valid(_instance) and _instance._active_id == id:
		_instance._deactivate_immediately()


static func unregister_owner(owner_id: int) -> void:
	if not _owner_ids.has(owner_id):
		return
	var owned: Array = _owner_ids[owner_id].duplicate()
	_owner_ids.erase(owner_id)
	for id: String in owned:
		if _surfaces.has(id):
			_surfaces.erase(id)
		if _active_surface_id == id:
			_active_surface_id = ""
		if is_instance_valid(_instance) and _instance._active_id == id:
			_instance._deactivate_immediately()


static func active_surface_id() -> String:
	return _active_surface_id


static func registered_surface_ids() -> Array[String]:
	var out: Array[String] = []
	for key in _surfaces.keys():
		out.append(String(key))
	out.sort()
	return out


## Registers an optional world-space focus provider for cutscenes whose camera is away from PlayerBall.
static func set_focus_override(provider: Callable) -> void:
	_focus_override = provider


## Mirrors a camera Transform3D across horizontal Plane(Vector3.UP, plane_y).
## Reflects origin y' = 2*plane_y - y and preserves right-handed basis (det > 0) by flipping X;
## shaders match horizontal mirror orientation identically to still_lake_water.gdshader.
static func reflected_camera_transform(cam_xform: Transform3D, plane_y: float) -> Transform3D:
	var rx := cam_xform.basis.x
	var ry := cam_xform.basis.y
	var rz := cam_xform.basis.z
	var mirror_x := Vector3(-rx.x, rx.y, -rx.z)
	var mirror_y := Vector3(ry.x, -ry.y, ry.z)
	var mirror_z := Vector3(rz.x, -rz.y, rz.z)
	var origin := Vector3(cam_xform.origin.x, 2.0 * plane_y - cam_xform.origin.y, cam_xform.origin.z)
	return Transform3D(Basis(mirror_x, mirror_y, mirror_z), origin)


## Evaluates spatial hysteresis (SHOW_RANGE_M / HIDE_RANGE_M) and frustum visibility for a surface.
## Mutates `surface_state["in_range"]` and `surface_state["distance_m"]` to prevent boundary flicker.
static func evaluate_visibility(surface_state: Dictionary, ball_pos: Vector3, in_frustum: bool) -> bool:
	var box: Rect2 = surface_state.get("box", Rect2())
	var flat := Vector2(ball_pos.x, ball_pos.z)
	var nearest := flat.clamp(box.position, box.end)
	var plane_y := float(surface_state.get("plane_y", ball_pos.y))
	var dist := Vector3(flat.x - nearest.x, ball_pos.y - plane_y, flat.y - nearest.y).length()
	var was_in_range := bool(surface_state.get("in_range", false))
	var in_range := dist <= HIDE_RANGE_M if was_in_range else dist <= SHOW_RANGE_M
	surface_state["in_range"] = in_range
	surface_state["distance_m"] = dist
	return in_range and in_frustum


static func reset_for_tests() -> void:
	if is_instance_valid(_instance):
		_instance._deactivate_immediately()
	_instance = null
	_surfaces.clear()
	_owner_ids.clear()
	_active_surface_id = ""
	_focus_override = Callable()
	_clear_globals()


func _process(delta: float) -> void:
	var lens := get_viewport().get_camera_3d() if get_viewport() != null else null
	step(delta, lens)


## Advances visibility selection, reflection camera alignment, and shader uniform publication.
func step(delta: float, lens: Camera3D = null) -> void:
	_ensure_rig()
	_prune_gone_owners()
	if GraphicsPreset.current == "low" or lens == null or _surfaces.is_empty():
		_deactivate_immediately()
		return
	var cam_xform := lens.get_global_transform_interpolated() if lens.is_inside_tree() else lens.global_transform
	var ball_pos := _focus_position(cam_xform.origin)
	var best_id := ""
	var best_score := INF
	var ids := registered_surface_ids()
	for id: String in ids:
		var entry: Dictionary = _surfaces[id]
		var host := entry["owner"].get_ref() as Node3D
		if host == null:
			continue
		var snode_ref = entry.get("surface_node")
		var snode: Node3D = null
		if snode_ref != null:
			snode = snode_ref.get_ref() as Node3D
		var node_visible := snode.is_visible_in_tree() if snode != null else host.is_visible_in_tree()
		if snode != null and snode.is_inside_tree():
			entry["plane_y"] = snode.global_position.y
		var plane_y := float(entry["plane_y"])
		var above := cam_xform.origin.y > plane_y + MIN_CAMERA_ABOVE_M
		var in_frustum := node_visible and above and _box_in_frustum(lens, entry["box"] as Rect2, plane_y)
		if not evaluate_visibility(entry, ball_pos, in_frustum):
			continue
		var score := float(entry["distance_m"]) - (SWITCH_BONUS_M if id == _active_id else 0.0)
		if best_id.is_empty() or score < best_score - 0.001 or (absf(score - best_score) <= 0.001 and id == _active_id):
			best_id = id
			best_score = score
	if best_id.is_empty():
		_active_id = ""
		_active_surface_id = ""
		_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_active_fade = move_toward(_active_fade, 0.0, maxf(delta, 0.0) / FADE_OUT_S)
		var fade_tex: Texture2D = null
		if _active_fade > 0.0:
			fade_tex = _view.get_texture()
		_publish_uniforms(fade_tex, _active_fade, _last_vp, _last_box)
		return
	if best_id != _active_id:
		if not _active_id.is_empty():
			_active_fade = 0.0
		_active_id = best_id
		_active_surface_id = best_id
	var active_entry: Dictionary = _surfaces[_active_id]
	var active_plane_y := float(active_entry["plane_y"])
	var active_rect: Rect2 = active_entry["box"]
	_sync_camera(lens, cam_xform, active_plane_y, int(active_entry["mirror_layer_bit"]))
	_sync_viewport_size()
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_active_fade = move_toward(_active_fade, 1.0, maxf(delta, 0.0) / FADE_IN_S)
	var refl_xform := _eye.global_transform if _eye.is_inside_tree() else reflected_camera_transform(cam_xform, active_plane_y)
	var proj := _eye.get_camera_projection() if _eye.is_inside_tree() else _fallback_projection(lens)
	_last_vp = proj * Projection(refl_xform.affine_inverse())
	_last_box = Vector4(active_rect.position.x, active_rect.position.y, active_rect.end.x, active_rect.end.y)
	_publish_uniforms(_view.get_texture(), _active_fade, _last_vp, _last_box)


func _ensure_rig() -> void:
	if _view != null and is_instance_valid(_view):
		return
	_view = SubViewport.new()
	_view.name = "PlanarMirrorViewport"
	_view.own_world_3d = false
	_view.use_hdr_2d = true
	_view.msaa_3d = Viewport.MSAA_DISABLED
	_view.positional_shadow_atlas_size = 0
	_view.gui_disable_input = true
	_view.handle_input_locally = false
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_view.size = Vector2i(640, 360)
	add_child(_view)
	_eye = Camera3D.new()
	_eye.name = "PlanarMirrorCamera"
	_eye.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_eye.cull_mask = 0xFFFFF & ~layer_mask_for(DEFAULT_MIRROR_LAYER)
	_view.add_child(_eye)
	_eye.current = true


func _sync_camera(lens: Camera3D, cam_xform: Transform3D, plane_y: float, layer_bit: int) -> void:
	var mirrored := reflected_camera_transform(cam_xform, plane_y)
	if _eye.is_inside_tree():
		_eye.global_transform = mirrored
	else:
		_eye.transform = mirrored
	if _eye.fov != lens.fov:
		_eye.fov = lens.fov
	if _eye.near != lens.near:
		_eye.near = lens.near
	if _eye.far != lens.far:
		_eye.far = lens.far
	if _eye.h_offset != -lens.h_offset:
		_eye.h_offset = -lens.h_offset
	if _eye.v_offset != lens.v_offset:
		_eye.v_offset = lens.v_offset
	if _eye.keep_aspect != lens.keep_aspect:
		_eye.keep_aspect = lens.keep_aspect
	if _eye.environment != lens.environment:
		_eye.environment = lens.environment
	var mask := lens.cull_mask & ~layer_mask_for(layer_bit)
	if _eye.cull_mask != mask:
		_eye.cull_mask = mask


func _sync_viewport_size() -> void:
	var host := get_viewport()
	if host == null:
		return
	var rect_size := host.get_visible_rect().size
	if rect_size.x < 4.0 or rect_size.y < 4.0:
		return
	var want := Vector2i(maxi(2, int(rect_size.x * MIRROR_SHARE)), maxi(2, int(rect_size.y * MIRROR_SHARE)))
	if _view.size != want:
		_view.size = want


func _focus_position(fallback: Vector3) -> Vector3:
	if _focus_override.is_valid():
		return _focus_override.call() as Vector3
	var player = _player
	if (player == null or not is_instance_valid(player)) and _ctx != null:
		player = _ctx.player
	if player != null and is_instance_valid(player) and player.has_method("shown_position"):
		return player.shown_position()
	return fallback


func _deactivate_immediately() -> void:
	_active_id = ""
	_active_surface_id = ""
	_active_fade = 0.0
	if _view != null and is_instance_valid(_view):
		_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_publish_uniforms(null, 0.0, Projection.IDENTITY, Vector4.ZERO)


func _publish_uniforms(tex: Texture2D, active: float, vp: Projection, box: Vector4) -> void:
	if _globals_dirty or _published_tex != tex:
		_published_tex = tex
		_set_global_safe(GLOBAL_TEX, tex)
	if _globals_dirty or not is_equal_approx(_published_active, active):
		_published_active = active
		_set_global_safe(GLOBAL_ACTIVE, active)
	if _globals_dirty or _published_vp != vp:
		_published_vp = vp
		_set_global_safe(GLOBAL_VP, vp)
	if _globals_dirty or _published_box != box:
		_published_box = box
		_set_global_safe(GLOBAL_BOX, box)
	_globals_dirty = false
	for id: String in _surfaces:
		var entry: Dictionary = _surfaces[id]
		var is_active := id == _active_id and active > 0.0
		var local_map: Dictionary = entry.get("local_params", {})
		for mat: ShaderMaterial in entry.get("materials", []):
			if mat == null or not is_instance_valid(mat):
				continue
			var names: Array = local_map.get(mat.get_instance_id(), [])
			if names.is_empty():
				continue
			if "planar_mirror_active" in names:
				mat.set_shader_parameter("planar_mirror_active", active if is_active else 0.0)
			if "planar_mirror_tex" in names:
				var mat_tex: Texture2D = null
				if is_active:
					mat_tex = tex
				mat.set_shader_parameter("planar_mirror_tex", mat_tex)
			if "planar_mirror_vp" in names:
				mat.set_shader_parameter("planar_mirror_vp", vp if is_active else Projection.IDENTITY)
			if "planar_mirror_box" in names:
				mat.set_shader_parameter("planar_mirror_box", box if is_active else Vector4.ZERO)


func _clear_material_uniforms() -> void:
	for id: String in _surfaces:
		var entry: Dictionary = _surfaces[id]
		var local_map: Dictionary = entry.get("local_params", {})
		for mat: ShaderMaterial in entry.get("materials", []):
			if mat == null or not is_instance_valid(mat):
				continue
			var names: Array = local_map.get(mat.get_instance_id(), [])
			if "planar_mirror_active" in names:
				mat.set_shader_parameter("planar_mirror_active", 0.0)
			if "planar_mirror_tex" in names:
				mat.set_shader_parameter("planar_mirror_tex", null)


static func _prune_gone_owners() -> void:
	var dead_owners: Array[int] = []
	for id: String in _surfaces.keys():
		var entry: Dictionary = _surfaces[id]
		if entry["owner"].get_ref() == null:
			var oid := int(entry["owner_id"])
			if not dead_owners.has(oid):
				dead_owners.append(oid)
	for oid: int in dead_owners:
		unregister_owner(oid)


static func _box_in_frustum(lens: Camera3D, box: Rect2, plane_y: float) -> bool:
	if not lens.is_inside_tree():
		return false
	var water := AABB(Vector3(box.position.x, plane_y - 0.1, box.position.y),
		Vector3(maxf(box.size.x, 0.1), BOX_HEIGHT_M, maxf(box.size.y, 0.1)))
	for side: Plane in lens.get_frustum():
		if side.distance_to(water.get_support(-side.normal)) > 0.0:
			return false
	return true


static func _fallback_projection(lens: Camera3D) -> Projection:
	return Projection.create_perspective(lens.fov, 16.0 / 9.0, lens.near, lens.far)


static func _local_param_map(materials: Array[ShaderMaterial]) -> Dictionary:
	var out := {}
	for mat in materials:
		if mat == null or not is_instance_valid(mat) or mat.shader == null:
			continue
		var found: Array[String] = []
		for row: Dictionary in RenderingServer.get_shader_parameter_list(mat.shader.get_rid()):
			var pname := String(row.get("name", ""))
			if pname in LOCAL_UNIFORMS:
				found.append(pname)
		out[mat.get_instance_id()] = found
	return out


static func _clear_globals() -> void:
	_set_global_safe(GLOBAL_ACTIVE, 0.0)
	_set_global_safe(GLOBAL_TEX, null)
	_set_global_safe(GLOBAL_VP, Projection.IDENTITY)
	_set_global_safe(GLOBAL_BOX, Vector4.ZERO)


static func _set_global_safe(param: StringName, value: Variant) -> void:
	if ProjectSettings.has_setting("shader_globals/%s" % String(param)):
		RenderingServer.global_shader_parameter_set(param, value)
