extends Node3D

const TagSign := preload("res://src/presentation/tag_sign.gd")
const Palette := preload("res://src/core/palette.gd")
const Density := preload("res://src/presentation/density.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Weapons := preload("res://src/combat/weapons.gd")


const PRIORITY := 1
const WORLD_MASK := 1
const TRACER_LIFE := 0.24
const TRACER_CAP := 12
const SLASH_LIFE := 0.34
const SLASH_CAP := 12
const LOCK_LIFE := 0.45
const LOCK_CAP := 16
# A laid plate keeps its mark for as long as it pulls.
const PLATE_SIDES := 8
const PLATE_STEPS := 4
const PLATE_LIFT := 0.14
const PLATE_IN := 0.12
const PLATE_OUT := 0.4
const PLATE_PACE := 1.1
# A surface facing less up than this, or a step this much above the ring inside it, is a wall: the plate runs into it
# and does not climb it.
const PLATE_FLOOR := 0.7
const PLATE_RISE := 1.2
const BLAST_LIFE := 0.42
const BLAST_CAP := 10
const SPLICE_LIFE := 0.48
const SPLICE_CAP := 14
const RING_SEGMENTS := 36
const SEAM_SEGMENTS := 12
const OCCLUDE_EPS := 0.45
const SURFACE_LIFT := 0.14
const TRACE_FOV_HALF_DEG := 38.0
const TRACE_WALL_STEP := 2.5

const PILOT_SIGNATURES: Array[String] = [
	"rivet",
	"sable",
	"kest",
	"tarn",
	"tally",
	"remembered_cannon",
	"patch",
]

var reduced_motion := false

var _mesh: ImmediateMesh
var _ribbon_mesh: ImmediateMesh
var _tracers: Array = []
var _pylon_ring := {}
var _kest_trace := {}
var _tarn_slashes: Array = []
var _tally_locks: Array = []
var _tally_plates := {}
var _tag_sign: TagSign
var _cannon_blasts: Array = []
var _patch_filaments: Array = []
var _clock := 0.0
var _line_open := false
var _ribbon_open := false


func _is_calm() -> bool:
	return reduced_motion


var _fx_shader: Shader


func _make_hero_fx_material(priority: int) -> ShaderMaterial:
	if _fx_shader == null:
		_fx_shader = Shader.new()
		_fx_shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;
#include "res://assets/shaders/horde_effects.gdshaderinc"
void vertex() {
	horde_ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
}
void fragment() {
	vec3 vibrant = min(COLOR.rgb * 1.18 + vec3(0.03), vec3(1.22));
	ALBEDO = vibrant;
	ALPHA = COLOR.a * friendly_coverage(VERTEX, horde_ball_view);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = _fx_shader
	mat.render_priority = priority
	return mat


func setup() -> void:
	name = "HeroFx"
	_mesh = ImmediateMesh.new()
	var view := MeshInstance3D.new()
	view.name = "HeroFxLines"
	view.mesh = _mesh
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.material_override = _make_hero_fx_material(PRIORITY)
	view.top_level = true
	add_child(view)

	_ribbon_mesh = ImmediateMesh.new()
	var ribbon_view := MeshInstance3D.new()
	ribbon_view.name = "HeroFxRibbons"
	ribbon_view.mesh = _ribbon_mesh
	ribbon_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ribbon_view.material_override = _make_hero_fx_material(PRIORITY)
	ribbon_view.top_level = true
	add_child(ribbon_view)
	set_process(false)


static func reset_for_tests() -> void:
	pass


func clear() -> void:
	_tracers.clear()
	_pylon_ring = {}
	_kest_trace = {}
	_tarn_slashes.clear()
	_tally_locks.clear()
	_tally_plates.clear()
	drop_tag_sign()
	_cannon_blasts.clear()
	_patch_filaments.clear()
	if _mesh != null:
		_mesh.clear_surfaces()
	if _ribbon_mesh != null:
		_ribbon_mesh.clear_surfaces()
	set_process(false)


func add_rivet_hot_tracer(from: Vector3, to: Vector3, ricochet_to := Vector3.INF) -> void:
	if _tracers.size() >= TRACER_CAP:
		_tracers.pop_front()
	_tracers.append({
		"from": from,
		"to": to,
		"ricochet_to": ricochet_to,
		"life": TRACER_LIFE,
		"span": TRACER_LIFE,
		"color": Palette.COPPER,
		"accent": Palette.AMBER,
	})
	set_process(true)


func set_sable_pylon_ring(at: Vector3, radius: float, overcharged: bool, active := true) -> void:
	if not active or radius <= 0.05:
		_pylon_ring = {}
		_update_processing()
		return
	_pylon_ring = {
		"at": at,
		"radius": radius,
		"overcharged": overcharged,
		"color": Palette.ARC,
	}
	set_process(true)


func set_kest_fuse_trace(scan: Dictionary) -> void:
	if scan.is_empty():
		_kest_trace = {}
		_update_processing()
		return
	var walls: Array = scan.get("wall_traces", [])
	var weaks: Array = scan.get("weak_points", [])
	var seams: Array = scan.get("destructible_seams", [])
	if walls.is_empty() and weaks.is_empty() and seams.is_empty():
		_kest_trace = {}
		_update_processing()
		return
	_kest_trace = {
		"wall_traces": walls,
		"weak_points": weaks,
		"destructible_seams": seams,
		"color": Palette.AMBER,
	}
	set_process(true)


func clear_kest_fuse_trace() -> void:
	_kest_trace = {}
	_update_processing()


func add_tarn_claw_slash(from: Vector3, to: Vector3, width := 1.8, heavy := false) -> void:
	if _tarn_slashes.size() >= SLASH_CAP:
		_tarn_slashes.pop_front()
	var life := SLASH_LIFE * (1.25 if heavy else 1.0)
	_tarn_slashes.append({
		"from": from,
		"to": to,
		"width": maxf(0.5, width),
		"heavy": heavy,
		"life": life,
		"span": life,
		"color": Palette.RUST,
		"accent": Palette.STEEL,
	})
	set_process(true)


func add_tarn_guard_arc(at: Vector3, facing: Vector3, radius := 1.9) -> void:
	var dir := Vector3(facing.x, 0.0, facing.z)
	dir = dir.normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD
	var side := Vector3(-dir.z, 0.0, dir.x)
	add_tarn_claw_slash(at - side * radius * 0.7 + dir * radius * 0.65,
		at + side * radius * 0.7 + dir * radius * 0.65, maxf(0.8, radius * 0.65), false)


func add_tally_ledger_lock(at: Vector3, radius := 1.6, settled := false, links: Array = []) -> void:
	if _tally_locks.size() >= LOCK_CAP:
		_tally_locks.pop_front()
	var life := LOCK_LIFE * (1.25 if settled else 1.0)
	_tally_locks.append({
		"at": at,
		"radius": maxf(0.4, radius),
		"settled": settled,
		"links": links.duplicate(),
		"life": life,
		"span": life,
		"color": Palette.LEDGER_CREAM if settled else Palette.LEDGER,
		"accent": Palette.BRASS if settled else Palette.AMBER,
	})
	set_process(true)


# Where Tally's plate lies and how long it has left. Setting the same plate again only moves its clock.
func set_tally_plate(id: String, at: Vector3, radius: float, seconds: float) -> void:
	var plate: Dictionary = _tally_plates.get(id, {})
	if plate.is_empty() or not (plate["at"] as Vector3).is_equal_approx(at) or not is_equal_approx(float(plate["radius"]), radius):
		plate = {"at": at, "radius": radius, "age": 0.0, "lie": _lie_on_ground(at, radius)}
		_tally_plates[id] = plate
	plate["life"] = seconds
	set_process(true)


func drop_tally_plate(id: String) -> void:
	if _tally_plates.erase(id):
		_update_processing()


func drop_tally_plates() -> void:
	_tally_plates.clear()
	_update_processing()


# The board over the machine Tally tagged; its tip is at this point.
func set_tag_sign(tip: Vector3) -> void:
	if not is_instance_valid(_tag_sign):
		_tag_sign = TagSign.new()
		add_child(_tag_sign)
	_tag_sign.stand(tip)


func drop_tag_sign() -> void:
	if is_instance_valid(_tag_sign):
		_tag_sign.visible = false


func tag_sign_shown() -> bool:
	return is_instance_valid(_tag_sign) and _tag_sign.visible


func tally_plate_ids() -> Array:
	return _tally_plates.keys()


# How far above its middle the plate's mark reaches.
func tally_plate_highest(id: String) -> float:
	var highest := 0.0
	for y in _tally_plates.get(id, {}).get("lie", PackedFloat32Array()):
		highest = maxf(highest, y)
	return highest


# The ground's height under the plate, round each of its rings from the middle out.
func _lie_on_ground(at: Vector3, radius: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var space := get_world_3d().direct_space_state if is_inside_tree() and get_world_3d() != null else null
	for ring in 3:
		for i in PLATE_SIDES * PLATE_STEPS:
			var point: Vector3 = at + _plate_way(i) * radius * float([0.35, 0.75, 1.1][ring])
			var y := at.y if ring == 0 else at.y + out[(ring - 1) * PLATE_SIDES * PLATE_STEPS + i]
			if space != null:
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(point + Vector3.UP * 3.0, point + Vector3.DOWN * 10.0, 1))
				if not hit.is_empty() and float(hit["normal"].y) >= PLATE_FLOOR and float(hit["position"].y) - y <= PLATE_RISE:
					y = hit["position"].y
			out.append(y - at.y)
	return out


# Point `i` of the eight-sided rim, with PLATE_STEPS points along each side.
static func _plate_way(i: int) -> Vector3:
	var side := i / PLATE_STEPS
	var along := float(i % PLATE_STEPS) / PLATE_STEPS
	var from := Vector3(cos(TAU * side / PLATE_SIDES), 0.0, sin(TAU * side / PLATE_SIDES))
	var to := Vector3(cos(TAU * (side + 1) / PLATE_SIDES), 0.0, sin(TAU * (side + 1) / PLATE_SIDES))
	return from.lerp(to, along)


# The ground height at `share` of the radius, along point `i`.
func _plate_rise(plate: Dictionary, i: int, share: float) -> float:
	var lie: PackedFloat32Array = plate["lie"]
	var n := PLATE_SIDES * PLATE_STEPS
	var at_i := posmod(i, n)
	if share <= 0.75:
		return lerpf(lie[at_i], lie[n + at_i], clampf((share - 0.35) / 0.4, 0.0, 1.0))
	return lerpf(lie[n + at_i], lie[2 * n + at_i], clampf((share - 0.75) / 0.35, 0.0, 1.0))


func _plate_point(plate: Dictionary, i: int, share: float) -> Vector3:
	var at: Vector3 = plate["at"]
	return at + _plate_way(i) * float(plate["radius"]) * share + Vector3.UP * (PLATE_LIFT + _plate_rise(plate, i, share))


# A pale band inside a dark one, so it reads on sand and on black rock, with four arrowheads walking inward.
func _draw_tally_plate(plate: Dictionary) -> void:
	var seen := minf(clampf(float(plate["age"]) / PLATE_IN, 0.0, 1.0), clampf(float(plate["life"]) / PLATE_OUT, 0.0, 1.0))
	var dark := Color(Palette.CHARCOAL.darkened(0.5).srgb_to_linear(), FlashGuard.info(0.9 * seen))
	var pale := Color(Palette.LEDGER_CREAM, FlashGuard.info(0.92 * seen))
	var warm := Color(Palette.AMBER.srgb_to_linear(), FlashGuard.info(0.95 * seen))
	for band in [[0.82, 1.1, dark], [0.9, 1.0, pale]]:
		for i in PLATE_SIDES * PLATE_STEPS:
			_quad(_plate_point(plate, i, band[0]), _plate_point(plate, i + 1, band[0]),
				_plate_point(plate, i + 1, band[1]), _plate_point(plate, i, band[1]), band[2], band[2])
	var walk := 0.0 if reduced_motion else fposmod(float(plate["age"]) * PLATE_PACE, 1.0)
	var tip := 0.54 - 0.18 * walk
	for side in 4:
		var i := side * 2 * PLATE_STEPS + PLATE_STEPS / 2
		# Each arrowhead: a dark one a little bigger, then the warm one on it.
		for layer in [[0.05, 0.19, dark], [0.0, 0.13, warm]]:
			var point := _plate_point(plate, i, tip - layer[0])
			var heel := _plate_point(plate, i, tip + layer[1])
			for wing in [-1, 1]:
				var back := _plate_point(plate, i + wing * PLATE_STEPS / 2, tip + 0.22 + layer[0])
				var back_in := _plate_point(plate, i + wing * PLATE_STEPS / 2, tip + 0.22 + layer[1])
				_quad(point, back, back_in, heel, layer[2], layer[2])


func add_cannon_breech_blast(at: Vector3, forward: Vector3, radius := 6.0, heavy := false) -> void:
	if _cannon_blasts.size() >= BLAST_CAP:
		_cannon_blasts.pop_front()
	var dir := Vector3(forward.x, 0.0, forward.z)
	dir = dir.normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD
	var life := BLAST_LIFE * (1.3 if heavy else 1.0)
	_cannon_blasts.append({
		"at": at,
		"forward": dir,
		"radius": maxf(0.8, radius),
		"heavy": heavy,
		"life": life,
		"span": life,
		"color": Palette.ANCIENT,
		"accent": Palette.BRASS,
	})
	set_process(true)


func add_patch_splice_filament(from: Vector3, to: Vector3, energized := true) -> void:
	if _patch_filaments.size() >= SPLICE_CAP:
		_patch_filaments.pop_front()
	var life := SPLICE_LIFE * (1.2 if energized else 0.9)
	_patch_filaments.append({
		"from": from,
		"to": to,
		"energized": energized,
		"life": life,
		"span": life,
		"color": Palette.COPPER,
		"accent": Palette.ARC if energized else Palette.OLD_VERDIGRIS,
	})
	set_process(true)


func snapshot() -> Dictionary:
	return {
		"tracers": _tracers.size(),
		"pylon_ring": _pylon_ring.duplicate(),
		"kest_trace_walls": (_kest_trace.get("wall_traces", []) as Array).size(),
		"kest_trace_weaks": (_kest_trace.get("weak_points", []) as Array).size(),
		"kest_trace_seams": (_kest_trace.get("destructible_seams", []) as Array).size(),
		"tarn_slashes": _tarn_slashes.size(),
		"tally_locks": _tally_locks.size(),
		"cannon_blasts": _cannon_blasts.size(),
		"patch_filaments": _patch_filaments.size(),
		"pilot_signatures": PILOT_SIGNATURES.duplicate(),
	}


static func scan_kest_sightline(space: PhysicsDirectSpaceState3D, eye: Vector3, forward: Vector3,
		enemies: Array, destructibles = null, max_range := Weapons.KEST_FUSE_TRACE_RANGE) -> Dictionary:
	var result := {
		"wall_traces": [],
		"weak_points": [],
		"destructible_seams": [],
		"occluded_skipped": 0,
		"color": Palette.AMBER,
	}
	if space == null:
		return result
	var fwd := forward.normalized() if forward.length_squared() > 0.0001 else Vector3.FORWARD
	var up_hint := Vector3.UP if absf(fwd.dot(Vector3.UP)) < 0.96 else Vector3.FORWARD
	var right := fwd.cross(up_hint).normalized()
	var up := right.cross(fwd).normalized()

	var wall_hits: Array = []
	var ray_count := maxi(3, Weapons.KEST_FUSE_TRACE_RAYS)
	var half_rad := deg_to_rad(TRACE_FOV_HALF_DEG)
	for i in ray_count:
		var u := (float(i) / float(ray_count - 1)) * 2.0 - 1.0
		var yaw_ang := u * half_rad
		var pitch_ang := -0.08 + 0.04 * absf(u)
		var dir := (fwd * cos(yaw_ang) + right * sin(yaw_ang) + up * pitch_ang).normalized()
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, eye + dir * max_range, WORLD_MASK))
		if hit.is_empty():
			continue
		var pt: Vector3 = (hit["position"] as Vector3) + (hit["normal"] as Vector3) * SURFACE_LIFT
		wall_hits.append({"at": pt, "normal": hit["normal"], "dist": eye.distance_to(hit["position"])})
	for i in range(wall_hits.size() - 1):
		var a: Vector3 = wall_hits[i]["at"]
		var b: Vector3 = wall_hits[i + 1]["at"]
		var span := a.distance_to(b)
		if span >= 0.25 and span <= 16.0:
			var mid := a.lerp(b, 0.5)
			if _has_line_of_sight(space, eye, mid, null):
				(result["wall_traces"] as Array).append({"from": a, "to": b, "color": Palette.AMBER})

	for enemy in enemies:
		if not is_instance_valid(enemy) or (enemy.has_method("is_dead") and enemy.is_dead()):
			continue
		var weaks: Array = enemy.weak_points() if enemy.has_method("weak_points") else []
		if weaks.is_empty():
			var hh: float = float(enemy.get("half_height")) if enemy.get("half_height") != null else 1.0
			var rad: float = float(enemy.get("radius")) if enemy.get("radius") != null else 0.7
			weaks = [{"id": "hull", "at": enemy.global_position + Vector3.UP * maxf(0.6, hh * 0.7), "radius": rad * 0.6}]
		for w in weaks:
			var at: Vector3 = w["at"]
			var dist := eye.distance_to(at)
			if dist > max_range or dist < 0.1:
				continue
			if not _has_line_of_sight(space, eye, at, null):
				result["occluded_skipped"] = int(result["occluded_skipped"]) + 1
				continue
			var entry := {
				"enemy_id": enemy.get_instance_id(),
				"part": String(w.get("id", "weak")),
				"at": at,
				"radius": float(w.get("radius", 0.5)),
				"color": Palette.AMBER,
			}
			(result["weak_points"] as Array).append(entry)
			var wall_anchor := _nearest_surface_anchor(wall_hits, at, 14.0)
			if wall_anchor != Vector3.INF:
				(result["wall_traces"] as Array).append({"from": wall_anchor, "to": at, "color": Palette.AMBER})

	if destructibles != null and is_instance_valid(destructibles) and destructibles.has_method("ids"):
		for id in destructibles.ids():
			if destructibles.state_of(id) != "intact":
				continue
			var bounds: AABB = destructibles.bounds_of(id)
			var centre := bounds.get_center()
			var dist := eye.distance_to(centre)
			if dist > max_range or dist < 0.1:
				continue
			var own_body = destructibles.body_of(id)
			if not _has_line_of_sight(space, eye, centre, own_body):
				result["occluded_skipped"] = int(result["occluded_skipped"]) + 1
				continue
			var seam_at := centre
			var toward := (centre - eye).normalized()
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, centre + toward * 0.5, WORLD_MASK))
			if not hit.is_empty() and hit.get("collider") == own_body:
				seam_at = (hit["position"] as Vector3) + (hit["normal"] as Vector3) * SURFACE_LIFT
			(result["destructible_seams"] as Array).append({
				"id": String(id),
				"tier": int(destructibles.tier_of(id)),
				"at": seam_at,
				"bounds": bounds,
				"color": Palette.AMBER,
			})
			var wall_anchor := _nearest_surface_anchor(wall_hits, seam_at, 14.0)
			if wall_anchor != Vector3.INF:
				(result["wall_traces"] as Array).append({"from": wall_anchor, "to": seam_at, "color": Palette.AMBER})

	return result


static func _has_line_of_sight(space: PhysicsDirectSpaceState3D, eye: Vector3, target: Vector3, allow_collider = null) -> bool:
	var dist := eye.distance_to(target)
	if dist <= 0.15:
		return true
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, target, WORLD_MASK))
	if hit.is_empty():
		return true
	if allow_collider != null and hit.get("collider") == allow_collider:
		return true
	return eye.distance_to(hit["position"]) >= dist - OCCLUDE_EPS


static func _nearest_surface_anchor(wall_hits: Array, at: Vector3, max_span: float) -> Vector3:
	var best := Vector3.INF
	var best_d := max_span
	for h in wall_hits:
		var pt: Vector3 = h["at"]
		var d := pt.distance_to(at)
		if d < best_d and d > 0.2:
			best_d = d
			best = pt
	return best


func _has_active_fx() -> bool:
	return not _tracers.is_empty() or not _pylon_ring.is_empty() or not _kest_trace.is_empty() \
		or not _tarn_slashes.is_empty() or not _tally_locks.is_empty() or not _tally_plates.is_empty() \
		or not _cannon_blasts.is_empty() or not _patch_filaments.is_empty()


func _update_processing() -> void:
	var active := _has_active_fx()
	if not active:
		if _mesh != null:
			_mesh.clear_surfaces()
		if _ribbon_mesh != null:
			_ribbon_mesh.clear_surfaces()
	set_process(active)


func _decay(list: Array, delta: float) -> Array:
	var kept: Array = []
	for item in list:
		item["life"] = float(item["life"]) - delta
		if float(item["life"]) > 0.0:
			kept.append(item)
	return kept


func _process(delta: float) -> void:
	_clock += delta
	if _mesh == null:
		return
	_mesh.clear_surfaces()
	if _ribbon_mesh != null:
		_ribbon_mesh.clear_surfaces()
	if not _tracers.is_empty():
		_tracers = _decay(_tracers, delta)
	if not _tarn_slashes.is_empty():
		_tarn_slashes = _decay(_tarn_slashes, delta)
	if not _tally_locks.is_empty():
		_tally_locks = _decay(_tally_locks, delta)
	for id in _tally_plates.keys():
		_tally_plates[id]["age"] += delta
		_tally_plates[id]["life"] -= delta
		if _tally_plates[id]["life"] <= 0.0:
			_tally_plates.erase(id)
	if not _cannon_blasts.is_empty():
		_cannon_blasts = _decay(_cannon_blasts, delta)
	if not _patch_filaments.is_empty():
		_patch_filaments = _decay(_patch_filaments, delta)
	if not _has_active_fx():
		set_process(false)
		return
	_line_open = false
	for t in _tracers:
		_draw_tracer_lines(t)
	if not _pylon_ring.is_empty():
		_draw_pylon_ring_lines(_pylon_ring)
	if not _kest_trace.is_empty():
		_draw_kest_trace_lines(_kest_trace)
	for s in _tarn_slashes:
		_draw_tarn_slash_lines(s)
	for lk in _tally_locks:
		_draw_tally_lock_lines(lk)
	for bl in _cannon_blasts:
		_draw_cannon_blast_lines(bl)
	for sp in _patch_filaments:
		_draw_patch_filament_lines(sp)
	if _line_open:
		_mesh.surface_end()
		_line_open = false

	if _ribbon_mesh != null:
		_ribbon_open = false
		for plate in _tally_plates.values():
			_draw_tally_plate(plate)
		for t in _tracers:
			_draw_tracer_ribbons(t)
		if not _pylon_ring.is_empty():
			_draw_pylon_ring_ribbons(_pylon_ring)
		if not _kest_trace.is_empty():
			_draw_kest_trace_ribbons(_kest_trace)
		for s in _tarn_slashes:
			_draw_tarn_slash_ribbons(s)
		for lk in _tally_locks:
			_draw_tally_lock_ribbons(lk)
		for bl in _cannon_blasts:
			_draw_cannon_blast_ribbons(bl)
		for sp in _patch_filaments:
			_draw_patch_filament_ribbons(sp)
		if _ribbon_open:
			_ribbon_mesh.surface_end()
			_ribbon_open = false


func _line(a: Vector3, b: Vector3, color: Color) -> void:
	if not _line_open:
		_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
		_line_open = true
	_mesh.surface_set_color(color)
	_mesh.surface_add_vertex(a)
	_mesh.surface_set_color(color)
	_mesh.surface_add_vertex(b)


func _quad(a0: Vector3, a1: Vector3, b1: Vector3, b0: Vector3, ca: Color, cb: Color) -> void:
	if not _ribbon_open:
		_ribbon_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		_ribbon_open = true
	_ribbon_mesh.surface_set_color(ca)
	_ribbon_mesh.surface_add_vertex(a0)
	_ribbon_mesh.surface_set_color(ca)
	_ribbon_mesh.surface_add_vertex(a1)
	_ribbon_mesh.surface_set_color(cb)
	_ribbon_mesh.surface_add_vertex(b1)
	_ribbon_mesh.surface_set_color(ca)
	_ribbon_mesh.surface_add_vertex(a0)
	_ribbon_mesh.surface_set_color(cb)
	_ribbon_mesh.surface_add_vertex(b1)
	_ribbon_mesh.surface_set_color(cb)
	_ribbon_mesh.surface_add_vertex(b0)


func _ring_band(at: Vector3, inner_r: float, outer_r: float, segments: int, c_in: Color, c_out: Color) -> void:
	for i in segments:
		var a0 := TAU * float(i) / float(segments)
		var a1 := TAU * float(i + 1) / float(segments)
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		_quad(at + d0 * inner_r, at + d1 * inner_r, at + d1 * outer_r, at + d0 * outer_r, c_in, c_out)


func _draw_tracer_lines(t: Dictionary) -> void:
	var frac := clampf(float(t["life"]) / maxf(0.001, float(t["span"])), 0.0, 1.0)
	var alpha := FlashGuard.info(0.95 * frac)
	var copper := Color(Palette.COPPER, alpha)
	var amber := Color(Palette.AMBER, alpha)
	var a: Vector3 = t["from"]
	var b: Vector3 = t["to"]
	_line(a, b, copper)
	_line(a + Vector3.UP * 0.08, b + Vector3.UP * 0.08, amber)
	var ric: Vector3 = t["ricochet_to"]
	if ric.is_finite():
		_line(b, ric, amber)
		_line(b + Vector3.UP * 0.07, ric + Vector3.UP * 0.07, copper)
		var star := 0.55 * frac + 0.15
		_line(b - Vector3.RIGHT * star, b + Vector3.RIGHT * star, amber)
		_line(b - Vector3.UP * star, b + Vector3.UP * star, amber)
		_line(b - Vector3.BACK * star, b + Vector3.BACK * star, amber)


func _draw_tracer_ribbons(t: Dictionary) -> void:
	var frac := clampf(float(t["life"]) / maxf(0.001, float(t["span"])), 0.0, 1.0)
	var alpha := FlashGuard.info(0.68 * frac)
	var a: Vector3 = t["from"]
	var b: Vector3 = t["to"]
	var dir := (b - a)
	if dir.length_squared() < 0.0001:
		return
	var side := dir.normalized().cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 0.0001 else Vector3.RIGHT
	var half_w := (0.06 + 0.10 * frac)
	var tail_c := Color(Palette.COPPER, alpha * 0.35)
	var head_c := Color(Palette.AMBER, alpha)
	_quad(a - side * half_w * 0.5, a + side * half_w * 0.5, b + side * half_w, b - side * half_w, tail_c, head_c)
	var ric: Vector3 = t["ricochet_to"]
	if ric.is_finite() and ric.distance_squared_to(b) > 0.0001:
		var rside := (ric - b).normalized().cross(Vector3.UP)
		rside = rside.normalized() if rside.length_squared() > 0.0001 else Vector3.RIGHT
		_quad(b - rside * half_w, b + rside * half_w, ric + rside * half_w * 0.4, ric - rside * half_w * 0.4, head_c, tail_c)


func _draw_pylon_ring_lines(entry: Dictionary) -> void:
	var at: Vector3 = entry["at"] + Vector3.UP * 0.35
	var radius := float(entry["radius"])
	var overcharged := bool(entry.get("overcharged", false))
	var rate := 0.0 if reduced_motion else (10.0 if overcharged else 3.5)
	var pulse := 0.78 + 0.18 * sin(_clock * rate)
	var alpha := FlashGuard.info((0.82 if overcharged else 0.42) * pulse)
	var color := Color(Palette.ARC, alpha)
	var prev := at + Vector3(radius, 0.0, 0.0)
	for i in range(1, RING_SEGMENTS + 1):
		var ang := TAU * float(i) / float(RING_SEGMENTS)
		var pt := at + Vector3(cos(ang) * radius, 0.0, sin(ang) * radius)
		_line(prev, pt, color)
		prev = pt
	var posts := 6
	for p in posts:
		var pang := TAU * float(p) / float(posts) + (0.0 if reduced_motion else _clock * 0.35)
		var base := at + Vector3(cos(pang) * radius, -0.18, sin(pang) * radius)
		_line(base, base + Vector3.UP * (0.65 if overcharged else 0.38), color)
	if overcharged:
		var inner := radius * 0.86
		var prev_in := at + Vector3(inner, 0.0, 0.0)
		var inner_col := Color(Palette.ARC, alpha * 0.7)
		for i in range(1, RING_SEGMENTS + 1):
			var ang := TAU * float(i) / float(RING_SEGMENTS)
			var pt := at + Vector3(cos(ang) * inner, 0.0, sin(ang) * inner)
			_line(prev_in, pt, inner_col)
			prev_in = pt


func _draw_pylon_ring_ribbons(entry: Dictionary) -> void:
	var at: Vector3 = entry["at"] + Vector3.UP * 0.32
	var radius := float(entry["radius"])
	var overcharged := bool(entry.get("overcharged", false))
	var alpha := FlashGuard.info(0.36 if overcharged else 0.22)
	var band_w := 0.26 if overcharged else 0.16
	_ring_band(at, maxf(0.05, radius - band_w), radius, RING_SEGMENTS,
		Color(Palette.ARC, alpha * 0.25), Color(Palette.ARC, alpha))


func _draw_kest_trace_lines(trace: Dictionary) -> void:
	var flicker := 1.0 if reduced_motion else (0.75 + 0.25 * sin(_clock * 14.0))
	var alpha := FlashGuard.info(0.85 * flicker)
	var amber := Color(Palette.AMBER, alpha)
	var spark_col := Color(Palette.SAND, alpha)
	for seg in trace.get("wall_traces", []):
		var a: Vector3 = seg["from"]
		var b: Vector3 = seg["to"]
		_line(a, b, amber)
		var travel := 0.5 if reduced_motion else fposmod(_clock * 2.2, 1.0)
		var bead := a.lerp(b, travel)
		_line(bead - Vector3.UP * 0.16, bead + Vector3.UP * 0.16, spark_col)
	for w in trace.get("weak_points", []):
		var at: Vector3 = w["at"]
		var r := maxf(0.45, float(w.get("radius", 0.5)) * 1.15)
		_draw_amber_diamond(at, r, amber)
	for s in trace.get("destructible_seams", []):
		var at: Vector3 = s["at"]
		var bounds: AABB = s.get("bounds", AABB(at - Vector3.ONE, Vector3.ONE * 2.0))
		var half_h := clampf(bounds.size.y * 0.4, 0.6, 2.4)
		_line(at - Vector3.UP * half_h, at + Vector3.UP * half_h, amber)
		_draw_amber_diamond(at, 0.75, spark_col)


func _draw_kest_trace_ribbons(trace: Dictionary) -> void:
	var alpha := FlashGuard.info(0.34)
	var c_in := Color(Palette.AMBER, alpha * 0.35)
	var c_out := Color(Palette.SAND, alpha)
	for w in trace.get("weak_points", []):
		var at: Vector3 = w["at"]
		var r := maxf(0.38, float(w.get("radius", 0.5)) * 0.9)
		_ring_band(at, r * 0.65, r, 12, c_in, c_out)


func _draw_amber_diamond(at: Vector3, r: float, color: Color) -> void:
	var top := at + Vector3.UP * r
	var bot := at - Vector3.UP * r
	var l := at - Vector3.RIGHT * r
	var rt := at + Vector3.RIGHT * r
	var f := at - Vector3.BACK * r
	var bk := at + Vector3.BACK * r
	_line(top, l, color)
	_line(top, rt, color)
	_line(bot, l, color)
	_line(bot, rt, color)
	_line(top, f, color)
	_line(top, bk, color)
	_line(bot, f, color)
	_line(bot, bk, color)


func _draw_tarn_slash_lines(s: Dictionary) -> void:
	var frac := clampf(float(s["life"]) / maxf(0.001, float(s["span"])), 0.0, 1.0)
	var alpha := FlashGuard.info(0.92 * frac)
	var a: Vector3 = s["from"] + Vector3.UP * 0.55
	var b: Vector3 = s["to"] + Vector3.UP * 0.55
	var span := b - a
	if span.length_squared() < 0.0001:
		return
	var dir := span.normalized()
	var side := Vector3(-dir.z, 0.0, dir.x).normalized()
	var width := float(s["width"])
	var heavy := bool(s["heavy"])
	var col := Color(Palette.RUST, alpha)
	var glint := Color(Palette.STEEL, alpha)
	for blade in [-1.0, 0.0, 1.0]:
		var b_val := float(blade)
		var lat := side * b_val * (width * 0.32)
		var lift := Vector3.UP * (0.14 * (1.0 - absf(b_val)) + (0.12 if heavy else 0.0))
		var prev := a + lat + lift
		var steps := 8
		for i in range(1, steps + 1):
			var u := float(i) / float(steps)
			var bow := side * sin(u * PI) * width * 0.22 * (1.0 if b_val >= 0.0 else -1.0)
			var pt := a.lerp(b, u) + lat + lift + bow
			_line(prev, pt, glint if b_val == 0.0 else col)
			prev = pt


func _draw_tarn_slash_ribbons(s: Dictionary) -> void:
	var frac := clampf(float(s["life"]) / maxf(0.001, float(s["span"])), 0.0, 1.0)
	var alpha := FlashGuard.info((0.78 if bool(s["heavy"]) else 0.62) * frac)
	var a: Vector3 = s["from"] + Vector3.UP * 0.52
	var b: Vector3 = s["to"] + Vector3.UP * 0.52
	var span := b - a
	if span.length_squared() < 0.0001:
		return
	var dir := span.normalized()
	var side := Vector3(-dir.z, 0.0, dir.x).normalized()
	var width := float(s["width"])
	var steps := 8
	for blade in [-1.0, 0.0, 1.0]:
		var b_val := float(blade)
		var lat := side * b_val * (width * 0.32)
		var lift := Vector3.UP * (0.14 * (1.0 - absf(b_val)))
		var rib_w := width * (0.11 if b_val == 0.0 else 0.075) * (0.55 + 0.45 * frac)
		var base_col: Color = Palette.STEEL if b_val == 0.0 else Palette.RUST
		for i in steps:
			var u0 := float(i) / float(steps)
			var u1 := float(i + 1) / float(steps)
			var bow0 := side * sin(u0 * PI) * width * 0.22 * (1.0 if b_val >= 0.0 else -1.0)
			var bow1 := side * sin(u1 * PI) * width * 0.22 * (1.0 if b_val >= 0.0 else -1.0)
			var p0 := a.lerp(b, u0) + lat + lift + bow0
			var p1 := a.lerp(b, u1) + lat + lift + bow1
			var taper0 := sin(u0 * PI) * rib_w
			var taper1 := sin(u1 * PI) * rib_w
			var c0 := Color(base_col, alpha * (0.25 + 0.75 * u0))
			var c1 := Color(base_col, alpha * (0.25 + 0.75 * u1))
			_quad(p0 - side * taper0, p0 + side * taper0, p1 + side * taper1, p1 - side * taper1, c0, c1)


func _draw_tally_lock_lines(lk: Dictionary) -> void:
	var frac := clampf(float(lk["life"]) / maxf(0.001, float(lk["span"])), 0.0, 1.0)
	var alpha := FlashGuard.info(0.92 * frac)
	var at: Vector3 = lk["at"] + Vector3.UP * 0.24
	var r := float(lk["radius"])
	var settled := bool(lk["settled"])
	var spin := 0.0 if reduced_motion else _clock * (1.6 if settled else 0.8)
	var col := Color(lk["color"], alpha)
	var accent := Color(lk["accent"], alpha)
	var sides := 8
	for i in sides:
		var a0 := spin + TAU * float(i) / float(sides)
		var a1 := spin + TAU * float(i + 1) / float(sides)
		var p0 := at + Vector3(cos(a0) * r, 0.0, sin(a0) * r)
		var p1 := at + Vector3(cos(a1) * r, 0.0, sin(a1) * r)
		_line(p0, p1, col)
		if i % 2 == 0:
			var tick_in := at + Vector3(cos(a0) * (r * 0.78), 0.0, sin(a0) * (r * 0.78))
			var tick_out := at + Vector3(cos(a0) * (r * 1.12), 0.0, sin(a0) * (r * 1.12))
			_line(tick_in, tick_out, accent)
	for target in lk.get("links", []):
		var to: Vector3 = (target as Vector3) + Vector3.UP * 0.45
		var mid := at.lerp(to, 0.5) + Vector3.UP * 0.55
		_line(at, mid, accent)
		_line(mid, to, col)


func _draw_tally_lock_ribbons(lk: Dictionary) -> void:
	var frac := clampf(float(lk["life"]) / maxf(0.001, float(lk["span"])), 0.0, 1.0)
	var alpha := FlashGuard.info(0.55 * frac)
	var at: Vector3 = lk["at"] + Vector3.UP * 0.22
	var r := float(lk["radius"])
	var col_in := Color(lk["accent"], alpha * 0.35)
	var col_out := Color(lk["color"], alpha)
	_ring_band(at, maxf(0.05, r * 0.88), r, 8, col_in, col_out)


func _draw_cannon_blast_lines(bl: Dictionary) -> void:
	var frac := clampf(float(bl["life"]) / maxf(0.001, float(bl["span"])), 0.0, 1.0)
	var progress := 1.0 - frac
	var alpha := FlashGuard.info(0.95 * frac)
	var at: Vector3 = bl["at"] + Vector3.UP * 0.25
	var max_r := float(bl["radius"])
	var cur_r := max_r * (0.28 + 0.72 * (1.0 - pow(1.0 - progress, 2.0)))
	var heavy := bool(bl["heavy"])
	var col := Color(Palette.ANCIENT, alpha)
	var brass := Color(Palette.BRASS, alpha * 0.85)
	var spokes := 12 if heavy else 8
	for i in spokes:
		var ang := TAU * float(i) / float(spokes)
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		_line(at + dir * (cur_r * 0.35), at + dir * cur_r, col if i % 2 == 0 else brass)
	var plume_h := (2.6 if heavy else 1.6) * frac
	var fwd: Vector3 = bl["forward"]
	_line(at, at + Vector3.UP * plume_h + fwd * (0.9 * progress), col)
	_line(at + Vector3.UP * 0.2, at + fwd * (cur_r * 0.85) + Vector3.UP * (plume_h * 0.5), brass)


func _draw_cannon_blast_ribbons(bl: Dictionary) -> void:
	var frac := clampf(float(bl["life"]) / maxf(0.001, float(bl["span"])), 0.0, 1.0)
	var progress := 1.0 - frac
	var alpha := FlashGuard.info((0.72 if bool(bl["heavy"]) else 0.55) * frac)
	var at: Vector3 = bl["at"] + Vector3.UP * 0.2
	var max_r := float(bl["radius"])
	var cur_r := max_r * (0.28 + 0.72 * (1.0 - pow(1.0 - progress, 2.0)))
	var band := maxf(0.22, max_r * 0.14 * frac)
	_ring_band(at, maxf(0.05, cur_r - band), cur_r, 28,
		Color(Palette.BRASS, alpha * 0.35), Color(Palette.ANCIENT, alpha))
	if bool(bl["heavy"]):
		var inner_r := cur_r * 0.62
		_ring_band(at + Vector3.UP * 0.08, maxf(0.04, inner_r - band * 0.6), inner_r, 24,
			Color(Palette.ANCIENT, alpha * 0.2), Color(Palette.BRASS, alpha * 0.75))


func _draw_patch_filament_lines(sp: Dictionary) -> void:
	var frac := clampf(float(sp["life"]) / maxf(0.001, float(sp["span"])), 0.0, 1.0)
	var alpha := FlashGuard.info(0.92 * frac)
	var a: Vector3 = sp["from"] + Vector3.UP * 0.45
	var b: Vector3 = sp["to"] + Vector3.UP * 0.45
	var span := b - a
	var dist := span.length()
	if dist < 0.05:
		return
	var dir := span / dist
	var right := dir.cross(Vector3.UP)
	right = right.normalized() if right.length_squared() > 0.0001 else Vector3.RIGHT
	var up := right.cross(dir).normalized()
	var col_a := Color(sp["color"], alpha)
	var col_b := Color(sp["accent"], alpha)
	var steps := clampi(int(dist * 2.5), 8, 20)
	var phase := 0.0 if reduced_motion else _clock * 8.0
	var amp := 0.16 * (1.0 if bool(sp["energized"]) else 0.6)
	var prev_a := a
	var prev_b := a
	for i in range(1, steps + 1):
		var u := float(i) / float(steps)
		var env := sin(u * PI)
		var theta := u * TAU * 2.5 - phase
		var offset := (right * cos(theta) + up * sin(theta)) * (amp * env)
		var pa := a.lerp(b, u) + offset
		var pb := a.lerp(b, u) - offset
		_line(prev_a, pa, col_a)
		_line(prev_b, pb, col_b)
		prev_a = pa
		prev_b = pb
	var pulse_u := 0.5 if reduced_motion else fposmod(_clock * 2.6, 1.0)
	var node_at := a.lerp(b, pulse_u)
	_draw_amber_diamond(node_at, 0.24 + 0.10 * frac, col_b)


func _draw_patch_filament_ribbons(sp: Dictionary) -> void:
	var frac := clampf(float(sp["life"]) / maxf(0.001, float(sp["span"])), 0.0, 1.0)
	var alpha := FlashGuard.info(0.48 * frac)
	var a: Vector3 = sp["from"] + Vector3.UP * 0.45
	var b: Vector3 = sp["to"] + Vector3.UP * 0.45
	var span := b - a
	if span.length_squared() < 0.0025:
		return
	var right := span.normalized().cross(Vector3.UP)
	right = right.normalized() if right.length_squared() > 0.0001 else Vector3.RIGHT
	var half_w := 0.09 * frac
	var c0 := Color(sp["color"], alpha)
	var c1 := Color(sp["accent"], alpha)
	_quad(a - right * half_w, a + right * half_w, b + right * half_w, b - right * half_w, c0, c1)
