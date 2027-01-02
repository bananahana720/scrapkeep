extends RefCounted

const Palette := preload("res://src/core/palette.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const BodyPixels := preload("res://src/core/body_pixels.gd")
const HordePool := preload("res://src/combat/horde_pool.gd")

const DROOP_PITCH_DEG := 24.0
const DROOP_DROP_SHARE := 0.22
const DROOP_RATE := 7.0
const SHIVER_HZ := 38.0
const SHIVER_AMP := 0.035
const TWITCH_HZ := 23.0
const ARC_STEP_S := 0.075

static var _status_mats: Dictionary[String, StandardMaterial3D] = {}
static var _crack_fracture_mesh_cache: ArrayMesh = null
static var _frost_collar_mesh_cache: ArrayMesh = null
static var _frost_glaze_mesh_cache: ArrayMesh = null
static var _arc_horns_mesh_cache: ArrayMesh = null
static var _slag_seams_mesh_cache: ArrayMesh = null
static var _target_chevron_mesh_cache: ArrayMesh = null
static var _heat_wisp_mesh_cache: ArrayMesh = null

var active: Dictionary = {}
var external: Dictionary = {}
var dense := false
var clock := 0.0
var arc_tick := 0.0
var droop := 0.0
var rig: Node3D = null
var parts: Dictionary[String, MeshInstance3D] = {}
var arc_mesh: ImmediateMesh = null
var arc_rng := RandomNumberGenerator.new()


func node() -> Node3D:
	return rig if is_instance_valid(rig) else null


func set_external(status_id: String, on: bool) -> void:
	if on:
		external[status_id] = true
	else:
		var _erased := external.erase(status_id)


func set_externals(statuses: Dictionary, is_dense: bool) -> void:
	external = statuses.duplicate()
	dense = is_dense


func is_active(status_id: String) -> bool:
	return bool(active.get(status_id, false))


func active_copy() -> Dictionary:
	return active.duplicate()


func hide_rig(clear_arc := false) -> void:
	if not is_instance_valid(rig):
		return
	rig.visible = false
	if clear_arc and arc_mesh != null:
		arc_mesh.clear_surfaces()


func reset_state() -> void:
	active.clear()
	external.clear()
	droop = 0.0
	dense = false


func release_to_pool(pool: HordePool) -> void:
	if is_instance_valid(rig):
		if pool != null and parts.size() >= 7 and pool.release_status_rig(rig):
			rig = null
			parts.clear()
			arc_mesh = null
			return
		rig.queue_free()
	rig = null
	parts.clear()
	arc_mesh = null


func update_state(dt: float, own_flags: Dictionary, line_held: bool, hang_share: float) -> bool:
	var merged := external.duplicate()
	for k: String in own_flags:
		merged[k] = true
	active = merged
	var want_droop := 0.0 if line_held else (1.0 if bool(active.get("stagger", false)) else hang_share)
	if line_held or dt <= 0.0:
		droop = want_droop
		if dt > 0.0:
			clock += dt
	else:
		droop = move_toward(droop, want_droop, dt * DROOP_RATE)
		clock += dt
	if active.is_empty():
		hide_rig(true)
		return false
	return true


func sync_visuals(dt: float, parent: Node3D, pool: HordePool, dims: Vector3, low_prio_rank: int,
		motion_on: bool, colors: Dictionary) -> void:
	var frost_on := bool(active.get("frost", false))
	var arc_on := bool(active.get("arc", false))
	var slag_on := bool(active.get("slag", false))
	var stagger_on := bool(active.get("stagger", false))
	var r := maxf(dims.x / dims.z, 0.7)
	var h := maxf(dims.y / dims.z, 0.9)
	_ensure_rig(parent, pool, dims.x, r, h, frost_on, arc_on, slag_on, stagger_on, colors)
	rig.visible = true
	var energy_scale := FlashGuard.info(1.0)
	_sync_frost(frost_on)
	_sync_arc(dt, arc_on, low_prio_rank, dims, motion_on, energy_scale)
	_sync_slag(slag_on, low_prio_rank, dims.y / dims.z, motion_on, energy_scale)
	var stagger_fracture: MeshInstance3D = parts.get("stagger_fracture")
	if stagger_fracture != null:
		stagger_fracture.visible = stagger_on


func pose_transform(half_height: float, body_size: float, motion_on: bool) -> Transform3D:
	if active.is_empty() and droop <= 0.001:
		return Transform3D.IDENTITY
	var offset := Vector3.ZERO
	var rot := Basis.IDENTITY
	if droop > 0.001:
		var pitch := deg_to_rad(DROOP_PITCH_DEG) * droop
		var sway := deg_to_rad(5.5) * sin(clock * 3.6) * droop if motion_on else 0.0
		rot = Basis(Vector3.RIGHT, pitch) * Basis(Vector3.FORWARD, sway)
		offset.y -= half_height / body_size * DROOP_DROP_SHARE * droop
	if motion_on and bool(active.get("frost", false)):
		offset.x += sin(clock * SHIVER_HZ) * SHIVER_AMP
		offset.z += cos(clock * SHIVER_HZ * 1.27) * SHIVER_AMP * 0.65
	if motion_on and bool(active.get("arc", false)):
		var pulse := sin(clock * TWITCH_HZ)
		if absf(pulse) > 0.82:
			var twitch := signf(pulse) * deg_to_rad(4.2)
			rot = rot * Basis(Vector3.UP, twitch) * Basis(Vector3.FORWARD, twitch * 0.55)
	return Transform3D(rot, offset)


func _sync_frost(frost_on: bool) -> void:
	var frost_collar: MeshInstance3D = parts.get("frost_collar")
	if frost_collar != null:
		frost_collar.visible = frost_on
		if frost_on:
			var fmat := frost_collar.material_override as StandardMaterial3D
			if fmat != null:
				fmat.emission_energy_multiplier = FlashGuard.info(0.75)
	var frost_glaze: MeshInstance3D = parts.get("frost_glaze")
	if frost_glaze != null:
		frost_glaze.visible = frost_on and not dense
		if frost_glaze.visible:
			var gmat := frost_glaze.material_override as StandardMaterial3D
			if gmat != null:
				gmat.emission_energy_multiplier = FlashGuard.info(0.65)


func _sync_arc(dt: float, arc_on: bool, low_prio_rank: int, dims: Vector3, motion_on: bool, energy_scale: float) -> void:
	var arc_horns: MeshInstance3D = parts.get("arc_horns")
	if arc_horns != null:
		arc_horns.visible = arc_on
		if arc_on:
			var amat := arc_horns.material_override as StandardMaterial3D
			if amat != null:
				amat.emission_energy_multiplier = FlashGuard.info(1.8)
	var arc_lines: MeshInstance3D = parts.get("arc_lines")
	var arc_lines_on := arc_on and not (low_prio_rank >= 3)
	if arc_lines == null:
		return
	arc_lines.visible = arc_lines_on
	if arc_lines_on:
		var step_s := FlashGuard.period(ARC_STEP_S)
		arc_tick += dt
		var need_init := arc_mesh != null and arc_mesh.get_surface_count() == 0
		if need_init or (dt > 0.0 and arc_tick >= step_s):
			arc_tick = 0.0
			_rebuild_arc_filaments(dims, motion_on, energy_scale)
	elif arc_mesh != null and arc_mesh.get_surface_count() > 0:
		arc_mesh.clear_surfaces()


func _sync_slag(slag_on: bool, low_prio_rank: int, norm_half_h: float, motion_on: bool, energy_scale: float) -> void:
	var slag_seams: MeshInstance3D = parts.get("slag_seams")
	if slag_seams != null:
		slag_seams.visible = slag_on
		if slag_on:
			var pulse := 1.0 + (0.16 * sin(clock * 5.2) if motion_on and not FlashGuard.on else 0.0)
			var smat := slag_seams.material_override as StandardMaterial3D
			if smat != null:
				smat.emission_energy_multiplier = FlashGuard.spike(0.8, 2.0 * energy_scale * pulse)
	_sync_slag_extras(slag_on, low_prio_rank, norm_half_h, motion_on)


func _sync_slag_extras(slag_on: bool, low_prio_rank: int, norm_half_h: float, motion_on: bool) -> void:
	var target_chevron: MeshInstance3D = parts.get("target_chevron")
	if target_chevron != null:
		var show_chev := slag_on and not (low_prio_rank >= 4)
		target_chevron.visible = show_chev
		if show_chev:
			var bob := 0.10 * sin(clock * 4.4) if motion_on else 0.0
			target_chevron.position.y = norm_half_h + 0.78 + bob
			if motion_on:
				target_chevron.rotation.y = clock * 1.4
	var heat_wisp: MeshInstance3D = parts.get("heat_wisp")
	if heat_wisp != null:
		heat_wisp.visible = slag_on and not dense
		if heat_wisp.visible:
			var rise := fmod(clock * 0.55, 0.35) if motion_on else 0.12
			heat_wisp.position.y = norm_half_h * 0.55 + rise
			heat_wisp.rotation.y = clock * 0.9 if motion_on else 0.0


func _ensure_rig(parent: Node3D, pool: HordePool, radius: float, r: float, h: float,
		frost_on: bool, arc_on: bool, slag_on: bool, stagger_on: bool, colors: Dictionary) -> void:
	if not is_instance_valid(rig):
		_acquire_or_create_rig(parent, pool, radius, r, h)
	var build_all := pool != null
	if (frost_on or build_all) and not parts.has("frost_collar"):
		_add_frost_parts(r, h, colors)
	if (arc_on or build_all) and not parts.has("arc_horns"):
		_add_arc_parts(r, h, colors)
	if (slag_on or build_all) and not parts.has("slag_seams"):
		_add_slag_parts(r, h, colors)
	if (stagger_on or build_all) and not parts.has("stagger_fracture"):
		_add_stagger_part(r, h, colors)


func _acquire_or_create_rig(parent: Node3D, pool: HordePool, radius: float, r: float, h: float) -> void:
	arc_rng.seed = 0x57A7 + int(radius * 100.0)
	var pooled_rig: Node3D = pool.acquire_status_rig() if pool != null else null
	if pooled_rig != null:
		rig = pooled_rig
		parent.add_child(pooled_rig)
		parts = {
			"frost_collar": pooled_rig.get_node_or_null("FrostRimeCollar") as MeshInstance3D,
			"frost_glaze": pooled_rig.get_node_or_null("FrostRimGlaze") as MeshInstance3D,
			"arc_horns": pooled_rig.get_node_or_null("GalvanicSparks") as MeshInstance3D,
			"arc_lines": pooled_rig.get_node_or_null("ArcFilaments") as MeshInstance3D,
			"slag_seams": pooled_rig.get_node_or_null("SlagMoltenSeams") as MeshInstance3D,
			"target_chevron": pooled_rig.get_node_or_null("ExposedTargetChevron") as MeshInstance3D,
			"heat_wisp": pooled_rig.get_node_or_null("SlagHeatWisp") as MeshInstance3D,
			"stagger_fracture": pooled_rig.get_node_or_null("StaggerFractureChevron") as MeshInstance3D,
		}
		var arc_node: MeshInstance3D = parts.get("arc_lines")
		arc_mesh = arc_node.mesh as ImmediateMesh if arc_node != null else null
		_rescale(r, h)
		return
	var created := Node3D.new()
	created.name = "DiegeticStatusRig"
	parent.add_child(created)
	rig = created
	parts = {}
	arc_mesh = null


func _make_part(part_name: String, mesh: Mesh, mat: Material, scale_v: Vector3, pos_v: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = part_name
	mi.mesh = mesh
	mi.scale = scale_v
	mi.position = pos_v
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	rig.add_child(mi)
	return mi


func _add_frost_parts(r: float, h: float, colors: Dictionary) -> void:
	parts["frost_collar"] = _make_part("FrostRimeCollar", frost_collar_mesh(),
		status_mat("frost_collar", colors),
		Vector3(r * 1.06, h * 0.72, r * 1.06), Vector3(0.0, h * 0.34, 0.0))
	parts["frost_glaze"] = _make_part("FrostRimGlaze", frost_glaze_mesh(),
		status_mat("frost_glaze", colors),
		Vector3(r * 1.14, h * 0.96, r * 1.14), Vector3.ZERO)


func _add_arc_parts(r: float, h: float, colors: Dictionary) -> void:
	parts["arc_horns"] = _make_part("GalvanicSparks", arc_horns_mesh(),
		status_mat("arc_horns", colors),
		Vector3(r * 1.05, h * 0.85, r * 1.05), Vector3(0.0, h * 0.12, 0.0))
	arc_mesh = ImmediateMesh.new()
	parts["arc_lines"] = _make_part("ArcFilaments", arc_mesh,
		status_mat("arc_lines", colors),
		Vector3.ONE, Vector3.ZERO)


func _add_slag_parts(r: float, h: float, colors: Dictionary) -> void:
	parts["slag_seams"] = _make_part("SlagMoltenSeams", slag_seams_mesh(),
		status_mat("slag_seams", colors),
		Vector3(r * 0.98, h * 0.88, r * 0.98), Vector3.ZERO)
	parts["target_chevron"] = _make_part("ExposedTargetChevron", target_chevron_mesh(),
		status_mat("target_chevron", colors),
		Vector3.ONE * clampf(r * 0.72, 0.65, 1.35), Vector3(0.0, h + 0.78, 0.0))
	parts["heat_wisp"] = _make_part("SlagHeatWisp", heat_wisp_mesh(),
		status_mat("heat_wisp", colors),
		Vector3(r * 0.85, h * 0.65, r * 0.85), Vector3(0.0, h * 0.55, 0.0))


func _add_stagger_part(r: float, h: float, colors: Dictionary) -> void:
	parts["stagger_fracture"] = _make_part("StaggerFractureChevron", crack_fracture_mesh(),
		status_mat("stagger_fracture", colors),
		Vector3.ONE * clampf(r * 1.15, 0.95, 1.75), Vector3(0.0, h * 0.95, -r * 0.65))


func _rescale(r: float, h: float) -> void:
	var specs: Array = [
		["frost_collar", Vector3(r * 1.06, h * 0.72, r * 1.06), Vector3(0.0, h * 0.34, 0.0)],
		["frost_glaze", Vector3(r * 1.14, h * 0.96, r * 1.14), Vector3.INF],
		["arc_horns", Vector3(r * 1.05, h * 0.85, r * 1.05), Vector3(0.0, h * 0.12, 0.0)],
		["slag_seams", Vector3(r * 0.98, h * 0.88, r * 0.98), Vector3.INF],
		["target_chevron", Vector3.ONE * clampf(r * 0.72, 0.65, 1.35), Vector3(0.0, h + 0.78, 0.0)],
		["heat_wisp", Vector3(r * 0.85, h * 0.65, r * 0.85), Vector3(0.0, h * 0.55, 0.0)],
		["stagger_fracture", Vector3.ONE * clampf(r * 1.15, 0.95, 1.75), Vector3(0.0, h * 0.95, -r * 0.65)],
	]
	for spec: Array in specs:
		var node_part: Node3D = parts.get(String(spec[0]))
		if node_part == null:
			continue
		node_part.scale = spec[1]
		var pos_v: Vector3 = spec[2]
		if pos_v.is_finite():
			node_part.position = pos_v


func _rebuild_arc_filaments(dims: Vector3, motion_on: bool, energy_scale: float) -> void:
	if arc_mesh == null:
		return
	arc_mesh.clear_surfaces()
	var strands := 2 if dense else 4
	var r := maxf(dims.x / dims.z, 0.7) * 1.16
	var h := maxf(dims.y / dims.z, 0.9) * 0.82
	if not motion_on:
		arc_rng.seed = 0x57A7 + int(dims.x * 100.0)
	if strands <= 0:
		return
	arc_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for s in strands:
		_append_arc_strand(s, strands, r, h, motion_on, energy_scale)
	arc_mesh.surface_end()


func _append_arc_strand(s: int, strands: int, r: float, h: float, motion_on: bool, energy_scale: float) -> void:
	var a0 := TAU * float(s) / float(strands) + (arc_rng.randf_range(-0.35, 0.35) if motion_on else 0.0)
	var a1 := a0 + PI * 0.72 + (arc_rng.randf_range(-0.25, 0.25) if motion_on else 0.0)
	var y0 := lerpf(-h * 0.45, h * 0.55, float(s) / float(maxi(1, strands - 1)))
	var y1 := -y0 * 0.65 + h * 0.25
	var col: Color = Palette.ARC if s % 2 == 0 else Palette.ANCIENT
	var c := Color(col.r, col.g, col.b, clampf(0.95 * energy_scale, 0.25, 1.0))
	var prev := Vector3(cos(a0) * r, y0, sin(a0) * r)
	var steps := 5
	for k in range(1, steps + 1):
		var t := float(k) / float(steps)
		var ang := lerpf(a0, a1, t)
		var rad := r * (1.0 + (0.22 * sin(t * PI) if k < steps else 0.0))
		var pt := Vector3(cos(ang) * rad, lerpf(y0, y1, t), sin(ang) * rad)
		if k < steps:
			pt += Vector3(
				arc_rng.randf_range(-0.18, 0.18),
				arc_rng.randf_range(-0.18, 0.18),
				arc_rng.randf_range(-0.18, 0.18)
			) * r
		arc_mesh.surface_set_color(c)
		arc_mesh.surface_add_vertex(prev)
		arc_mesh.surface_set_color(c)
		arc_mesh.surface_add_vertex(pt)
		prev = pt


static func status_mat(key: String, colors: Dictionary) -> StandardMaterial3D:
	if _status_mats.has(key):
		return _status_mats[key]
	var mat := _build_status_mat(key, colors)
	BodyPixels.mark(mat)
	_status_mats[key] = mat
	return mat


static func _build_status_mat(key: String, colors: Dictionary) -> StandardMaterial3D:
	match key:
		"frost_collar":
			var mat := Palette.solid(Palette.ICE.lerp(Palette.LEDGER_CREAM, 0.32), 0.0, false)
			mat.roughness = 0.24
			mat.metallic = 0.14
			mat.emission_enabled = true
			mat.emission = Palette.ICE
			mat.emission_energy_multiplier = 0.75
			return mat
		"frost_glaze":
			var mat := Palette.solid(Color(Palette.ICE.r, Palette.ICE.g, Palette.ICE.b, 0.28), 0.0, false)
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			mat.roughness = 0.15
			mat.emission_enabled = true
			mat.emission = Palette.ICE
			mat.emission_energy_multiplier = 0.65
			return mat
		"arc_horns":
			var mat := Palette.solid(Palette.ARC.lerp(Palette.ANCIENT, 0.35), 0.0, false)
			mat.roughness = 0.25
			mat.emission_enabled = true
			mat.emission = Palette.ARC.lerp(Palette.ANCIENT, 0.45)
			mat.emission_energy_multiplier = FlashGuard.emit(1.8)
			return mat
		"arc_lines":
			var mat := Palette.unshaded(Color.WHITE)
			mat.vertex_color_use_as_albedo = true
			mat.vertex_color_is_srgb = true
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			return mat
		"slag_seams":
			var mat := Palette.solid(colors.get("seam_albedo", Palette.RUST), 0.0, false)
			mat.roughness = 0.28
			mat.emission_enabled = true
			mat.emission = colors.get("seam_emit", Palette.SODIUM)
			mat.emission_energy_multiplier = FlashGuard.emit(2.0)
			return mat
		"target_chevron":
			return Palette.unshaded(colors.get("chevron", Palette.SODIUM))
		"heat_wisp":
			var wisp_col: Color = colors.get("wisp", Palette.SODIUM)
			var mat := Palette.solid(Color(wisp_col.r, wisp_col.g, wisp_col.b, 0.42), 0.0, false)
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			mat.emission_enabled = true
			mat.emission = wisp_col
			mat.emission_energy_multiplier = 0.9
			return mat
		"stagger_fracture":
			return Palette.unshaded(EventKinds.state_color("will_break"))
		_:
			return Palette.solid(Color.WHITE, 0.0, false)


static func warm_views(colors: Dictionary) -> Array[Node3D]:
	var specs: Array = [
		[frost_collar_mesh(), "frost_collar"],
		[frost_glaze_mesh(), "frost_glaze"],
		[arc_horns_mesh(), "arc_horns"],
		[slag_seams_mesh(), "slag_seams"],
		[target_chevron_mesh(), "target_chevron"],
		[heat_wisp_mesh(), "heat_wisp"],
		[crack_fracture_mesh(), "stagger_fracture"],
	]
	var out: Array[Node3D] = []
	for s: Array in specs:
		var mi := MeshInstance3D.new()
		mi.mesh = s[0]
		mi.material_override = status_mat(String(s[1]), colors)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.set_meta("no_shadow", true)
		out.append(mi)
	var lines := MeshInstance3D.new()
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	im.surface_set_color(Palette.ARC)
	im.surface_add_vertex(Vector3.ZERO)
	im.surface_set_color(Palette.ARC)
	im.surface_add_vertex(Vector3.UP)
	im.surface_end()
	lines.mesh = im
	lines.material_override = status_mat("arc_lines", colors)
	lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lines.set_meta("no_shadow", true)
	out.append(lines)
	return out


static func _oct_ring(center: Vector3, hx: float, hz: float, ch: float, basis: Basis) -> Array[Vector3]:
	var cx := minf(ch, hx * 0.48)
	var cz := minf(ch, hz * 0.48)
	var local: Array[Vector3] = [
		Vector3(hx, 0.0, hz - cz),
		Vector3(hx - cx, 0.0, hz),
		Vector3(-hx + cx, 0.0, hz),
		Vector3(-hx, 0.0, hz - cz),
		Vector3(-hx, 0.0, -hz + cz),
		Vector3(-hx + cx, 0.0, -hz),
		Vector3(hx - cx, 0.0, -hz),
		Vector3(hx, 0.0, -hz + cz),
	]
	var out: Array[Vector3] = []
	for p in local:
		out.append(center + basis * p)
	return out


static func _ring_center(ring: Array[Vector3]) -> Vector3:
	var sum := Vector3.ZERO
	for p in ring:
		sum += p
	return sum / float(maxi(1, ring.size()))


static func _append_loft(st: SurfaceTool, rings: Array, cap_bottom := true, cap_top := true) -> void:
	if rings.size() < 2:
		return
	var centers: Array[Vector3] = []
	for r: Array[Vector3] in rings:
		centers.append(_ring_center(r))
	var first_ring: Array = rings[0]
	var n: int = first_ring.size()
	for i in range(rings.size() - 1):
		var r0: Array[Vector3] = rings[i]
		var r1: Array[Vector3] = rings[i + 1]
		var seg_mid := (centers[i] + centers[i + 1]) * 0.5
		for k in n:
			var k1 := (k + 1) % n
			var a := r0[k]
			var b := r0[k1]
			var c := r1[k1]
			var d := r1[k]
			var outward := (a + b + c + d) * 0.25 - seg_mid
			_append_tri(st, a, d, c, outward)
			_append_tri(st, a, c, b, outward)
	if cap_bottom:
		var r_bot: Array[Vector3] = rings[0]
		var c_bot := centers[0]
		var bot_out := c_bot - centers[1]
		for k in n:
			_append_tri(st, c_bot, r_bot[k], r_bot[(k + 1) % n], bot_out)
	if cap_top:
		var r_top: Array[Vector3] = rings[rings.size() - 1]
		var c_top := centers[rings.size() - 1]
		var top_out := c_top - centers[rings.size() - 2]
		for k in n:
			_append_tri(st, c_top, r_top[(k + 1) % n], r_top[k], top_out)


static func _append_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3) -> void:
	var norm := (c - a).cross(b - a)
	if norm.length_squared() <= 1e-10:
		return
	if norm.dot(outward) < 0.0:
		var tmp := b
		b = c
		c = tmp
		norm = -norm
	st.set_normal(norm.normalized())
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


static func _append_jagged_ribbon(st: SurfaceTool, points: Array[Vector3], widths: Array[float], half_depth := 0.032, plane_normal := Vector3.BACK) -> void:
	var n := plane_normal.normalized()
	for i in range(points.size() - 1):
		var p0 := points[i]
		var p1 := points[i + 1]
		var seg := p1 - p0
		if seg.length_squared() <= 1e-8:
			continue
		var dir := seg.normalized()
		var perp := n.cross(dir)
		if perp.length_squared() <= 1e-8:
			perp = Vector3.UP.cross(dir)
		perp = perp.normalized()
		var w0 := widths[i]
		var w1 := widths[i + 1]
		var depth_vec := n * half_depth
		var f0a := p0 + perp * w0 + depth_vec
		var f0b := p0 - perp * w0 + depth_vec
		var f1a := p1 + perp * w1 + depth_vec
		var f1b := p1 - perp * w1 + depth_vec
		var b0a := p0 + perp * w0 - depth_vec
		var b0b := p0 - perp * w0 - depth_vec
		var b1a := p1 + perp * w1 - depth_vec
		var b1b := p1 - perp * w1 - depth_vec
		_append_tri(st, f0a, f1a, f1b, n)
		_append_tri(st, f0a, f1b, f0b, n)
		_append_tri(st, b0a, b1b, b1a, -n)
		_append_tri(st, b0a, b0b, b1b, -n)
		_append_tri(st, f0a, b0a, b1a, perp)
		_append_tri(st, f0a, b1a, f1a, perp)
		_append_tri(st, f0b, f1b, b1b, -perp)
		_append_tri(st, f0b, b1b, b0b, -perp)


static func crack_fracture_mesh() -> ArrayMesh:
	if _crack_fracture_mesh_cache != null:
		return _crack_fracture_mesh_cache
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var spine: Array[Vector3] = [
		Vector3(-0.46, 0.46, 0.0),
		Vector3(-0.04, 0.16, 0.0),
		Vector3(-0.28, -0.02, 0.0),
		Vector3(0.18, -0.24, 0.0),
		Vector3(0.46, -0.48, 0.0),
	]
	_append_jagged_ribbon(st, spine, [0.022, 0.072, 0.068, 0.058, 0.018], 0.036)
	var spur_a: Array[Vector3] = [
		Vector3(-0.04, 0.16, 0.0),
		Vector3(0.20, 0.24, 0.0),
		Vector3(0.40, 0.40, 0.0),
	]
	_append_jagged_ribbon(st, spur_a, [0.044, 0.032, 0.012], 0.028)
	var spur_b: Array[Vector3] = [
		Vector3(-0.28, -0.02, 0.0),
		Vector3(-0.42, -0.18, 0.0),
		Vector3(-0.56, -0.34, 0.0),
	]
	_append_jagged_ribbon(st, spur_b, [0.042, 0.028, 0.012], 0.028)
	_crack_fracture_mesh_cache = st.commit()
	return _crack_fracture_mesh_cache


static func frost_collar_mesh() -> ArrayMesh:
	if _frost_collar_mesh_cache != null:
		return _frost_collar_mesh_cache
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 8:
		var ang := TAU * float(i) / 8.0
		var tall := i % 2 == 0
		var tilt_deg := 26.0 if tall else 44.0
		var length := 0.68 if tall else 0.44
		var width := 0.18 if tall else 0.14
		var dir_x := cos(ang)
		var dir_z := sin(ang)
		var radial := Vector3(dir_x, 0.0, dir_z)
		var tangent := Vector3(-dir_z, 0.0, dir_x)
		var basis := Basis(Vector3.UP, -ang) * Basis(Vector3.FORWARD, deg_to_rad(-tilt_deg))
		var base := radial * 0.94
		_append_loft(st, [
			_oct_ring(base, width * 0.72, width * 0.72, width * 0.28, basis),
			_oct_ring(base + basis * Vector3(0.0, length * 0.42, 0.0), width, width * 0.85, width * 0.32, basis),
			_oct_ring(base + basis * Vector3(0.0, length * 0.82, 0.0), width * 0.46, width * 0.42, width * 0.16, basis),
			_oct_ring(base + basis * Vector3(0.0, length, 0.0), 0.02, 0.02, 0.008, basis),
		])
		var next_ang := TAU * float(i + 1) / 8.0
		var p_a := radial * 0.92 + Vector3(0.0, 0.08, 0.0)
		var p_b := Vector3(cos(next_ang), 0.0, sin(next_ang)) * 0.92 + Vector3(0.0, 0.08, 0.0)
		var mid := (p_a + p_b) * 0.5
		_append_tri(st, p_a, p_b, mid + Vector3(0.0, -0.14, 0.0) + mid.normalized() * 0.08, mid.normalized() + tangent * 0.01)
	_frost_collar_mesh_cache = st.commit()
	return _frost_collar_mesh_cache


static func frost_glaze_mesh() -> ArrayMesh:
	if _frost_glaze_mesh_cache != null:
		return _frost_glaze_mesh_cache
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_loft(st, [
		_oct_ring(Vector3(0.0, -0.45, 0.0), 0.96, 0.96, 0.28, Basis.IDENTITY),
		_oct_ring(Vector3(0.0, 0.0, 0.0), 1.06, 1.06, 0.32, Basis.IDENTITY),
		_oct_ring(Vector3(0.0, 0.48, 0.0), 0.98, 0.98, 0.28, Basis.IDENTITY),
	], false, false)
	_frost_glaze_mesh_cache = st.commit()
	return _frost_glaze_mesh_cache


static func arc_horns_mesh() -> ArrayMesh:
	if _arc_horns_mesh_cache != null:
		return _arc_horns_mesh_cache
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [-1.0, 1.0]:
		var pts: Array[Vector3] = [
			Vector3(side * 0.92, -0.22, 0.0),
			Vector3(side * 1.24, 0.08, 0.08),
			Vector3(side * 1.04, 0.32, -0.06),
			Vector3(side * 1.38, 0.66, 0.04),
		]
		_append_jagged_ribbon(st, pts, [0.055, 0.072, 0.055, 0.016], 0.04)
	_arc_horns_mesh_cache = st.commit()
	return _arc_horns_mesh_cache


static func slag_seams_mesh() -> ArrayMesh:
	if _slag_seams_mesh_cache != null:
		return _slag_seams_mesh_cache
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 6:
		var ang := TAU * float(i) / 6.0
		var tilt := Basis(Vector3.UP, ang) * Basis(Vector3.FORWARD, deg_to_rad(14.0 if i % 2 == 0 else -14.0))
		var base := Vector3(cos(ang), 0.0, sin(ang)) * 0.92
		_append_loft(st, [
			_oct_ring(base + tilt * Vector3(0.0, -0.42, 0.0), 0.038, 0.038, 0.012, tilt),
			_oct_ring(base + tilt * Vector3(0.0, 0.0, 0.0), 0.068, 0.062, 0.022, tilt),
			_oct_ring(base + tilt * Vector3(0.0, 0.42, 0.0), 0.032, 0.032, 0.010, tilt),
		])
	_slag_seams_mesh_cache = st.commit()
	return _slag_seams_mesh_cache


static func target_chevron_mesh() -> ArrayMesh:
	if _target_chevron_mesh_cache != null:
		return _target_chevron_mesh_cache
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for entry: Array in [[0.0, Vector3.BACK], [PI * 0.5, Vector3.RIGHT]]:
		var rot := Basis(Vector3.UP, float(entry[0]))
		var normal: Vector3 = entry[1]
		for tier: float in [0.0, 0.30]:
			var pts: Array[Vector3] = [
				rot * Vector3(-0.46, 0.34 + tier, 0.0),
				rot * Vector3(0.0, 0.0 + tier, 0.0),
				rot * Vector3(0.46, 0.34 + tier, 0.0),
			]
			_append_jagged_ribbon(st, pts, [0.048, 0.068, 0.048], 0.032, normal)
	_target_chevron_mesh_cache = st.commit()
	return _target_chevron_mesh_cache


static func heat_wisp_mesh() -> ArrayMesh:
	if _heat_wisp_mesh_cache != null:
		return _heat_wisp_mesh_cache
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 3:
		var ang := TAU * float(i) / 3.0 + 0.4
		var base := Vector3(cos(ang) * 0.56, 0.0, sin(ang) * 0.56)
		_append_loft(st, [
			_oct_ring(base + Vector3(0.0, 0.0, 0.0), 0.14, 0.14, 0.04, Basis.IDENTITY),
			_oct_ring(base + Vector3(cos(ang + 0.6) * 0.12, 0.34, sin(ang + 0.6) * 0.12), 0.11, 0.11, 0.03, Basis.IDENTITY),
			_oct_ring(base + Vector3(cos(ang + 1.4) * 0.18, 0.72, sin(ang + 1.4) * 0.18), 0.06, 0.06, 0.02, Basis.IDENTITY),
			_oct_ring(base + Vector3(cos(ang + 2.1) * 0.12, 1.02, sin(ang + 2.1) * 0.12), 0.015, 0.015, 0.005, Basis.IDENTITY),
		])
	_heat_wisp_mesh_cache = st.commit()
	return _heat_wisp_mesh_cache


static func reset_for_tests() -> void:
	_status_mats.clear()
	_crack_fracture_mesh_cache = null
	_frost_collar_mesh_cache = null
	_frost_glaze_mesh_cache = null
	_arc_horns_mesh_cache = null
	_slag_seams_mesh_cache = null
	_target_chevron_mesh_cache = null
	_heat_wisp_mesh_cache = null
