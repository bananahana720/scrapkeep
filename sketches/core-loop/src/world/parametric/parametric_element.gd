@tool
class_name ParametricElement
extends Node3D

## Modular setpiece or combat cover piece resolved by ParametricArena.
## Pass 1 measures local VisualInstance3D AABBs, simplified CollisionShape3D bounds,
## macro face descriptors for procedural micro-greebling, and named snap sockets.

enum Role {
	CENTER_FOCAL = 0,
	PERIMETER_RING = 1,
	INTERIOR_COVER = 2,
}

enum GroundSnap {
	NONE = 0,
	FLOOR_PLANE = 1,
	RAYCAST_OR_FLOOR = 2,
}

enum GreebleStyle {
	ARMOR_BULKHEAD = 0,
	CONDUIT_MACHINERY = 1,
	RIBBED_BUTTRESS = 2,
}

const MAX_EXTRUSION_HARD_CAP := 0.12
const BASE_SCALE_META := &"parametric_base_scale"
const GREEBLE_META := &"parametric_greeble"
const SOCKET_PREFIX := "Socket_"
const GREEBLE_SOCKET_PREFIX := "GreebleSocket_"

@export var role: Role = Role.INTERIOR_COVER:
	set(val):
		role = val
		_notify_arena()

@export_range(0.5, 24.0, 0.1) var clearance_radius: float = 2.2:
	set(val):
		clearance_radius = maxf(val, 0.1)
		_notify_arena()

@export var ground_snap: GroundSnap = GroundSnap.RAYCAST_OR_FLOOR:
	set(val):
		ground_snap = val
		_notify_arena()

@export_range(0.0, 0.25, 0.01) var sink_margin: float = 0.03:
	set(val):
		sink_margin = maxf(val, 0.0)
		_notify_arena()

@export_range(0.0, 1.0, 0.02) var radial_fraction_min: float = 0.42:
	set(val):
		radial_fraction_min = clampf(val, 0.0, 1.0)
		_notify_arena()

@export_range(0.0, 1.0, 0.02) var radial_fraction_max: float = 0.74:
	set(val):
		radial_fraction_max = clampf(val, 0.0, 1.0)
		_notify_arena()

@export var face_center: bool = true:
	set(val):
		face_center = val
		_notify_arena()

@export_range(0.0, 180.0, 1.0) var yaw_jitter_deg: float = 16.0:
	set(val):
		yaw_jitter_deg = clampf(val, 0.0, 180.0)
		_notify_arena()

@export var snap_sockets: Dictionary = {}
@export var attach_to_socket: String = ""

@export var enable_greebles: bool = true:
	set(val):
		enable_greebles = val
		_notify_arena()

@export_range(0.0, 0.12, 0.005) var max_greeble_extrusion: float = 0.10:
	set(val):
		max_greeble_extrusion = clampf(val, 0.0, MAX_EXTRUSION_HARD_CAP)
		_notify_arena()

@export_range(0.0, 2.0, 0.1) var greeble_density: float = 1.0:
	set(val):
		greeble_density = clampf(val, 0.0, 2.0)
		_notify_arena()

@export var greeble_style: GreebleStyle = GreebleStyle.ARMOR_BULKHEAD:
	set(val):
		greeble_style = val
		_notify_arena()

var _local_aabb: AABB = AABB()
var _has_visual: bool = false
var _collider_aabb: AABB = AABB()
var _has_collider: bool = false
var _body_rids: Array[RID] = []
var _resolved_sockets: Dictionary = {}
var _greeble_sockets: Array[Dictionary] = []
var _macro_surfaces: Array[Dictionary] = []
var _macro_radius_xz: float = 0.0
var _effective_clearance: float = 0.5
var _base_scale: Vector3 = Vector3.ONE
var _base_scale_captured: bool = false


func _ready() -> void:
	if not _base_scale_captured:
		_capture_base_scale()


func _capture_base_scale() -> void:
	if has_meta(BASE_SCALE_META):
		var saved: Variant = get_meta(BASE_SCALE_META)
		if saved is Vector3:
			var saved_vec: Vector3 = saved
			_base_scale = saved_vec
			_base_scale_captured = true
			return
	_base_scale = scale
	set_meta(BASE_SCALE_META, _base_scale)
	_base_scale_captured = true


func _notify_arena() -> void:
	if not Engine.is_editor_hint() or not is_inside_tree():
		return
	var parent_node: Node = get_parent()
	if parent_node != null and parent_node.has_method("request_editor_solve"):
		parent_node.call("request_editor_solve")


func measure_local_bounds() -> Dictionary:
	if not _base_scale_captured:
		_capture_base_scale()
	scale = _base_scale

	_has_visual = false
	_local_aabb = AABB()
	_has_collider = false
	_collider_aabb = AABB()
	_body_rids.clear()
	_resolved_sockets.clear()
	_greeble_sockets.clear()
	_macro_surfaces.clear()

	for key: Variant in snap_sockets.keys():
		var skey: String = str(key)
		var sval: Variant = snap_sockets[key]
		if sval is Transform3D:
			var sval_xf: Transform3D = sval
			_resolved_sockets[skey] = sval_xf

	_walk_descendants(self, Transform3D.IDENTITY)

	var pad: float = clamped_extrusion() if enable_greebles else 0.0
	if not _has_visual:
		_local_aabb = AABB(Vector3(-0.5, 0.0, -0.5), Vector3(1.0, 1.0, 1.0))

	_recompute_radii(pad)

	return {
		"name": String(name),
		"role": int(role),
		"local_aabb": _local_aabb,
		"has_collider": _has_collider,
		"collider_aabb": _collider_aabb,
		"macro_radius_xz": _macro_radius_xz,
		"effective_clearance": _effective_clearance,
		"socket_count": _resolved_sockets.size(),
		"greeble_socket_count": _greeble_sockets.size(),
		"surface_count": _macro_surfaces.size(),
	}


func _walk_descendants(node: Node, parent_rel: Transform3D) -> void:
	for child: Node in node.get_children():
		if bool(child.get_meta(GREEBLE_META, false)):
			continue
		var rel: Transform3D = parent_rel
		if child is Node3D:
			rel = parent_rel * (child as Node3D).transform

		if child is Marker3D:
			var mname: String = String(child.name)
			if mname.begins_with(SOCKET_PREFIX):
				_resolved_sockets[mname] = rel
			elif mname.begins_with(GREEBLE_SOCKET_PREFIX):
				_greeble_sockets.append({
					"name": mname,
					"local_transform": rel,
					"local_normal": (rel.basis * Vector3.BACK).normalized(),
				})
		elif child is CollisionObject3D:
			var body_obj: CollisionObject3D = child as CollisionObject3D
			var rid: RID = body_obj.get_rid()
			if rid.is_valid():
				_body_rids.append(rid)
		elif child is CollisionShape3D:
			var cshape: CollisionShape3D = child as CollisionShape3D
			if cshape.shape != null:
				var shape_aabb: AABB = _shape_local_aabb(cshape.shape)
				_merge_collider_box(shape_aabb, rel)
		elif child is VisualInstance3D:
			var vis: VisualInstance3D = child as VisualInstance3D
			var vis_aabb: AABB = vis.get_aabb()
			_merge_visual_box(vis_aabb, rel)
			if child is MeshInstance3D:
				_record_macro_surface(child as MeshInstance3D, rel)

		_walk_descendants(child, rel)


func _merge_visual_box(box: AABB, xf: Transform3D) -> void:
	for i in range(8):
		var corner: Vector3 = xf * box.get_endpoint(i)
		if not _has_visual:
			_local_aabb = AABB(corner, Vector3.ZERO)
			_has_visual = true
		else:
			_local_aabb = _local_aabb.expand(corner)


func _merge_collider_box(box: AABB, xf: Transform3D) -> void:
	for i in range(8):
		var corner: Vector3 = xf * box.get_endpoint(i)
		if not _has_collider:
			_collider_aabb = AABB(corner, Vector3.ZERO)
			_has_collider = true
		else:
			_collider_aabb = _collider_aabb.expand(corner)


func _shape_local_aabb(shape: Shape3D) -> AABB:
	if shape is BoxShape3D:
		var sz: Vector3 = (shape as BoxShape3D).size
		return AABB(-sz * 0.5, sz)
	if shape is CylinderShape3D:
		var cyl: CylinderShape3D = shape as CylinderShape3D
		return AABB(Vector3(-cyl.radius, -cyl.height * 0.5, -cyl.radius), Vector3(cyl.radius * 2.0, cyl.height, cyl.radius * 2.0))
	if shape is CapsuleShape3D:
		var cap: CapsuleShape3D = shape as CapsuleShape3D
		return AABB(Vector3(-cap.radius, -cap.height * 0.5, -cap.radius), Vector3(cap.radius * 2.0, cap.height, cap.radius * 2.0))
	if shape is SphereShape3D:
		var r: float = (shape as SphereShape3D).radius
		return AABB(Vector3(-r, -r, -r), Vector3(r * 2.0, r * 2.0, r * 2.0))
	if shape is ConvexPolygonShape3D:
		var pts: PackedVector3Array = (shape as ConvexPolygonShape3D).points
		if pts.is_empty():
			return AABB()
		var box: AABB = AABB(pts[0], Vector3.ZERO)
		for pt: Vector3 in pts:
			box = box.expand(pt)
		return box
	return AABB()


func _record_macro_surface(mi: MeshInstance3D, rel: Transform3D) -> void:
	if mi.mesh == null:
		return
	if mi.mesh is BoxMesh:
		var bm: BoxMesh = mi.mesh as BoxMesh
		_macro_surfaces.append({
			"kind": "box",
			"name": String(mi.name),
			"local_transform": rel,
			"size": bm.size,
		})
	elif mi.mesh is CylinderMesh:
		var cm: CylinderMesh = mi.mesh as CylinderMesh
		_macro_surfaces.append({
			"kind": "cylinder",
			"name": String(mi.name),
			"local_transform": rel,
			"top_radius": cm.top_radius,
			"bottom_radius": cm.bottom_radius,
			"height": cm.height,
		})


func _recompute_radii(extrusion_pad: float) -> void:
	var sa: AABB = scaled_local_aabb()
	var max_r: float = 0.0
	for i in range(8):
		var c: Vector3 = sa.get_endpoint(i)
		var d: float = Vector2(c.x, c.z).length()
		if d > max_r:
			max_r = d
	_macro_radius_xz = max_r + extrusion_pad
	_effective_clearance = maxf(clearance_radius, _macro_radius_xz)


func base_scale() -> Vector3:
	if not _base_scale_captured:
		_capture_base_scale()
	return _base_scale


func clamped_extrusion() -> float:
	return clampf(max_greeble_extrusion, 0.0, MAX_EXTRUSION_HARD_CAP)


func measured_aabb() -> AABB:
	return _local_aabb


func scaled_local_aabb() -> AABB:
	var p0: Vector3 = _local_aabb.position * scale
	var p1: Vector3 = _local_aabb.end * scale
	var lo: Vector3 = Vector3(minf(p0.x, p1.x), minf(p0.y, p1.y), minf(p0.z, p1.z))
	var hi: Vector3 = Vector3(maxf(p0.x, p1.x), maxf(p0.y, p1.y), maxf(p0.z, p1.z))
	return AABB(lo, hi - lo)


func world_visual_aabb() -> AABB:
	var box: AABB = AABB()
	var started: bool = false
	for i in range(8):
		var pt: Vector3 = global_transform * _local_aabb.get_endpoint(i)
		if not started:
			box = AABB(pt, Vector3.ZERO)
			started = true
		else:
			box = box.expand(pt)
	return box


func effective_clearance_radius() -> float:
	var pad: float = clamped_extrusion() if enable_greebles else 0.0
	_recompute_radii(pad)
	return _effective_clearance


func owned_body_rids() -> Array[RID]:
	return _body_rids


func macro_surfaces() -> Array[Dictionary]:
	return _macro_surfaces


func greeble_sockets() -> Array[Dictionary]:
	return _greeble_sockets


func has_socket(socket_name: String) -> bool:
	return _resolved_sockets.has(socket_name)


func socket_local_transform(socket_name: String) -> Transform3D:
	if not _resolved_sockets.has(socket_name):
		return Transform3D.IDENTITY
	var raw: Variant = _resolved_sockets[socket_name]
	if raw is Transform3D:
		var out_xf: Transform3D = raw
		return out_xf
	return Transform3D.IDENTITY


func socket_world_transform(socket_name: String) -> Transform3D:
	return global_transform * socket_local_transform(socket_name)
