@tool
class_name ParametricArena
extends Node3D

## Deterministic @tool-enabled two-pass parametric layout solver for open-map setpieces
## and combat arenas.
##   Pass 1 (Bottom-Up): Measures local AABBs, collider RIDs, macro faces, and sockets.
##   Pass 2 (Top-Down): Resolves final Transform3Ds by priority
##     (CENTER_FOCAL -> PERIMETER_RING -> INTERIOR_COVER), enforcing non-overlapping
##     clearance envelopes, min_dash_corridor, ground snapping, and camera height caps,
##     then generates batched visual-only procedural micro-greebles.

const Greebler := preload("res://src/world/parametric/parametric_greebler.gd")
const GOLDEN_ANGLE := 2.39996322972865332

@export var arena_seed: int = 270927:
	set(val):
		arena_seed = val
		request_editor_solve()

@export_range(8.0, 120.0, 0.5) var arena_radius: float = 30.0:
	set(val):
		arena_radius = maxf(val, 8.0)
		request_editor_solve()

@export var use_box_bounds: bool = false:
	set(val):
		use_box_bounds = val
		request_editor_solve()

@export var arena_bounds: Vector2 = Vector2(60.0, 60.0):
	set(val):
		arena_bounds = Vector2(maxf(val.x, 12.0), maxf(val.y, 12.0))
		request_editor_solve()

@export_range(0.5, 16.0, 0.1) var min_dash_corridor: float = 3.4:
	set(val):
		min_dash_corridor = maxf(val, 0.5)
		request_editor_solve()

@export_range(0.8, 8.0, 0.1) var max_interior_height: float = 2.4:
	set(val):
		max_interior_height = maxf(val, 0.8)
		request_editor_solve()

@export var floor_y: float = 0.0:
	set(val):
		floor_y = val
		request_editor_solve()

@export_flags_3d_physics var ground_collision_mask: int = 1
@export var auto_solve_on_ready: bool = true
@export var auto_greeble: bool = true

var _editor_solve_pending: bool = false
var _ready_resnap_ticks: int = 0


func _ready() -> void:
	set_physics_process(false)
	if auto_solve_on_ready:
		var _report: Dictionary = solve()
		if not Engine.is_editor_hint():
			_ready_resnap_ticks = 2
			set_physics_process(true)


func _physics_process(_delta: float) -> void:
	if _ready_resnap_ticks <= 0:
		set_physics_process(false)
		return
	_ready_resnap_ticks -= 1
	if _ready_resnap_ticks == 0:
		set_physics_process(false)
		if auto_solve_on_ready and is_inside_tree():
			var _report: Dictionary = solve()


func request_editor_solve() -> void:
	if not Engine.is_editor_hint() or not is_inside_tree() or _editor_solve_pending:
		return
	_editor_solve_pending = true
	_run_deferred_solve.call_deferred()


func _run_deferred_solve() -> void:
	_editor_solve_pending = false
	if is_inside_tree():
		var _report: Dictionary = solve()


func collect_elements() -> Array[ParametricElement]:
	var found: Array[ParametricElement] = []
	for child: Node in get_children():
		if child is ParametricElement:
			found.append(child as ParametricElement)
	return found


func solve() -> Dictionary:
	Greebler.clear_arena_greebles(self)
	var elements: Array[ParametricElement] = collect_elements()
	var elem_by_name: Dictionary = {}
	var exclude_rids: Array[RID] = []

	# Pass 1 (Bottom-Up): measure local bounds, sockets, and collider RIDs.
	for elem: ParametricElement in elements:
		var _m: Dictionary = elem.measure_local_bounds()
		elem_by_name[String(elem.name)] = elem
		for rid: RID in elem.owned_body_rids():
			exclude_rids.append(rid)

	# Partition free elements vs socket-attached children.
	var center_free: Array[ParametricElement] = []
	var perimeter_free: Array[ParametricElement] = []
	var cover_free: Array[ParametricElement] = []
	var attached_children: Array[ParametricElement] = []

	for elem: ParametricElement in elements:
		if elem.attach_to_socket.strip_edges() != "":
			attached_children.append(elem)
		elif elem.role == ParametricElement.Role.CENTER_FOCAL:
			center_free.append(elem)
		elif elem.role == ParametricElement.Role.PERIMETER_RING:
			perimeter_free.append(elem)
		else:
			cover_free.append(elem)

	# Pass 2 (Top-Down): apply camera height caps first so clearance/ground math matches final scale.
	for elem: ParametricElement in elements:
		if elem.role == ParametricElement.Role.INTERIOR_COVER:
			_apply_interior_height_cap(elem)

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = int(arena_seed) ^ 0x5A17A9E
	var placed: Array[Dictionary] = []

	# Priority 1: CENTER_FOCAL
	_place_center_elements(center_free, attached_children, elem_by_name, exclude_rids, rng, placed)

	# Priority 2: PERIMETER_RING
	_place_perimeter_elements(perimeter_free, attached_children, elem_by_name, exclude_rids, rng, placed)

	# Priority 3: INTERIOR_COVER
	_place_cover_elements(cover_free, attached_children, elem_by_name, exclude_rids, rng, placed)

	# Safety pass for any socket child whose parent was missing or unexpected.
	for orphan: ParametricElement in attached_children:
		if not _is_already_placed(placed, orphan):
			_resolve_socket_child(orphan, elem_by_name, exclude_rids, placed)

	if auto_greeble:
		var _g_stats: Dictionary = Greebler.rebuild_arena_greebles(
			self, elements, arena_seed, floor_y, max_interior_height
		)

	return validate_layout()


func _apply_interior_height_cap(elem: ParametricElement) -> void:
	var raw_aabb: AABB = elem.measured_aabb()
	var base_s: Vector3 = elem.base_scale()
	var raw_h: float = maxf(raw_aabb.size.y, 0.001)
	var scaled_h: float = raw_h * absf(base_s.y)
	var top_pad: float = minf(elem.clamped_extrusion(), 0.04) if elem.enable_greebles else 0.0
	var allowed_h: float = maxf(0.25, max_interior_height - top_pad)
	if scaled_h > allowed_h:
		var new_sy: float = base_s.y * (allowed_h / scaled_h)
		elem.scale = Vector3(base_s.x, new_sy, base_s.z)
	else:
		elem.scale = base_s


func _place_center_elements(
	center_free: Array[ParametricElement],
	attached: Array[ParametricElement],
	elem_by_name: Dictionary,
	exclude_rids: Array[RID],
	rng: RandomNumberGenerator,
	placed: Array[Dictionary]
) -> void:
	for idx: int in range(center_free.size()):
		var elem: ParametricElement = center_free[idx]
		var r_eff: float = elem.effective_clearance_radius()
		var local_xz: Vector2 = Vector2.ZERO
		if idx > 0:
			var base_ang: float = rng.randf() * TAU + float(idx) * GOLDEN_ANGLE
			local_xz = _find_ring_slot(r_eff, 0.0, _usable_radius(r_eff) * 0.45, base_ang, placed, rng)
		var yaw: float = deg_to_rad((rng.randf() * 2.0 - 1.0) * elem.yaw_jitter_deg)
		_commit_element_transform(elem, local_xz, yaw, exclude_rids)
		placed.append({"elem": elem, "xz": local_xz, "r": r_eff, "parent_name": ""})
		_attach_children_of(elem, attached, elem_by_name, exclude_rids, placed)


func _place_perimeter_elements(
	perimeter_free: Array[ParametricElement],
	attached: Array[ParametricElement],
	elem_by_name: Dictionary,
	exclude_rids: Array[RID],
	rng: RandomNumberGenerator,
	placed: Array[Dictionary]
) -> void:
	var count: int = perimeter_free.size()
	if count == 0:
		return
	var phase: float = rng.randf() * TAU
	var step: float = TAU / float(count)

	for idx: int in range(count):
		var elem: ParametricElement = perimeter_free[idx]
		var r_eff: float = elem.effective_clearance_radius()
		var max_jitter_rad: float = step * 0.14
		var base_ang: float = phase + float(idx) * step
		var chosen_xz: Vector2 = _perimeter_point(base_ang, r_eff)
		var found_valid: bool = _candidate_valid(chosen_xz, r_eff, placed)

		if not found_valid:
			for attempt: int in range(36):
				var offset_ang: float = (rng.randf() * 2.0 - 1.0) * (max_jitter_rad + float(attempt) * 0.05)
				var cand: Vector2 = _perimeter_point(base_ang + offset_ang, r_eff)
				if _candidate_valid(cand, r_eff, placed):
					chosen_xz = cand
					found_valid = true
					break
		else:
			var jitter: float = (rng.randf() * 2.0 - 1.0) * max_jitter_rad
			var jittered: Vector2 = _perimeter_point(base_ang + jitter, r_eff)
			if _candidate_valid(jittered, r_eff, placed):
				chosen_xz = jittered

		var yaw: float = 0.0
		if elem.face_center and chosen_xz.length_squared() > 0.001:
			yaw = atan2(-chosen_xz.x, -chosen_xz.y)
		yaw += deg_to_rad((rng.randf() * 2.0 - 1.0) * elem.yaw_jitter_deg * 0.35)
		_commit_element_transform(elem, chosen_xz, yaw, exclude_rids)
		placed.append({"elem": elem, "xz": chosen_xz, "r": r_eff, "parent_name": ""})
		_attach_children_of(elem, attached, elem_by_name, exclude_rids, placed)


func _place_cover_elements(
	cover_free: Array[ParametricElement],
	attached: Array[ParametricElement],
	elem_by_name: Dictionary,
	exclude_rids: Array[RID],
	rng: RandomNumberGenerator,
	placed: Array[Dictionary]
) -> void:
	for idx: int in range(cover_free.size()):
		var elem: ParametricElement = cover_free[idx]
		var r_eff: float = elem.effective_clearance_radius()
		var max_usable: float = _usable_radius(r_eff)
		var r_min: float = minf(elem.radial_fraction_min, elem.radial_fraction_max) * max_usable
		var r_max: float = maxf(elem.radial_fraction_min, elem.radial_fraction_max) * max_usable
		var base_ang: float = rng.randf() * TAU + float(idx) * GOLDEN_ANGLE

		var chosen_xz: Vector2 = _find_ring_slot(r_eff, r_min, r_max, base_ang, placed, rng)
		var yaw: float = 0.0
		if elem.face_center and chosen_xz.length_squared() > 0.001:
			yaw = atan2(-chosen_xz.x, -chosen_xz.y)
		else:
			yaw = rng.randf() * TAU
		yaw += deg_to_rad((rng.randf() * 2.0 - 1.0) * elem.yaw_jitter_deg)

		_commit_element_transform(elem, chosen_xz, yaw, exclude_rids)
		placed.append({"elem": elem, "xz": chosen_xz, "r": r_eff, "parent_name": ""})
		_attach_children_of(elem, attached, elem_by_name, exclude_rids, placed)


func _attach_children_of(
	parent_elem: ParametricElement,
	attached: Array[ParametricElement],
	elem_by_name: Dictionary,
	exclude_rids: Array[RID],
	placed: Array[Dictionary]
) -> void:
	var target_prefix: String = String(parent_elem.name) + ":"
	for child: ParametricElement in attached:
		if _is_already_placed(placed, child):
			continue
		if child.attach_to_socket.begins_with(target_prefix):
			_resolve_socket_child(child, elem_by_name, exclude_rids, placed)


func _resolve_socket_child(
	child: ParametricElement,
	elem_by_name: Dictionary,
	exclude_rids: Array[RID],
	placed: Array[Dictionary]
) -> void:
	var parts: PackedStringArray = child.attach_to_socket.split(":", false, 1)
	if parts.size() != 2:
		return
	var host_name: String = parts[0].strip_edges()
	var sock_name: String = parts[1].strip_edges()
	if not elem_by_name.has(host_name):
		return
	var host: ParametricElement = elem_by_name[host_name]
	if not host.has_socket(sock_name):
		return

	var target_world: Transform3D = host.socket_world_transform(sock_name)
	if child.has_socket("Socket_Origin"):
		var child_origin_inv: Transform3D = child.socket_local_transform("Socket_Origin").affine_inverse()
		child.global_transform = target_world * child_origin_inv
	else:
		child.global_transform = target_world

	if child.ground_snap != ParametricElement.GroundSnap.NONE:
		var sa: AABB = child.scaled_local_aabb()
		var sample: Dictionary = _sample_ground_for_element(child, exclude_rids)
		var g_y: float = float(sample["y"])
		var world_y: float = g_y - sa.position.y - child.sink_margin
		child.global_position = Vector3(child.global_position.x, world_y, child.global_position.z)

	var local_p: Vector3 = global_transform.affine_inverse() * child.global_position
	placed.append({
		"elem": child,
		"xz": Vector2(local_p.x, local_p.z),
		"r": child.effective_clearance_radius(),
		"parent_name": host_name,
	})


func _is_already_placed(placed: Array[Dictionary], elem: ParametricElement) -> bool:
	for entry: Dictionary in placed:
		var placed_elem: ParametricElement = entry["elem"]
		if placed_elem == elem:
			return true
	return false


func _usable_radius(r_eff: float) -> float:
	if use_box_bounds:
		return maxf(minf(arena_bounds.x, arena_bounds.y) * 0.5 - r_eff - 0.15, 0.5)
	return maxf(arena_radius - r_eff - 0.15, 0.5)


func _perimeter_point(ang: float, r_eff: float) -> Vector2:
	var dir: Vector2 = Vector2(cos(ang), sin(ang))
	if use_box_bounds:
		var hx: float = maxf(arena_bounds.x * 0.5 - r_eff - 0.15, 0.5)
		var hz: float = maxf(arena_bounds.y * 0.5 - r_eff - 0.15, 0.5)
		var tx: float = hx / maxf(absf(dir.x), 0.0001)
		var tz: float = hz / maxf(absf(dir.y), 0.0001)
		return dir * minf(tx, tz)
	return dir * _usable_radius(r_eff)


func _find_ring_slot(
	r_eff: float,
	r_min: float,
	r_max: float,
	base_ang: float,
	placed: Array[Dictionary],
	rng: RandomNumberGenerator
) -> Vector2:
	var best_pt: Vector2 = Vector2(cos(base_ang), sin(base_ang)) * clampf((r_min + r_max) * 0.5, 0.0, _usable_radius(r_eff))
	var best_score: float = -1.0
	var max_usable: float = _usable_radius(r_eff)

	for i: int in range(96):
		var frac: float = float(i) / 96.0
		var ang: float = base_ang + float(i) * GOLDEN_ANGLE + (rng.randf() - 0.5) * 0.18
		var dist: float = lerpf(r_min, r_max, fmod(frac * 3.0 + rng.randf() * 0.25, 1.0))
		dist = clampf(dist, 0.0, max_usable)
		var cand: Vector2 = Vector2(cos(ang), sin(ang)) * dist
		if not _candidate_valid(cand, r_eff, placed):
			continue
		var min_gap: float = 999.0
		for entry: Dictionary in placed:
			var other_xz: Vector2 = entry["xz"]
			var other_r: float = float(entry["r"])
			var gap: float = cand.distance_to(other_xz) - (r_eff + other_r)
			if gap < min_gap:
				min_gap = gap
		# Prefer well-spaced cover with organic radial spread.
		var score: float = min_gap + (rng.randf() * 0.6)
		if score > best_score:
			best_score = score
			best_pt = cand

	if best_score >= 0.0:
		return best_pt

	# Fallback widening search over entire legal footprint.
	for ring_i: int in range(1, 20):
		var dist_fb: float = lerpf(0.0, max_usable, float(ring_i) / 19.0)
		for ang_i: int in range(24):
			var ang_fb: float = base_ang + TAU * float(ang_i) / 24.0
			var cand_fb: Vector2 = Vector2(cos(ang_fb), sin(ang_fb)) * dist_fb
			if _candidate_valid(cand_fb, r_eff, placed):
				return cand_fb
	return best_pt


func _inside_footprint(local_xz: Vector2, r_eff: float, margin: float = 0.01) -> bool:
	if use_box_bounds:
		return (
			absf(local_xz.x) + r_eff <= arena_bounds.x * 0.5 + margin
			and absf(local_xz.y) + r_eff <= arena_bounds.y * 0.5 + margin
		)
	return local_xz.length() + r_eff <= arena_radius + margin


func _candidate_valid(local_xz: Vector2, r_eff: float, placed: Array[Dictionary]) -> bool:
	if not _inside_footprint(local_xz, r_eff, 0.0):
		return false
	for entry: Dictionary in placed:
		var other_xz: Vector2 = entry["xz"]
		var other_r: float = float(entry["r"])
		if local_xz.distance_to(other_xz) < (r_eff + other_r + min_dash_corridor):
			return false
	return true


func _commit_element_transform(
	elem: ParametricElement,
	local_xz: Vector2,
	yaw_rad: float,
	exclude_rids: Array[RID]
) -> void:
	var elem_scale: Vector3 = elem.scale
	var rot_basis: Basis = Basis(Vector3.UP, yaw_rad).scaled_local(elem_scale)
	elem.transform = Transform3D(rot_basis, Vector3(local_xz.x, floor_y, local_xz.y))

	if elem.ground_snap != ParametricElement.GroundSnap.NONE:
		var sample: Dictionary = _sample_ground_for_element(elem, exclude_rids)
		var g_y: float = float(sample["y"])
		var world_bot: float = elem.world_visual_aabb().position.y
		var shift_y: float = (g_y - elem.sink_margin) - world_bot
		elem.global_position = Vector3(elem.global_position.x, elem.global_position.y + shift_y, elem.global_position.z)


func _sample_ground_for_element(elem: ParametricElement, exclude_rids: Array[RID]) -> Dictionary:
	var fallback_y: float = global_position.y + floor_y
	if elem.ground_snap == ParametricElement.GroundSnap.FLOOR_PLANE:
		return {"y": fallback_y, "hit": false, "min_y": fallback_y, "max_y": fallback_y}
	if not is_inside_tree():
		return {"y": fallback_y, "hit": false, "min_y": fallback_y, "max_y": fallback_y}
	var w3d: World3D = get_world_3d()
	if w3d == null:
		return {"y": fallback_y, "hit": false, "min_y": fallback_y, "max_y": fallback_y}
	var space: PhysicsDirectSpaceState3D = w3d.direct_space_state
	if space == null:
		return {"y": fallback_y, "hit": false, "min_y": fallback_y, "max_y": fallback_y}

	var sa: AABB = elem.scaled_local_aabb()
	var sample_pts: Array[Vector2] = [
		Vector2.ZERO,
		Vector2(sa.position.x * 0.72, sa.position.z * 0.72),
		Vector2(sa.end.x * 0.72, sa.position.z * 0.72),
		Vector2(sa.position.x * 0.72, sa.end.z * 0.72),
		Vector2(sa.end.x * 0.72, sa.end.z * 0.72),
	]

	var any_hit: bool = false
	var min_y: float = INF
	var max_y: float = -INF
	var center_y: float = fallback_y
	var center_hit: bool = false

	for i: int in range(sample_pts.size()):
		var local_pt: Vector2 = sample_pts[i]
		var wp: Vector3 = elem.global_transform * Vector3(local_pt.x, 0.0, local_pt.y)
		var q_from: Vector3 = Vector3(wp.x, fallback_y + 32.0, wp.z)
		var q_to: Vector3 = Vector3(wp.x, fallback_y - 32.0, wp.z)
		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(q_from, q_to, ground_collision_mask, exclude_rids)
		var hit: Dictionary = space.intersect_ray(query)
		if not hit.is_empty():
			var hit_pos: Vector3 = hit["position"]
			var hy: float = hit_pos.y
			any_hit = true
			if hy < min_y:
				min_y = hy
			if hy > max_y:
				max_y = hy
			if i == 0:
				center_y = hy
				center_hit = true

	if not any_hit:
		return {"y": fallback_y, "hit": false, "min_y": fallback_y, "max_y": fallback_y}
	var resolved_y: float = center_y if center_hit else min_y
	return {"y": resolved_y, "hit": true, "min_y": min_y, "max_y": max_y}


func validate_layout() -> Dictionary:
	var elements: Array[ParametricElement] = collect_elements()
	var violations: Array[Dictionary] = []
	var exclude_rids: Array[RID] = []
	var inv_arena: Transform3D = global_transform.affine_inverse()

	for elem: ParametricElement in elements:
		for rid: RID in elem.owned_body_rids():
			exclude_rids.append(rid)

	var elem_summaries: Array[Dictionary] = []
	var elem_links: Dictionary = {}
	var elem_pos_xz: Array[Vector2] = []
	var elem_radii: Array[float] = []
	var max_measured_interior_h: float = 0.0

	for elem: ParametricElement in elements:
		var info: Dictionary = _audit_single_element(elem, inv_arena, exclude_rids, violations)
		var info_xz: Vector2 = info["xz"]
		elem_pos_xz.append(info_xz)
		elem_radii.append(float(info["r_eff"]))
		var link_target: String = String(info["link_target"])
		if link_target != "":
			elem_links[String(elem.name)] = link_target
		var interior_top: float = float(info["interior_top"])
		if interior_top > max_measured_interior_h:
			max_measured_interior_h = interior_top
		var info_summary: Dictionary = info["summary"]
		elem_summaries.append(info_summary)

	var min_measured_corridor: float = _audit_pairwise_corridors(
		elements, elem_pos_xz, elem_radii, elem_links, violations
	)
	var greeble_metrics: Dictionary = _audit_greeble_batches(elements, exclude_rids, violations)

	return {
		"passed": violations.is_empty(),
		"arena_name": String(name),
		"arena_seed": arena_seed,
		"arena_radius": arena_radius,
		"use_box_bounds": use_box_bounds,
		"arena_bounds": [arena_bounds.x, arena_bounds.y],
		"min_dash_corridor": min_dash_corridor,
		"max_interior_height": max_interior_height,
		"element_count": elements.size(),
		"min_measured_corridor": snappedf(min_measured_corridor, 0.001),
		"max_measured_interior_height": snappedf(max_measured_interior_h, 0.001),
		"greeble_draw_calls": int(greeble_metrics["draw_calls"]),
		"greeble_instance_count": int(greeble_metrics["instances"]),
		"greeble_triangle_count": int(greeble_metrics["tris"]),
		"elements": elem_summaries,
		"violations": violations,
	}


func _audit_single_element(
	elem: ParametricElement,
	inv_arena: Transform3D,
	exclude_rids: Array[RID],
	violations: Array[Dictionary]
) -> Dictionary:
	var ename: String = String(elem.name)
	var r_eff: float = elem.effective_clearance_radius()
	var local_pos: Vector3 = inv_arena * elem.global_position
	var xz: Vector2 = Vector2(local_pos.x, local_pos.z)

	var attach_spec: String = elem.attach_to_socket.strip_edges()
	var link_target: String = ""
	if attach_spec != "":
		var parts: PackedStringArray = attach_spec.split(":", false, 1)
		if parts.size() == 2:
			link_target = parts[0].strip_edges()

	var wbox: AABB = elem.world_visual_aabb()
	var ground_info: Dictionary = _sample_ground_for_element(elem, exclude_rids)
	var g_y: float = float(ground_info["y"])
	var ground_delta: float = wbox.position.y - g_y

	if not _inside_footprint(xz, r_eff, 0.02):
		violations.append({
			"code": "OUT_OF_BOUNDS",
			"element": ename,
			"detail": "pos=(%.2f, %.2f) clearance=%.2f exceeds arena footprint" % [xz.x, xz.y, r_eff],
		})

	_audit_element_ground_and_cap(elem, ename, wbox, g_y, ground_delta, violations)
	var interior_top: float = 0.0
	if elem.role == ParametricElement.Role.INTERIOR_COVER:
		interior_top = wbox.end.y - g_y

	return {
		"xz": xz,
		"r_eff": r_eff,
		"link_target": link_target,
		"interior_top": interior_top,
		"summary": {
			"name": ename,
			"role": int(elem.role),
			"x": snappedf(xz.x, 0.001),
			"y": snappedf(local_pos.y, 0.001),
			"z": snappedf(xz.y, 0.001),
			"clearance_radius": snappedf(r_eff, 0.001),
			"visual_height": snappedf(wbox.size.y, 0.001),
			"ground_y": snappedf(g_y, 0.001),
			"ground_delta": snappedf(ground_delta, 0.001),
			"attached_to": attach_spec,
		},
	}


func _audit_element_ground_and_cap(
	elem: ParametricElement,
	ename: String,
	wbox: AABB,
	g_y: float,
	ground_delta: float,
	violations: Array[Dictionary]
) -> void:
	if elem.ground_snap != ParametricElement.GroundSnap.NONE:
		var max_sink: float = maxf(elem.sink_margin + 0.12, 0.20)
		if ground_delta > 0.03:
			violations.append({
				"code": "GROUND_SNAP_VIOLATION",
				"element": ename,
				"detail": "floating %.3f m above ground (y=%.3f, ground=%.3f)" % [ground_delta, wbox.position.y, g_y],
			})
		elif ground_delta < -max_sink:
			violations.append({
				"code": "GROUND_SNAP_VIOLATION",
				"element": ename,
				"detail": "sunk %.3f m below ground (y=%.3f, ground=%.3f)" % [-ground_delta, wbox.position.y, g_y],
			})

	if elem.role == ParametricElement.Role.INTERIOR_COVER:
		var top_above_ground: float = wbox.end.y - g_y
		if top_above_ground > max_interior_height + 0.015:
			violations.append({
				"code": "CAMERA_HEIGHT_CAP_VIOLATION",
				"element": ename,
				"detail": "height %.3f m exceeds max_interior_height %.3f m" % [top_above_ground, max_interior_height],
			})


func _audit_pairwise_corridors(
	elements: Array[ParametricElement],
	elem_pos_xz: Array[Vector2],
	elem_radii: Array[float],
	elem_links: Dictionary,
	violations: Array[Dictionary]
) -> float:
	var min_corridor: float = INF
	for i: int in range(elements.size()):
		for j: int in range(i + 1, elements.size()):
			var name_a: String = String(elements[i].name)
			var name_b: String = String(elements[j].name)
			if String(elem_links.get(name_a, "")) == name_b or String(elem_links.get(name_b, "")) == name_a:
				continue
			var dist_xz: float = elem_pos_xz[i].distance_to(elem_pos_xz[j])
			var gap: float = dist_xz - (elem_radii[i] + elem_radii[j])
			if gap < min_corridor:
				min_corridor = gap
			if gap < 0.0:
				violations.append({
					"code": "CLEARANCE_OVERLAP",
					"element": name_a,
					"other": name_b,
					"detail": "overlap by %.3f m (dist=%.3f, sum_r=%.3f)" % [-gap, dist_xz, elem_radii[i] + elem_radii[j]],
				})
			elif gap < min_dash_corridor - 0.02:
				violations.append({
					"code": "DASH_CORRIDOR_VIOLATION",
					"element": name_a,
					"other": name_b,
					"detail": "corridor %.3f m < min_dash_corridor %.3f m" % [gap, min_dash_corridor],
				})
	return 0.0 if min_corridor == INF else min_corridor


func _audit_greeble_batches(
	elements: Array[ParametricElement],
	exclude_rids: Array[RID],
	violations: Array[Dictionary]
) -> Dictionary:
	var g_draw_calls: int = 0
	var g_instances: int = 0
	var g_tris: int = 0
	var batch_node: Node = get_node_or_null(NodePath(Greebler.BATCH_ROOT_NAME))
	if batch_node == null:
		return {"draw_calls": 0, "instances": 0, "tris": 0}

	for desc: Node in batch_node.find_children("*", "", true, false):
		if desc is CollisionObject3D or desc is CollisionShape3D:
			violations.append({
				"code": "GREEBLE_COLLIDER_VIOLATION",
				"element": String(desc.name),
				"detail": "visual-only greeble batch must not contain physics nodes",
			})
		elif desc is MultiMeshInstance3D:
			var mmi: MultiMeshInstance3D = desc as MultiMeshInstance3D
			if mmi.multimesh != null:
				g_draw_calls += 1
				g_instances += mmi.multimesh.instance_count
				_audit_multimesh_bounds(mmi, violations)
		elif desc is MeshInstance3D:
			var mi: MeshInstance3D = desc as MeshInstance3D
			if mi.mesh != null:
				g_draw_calls += mi.mesh.get_surface_count()
				g_tris += floori(float(mi.mesh.get_faces().size()) / 3.0)
				_audit_mesh_bounds(mi, violations)

	_audit_greeble_envelopes(batch_node, elements, exclude_rids, violations)
	return {"draw_calls": g_draw_calls, "instances": g_instances, "tris": g_tris}


func _audit_multimesh_bounds(mmi: MultiMeshInstance3D, violations: Array[Dictionary]) -> void:
	var mm: MultiMesh = mmi.multimesh
	for i: int in range(mm.instance_count):
		var p: Vector3 = mmi.transform * mm.get_instance_transform(i).origin
		if not _inside_footprint(Vector2(p.x, p.z), 0.0, 0.5):
			violations.append({
				"code": "GREEBLE_SILHOUETTE_VIOLATION",
				"element": String(mmi.name),
				"detail": "instance at (%.2f, %.2f) exceeds arena footprint" % [p.x, p.z],
			})
			return


func _audit_mesh_bounds(mi: MeshInstance3D, violations: Array[Dictionary]) -> void:
	var faces: PackedVector3Array = mi.mesh.get_faces()
	for v: Vector3 in faces:
		var p: Vector3 = mi.transform * v
		if not _inside_footprint(Vector2(p.x, p.z), 0.0, 0.5):
			violations.append({
				"code": "GREEBLE_SILHOUETTE_VIOLATION",
				"element": String(mi.name),
				"detail": "vertex at (%.2f, %.2f) exceeds arena footprint" % [p.x, p.z],
			})
			return


func _audit_greeble_envelopes(
	batch_node: Node,
	elements: Array[ParametricElement],
	exclude_rids: Array[RID],
	violations: Array[Dictionary]
) -> void:
	var env_raw: Variant = batch_node.get_meta(Greebler.ENVELOPES_META, {})
	if not (env_raw is Dictionary):
		return
	var env_dict: Dictionary = env_raw
	for elem: ParametricElement in elements:
		var en: String = String(elem.name)
		if not env_dict.has(en):
			continue
		var ed: Dictionary = env_dict[en]
		var max_p: float = float(ed.get("max_protrusion", 0.0))
		var allowed_p: float = float(ed.get("allowed_extrusion", elem.clamped_extrusion()))
		if max_p > allowed_p + 0.015:
			violations.append({
				"code": "GREEBLE_SILHOUETTE_VIOLATION",
				"element": en,
				"detail": "greeble protrusion %.3f m > allowed %.3f m" % [max_p, allowed_p],
			})
		if elem.role == ParametricElement.Role.INTERIOR_COVER:
			var max_gy: float = float(ed.get("max_world_y", -INF))
			var g_info: Dictionary = _sample_ground_for_element(elem, exclude_rids)
			var g_top: float = max_gy - float(g_info["y"])
			if g_top > max_interior_height + 0.015:
				violations.append({
					"code": "CAMERA_HEIGHT_CAP_VIOLATION",
					"element": en,
					"detail": "greeble top %.3f m exceeds max_interior_height %.3f m" % [g_top, max_interior_height],
				})
