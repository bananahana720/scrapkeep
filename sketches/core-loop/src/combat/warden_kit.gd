extends Node3D

const Palette := preload("res://src/core/palette.gd")
const Roster := preload("res://src/combat/roster.gd")
const BossPosture := preload("res://src/combat/boss_posture.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")

const DECK := 2.2
const POD_IRON := Color("5a4a3c")
# A warm white. Amber is the goal's and orange says hit now.
const POD_LIGHT := Color("fff1dc")
const SEAM_DIM := 0.8
const SEAM_OPEN := 5.0
const MIND_BODY_POINTS := {"under_island": Vector3(0.0, -8.0, 0.0), "spires": Vector3(0.0, 6.086, 0.0)}
const PHASE_SHUTTER_DEG := [8.0, 24.0, 42.0]
const OPEN_SHUTTER_DEG := 64.0

var warden
var family := ""
var _mesh_cache := {}
var _seam_material: StandardMaterial3D
var _open_node: Node3D
var _lens: Node3D
var _shutters: Array[Node3D] = []
var _phase := 1
var _shutter_deg := 8.0
var _clock := 0.0


static func reset_for_tests() -> void:
	pass


func build(owner_warden, fam: String) -> void:
	warden = owner_warden
	family = fam
	name = "WardenKit"
	_shutters.clear()
	_seam_material = Palette.solid(Roster.ANCIENT_LIGHT, SEAM_DIM)
	match family:
		Roster.REACTOR:
			_build_reactor()
		Roster.SWARM:
			_build_hive()
		Roster.MIND:
			_build_mind()


func fit_variant(hero: Node3D) -> void:
	if hero.has_node("VariantCrown"):
		return
	var crown := Node3D.new()
	crown.name = "VariantCrown"
	hero.add_child(crown)
	crown.position = point_offset() - hero.position
	var trim := Palette.solid(Palette.BRASS, 0.85)
	match warden.variant:
		"meltdown":
			for side in [-1.0, 1.0]:
				var stack := _mesh(_reactor_stack_mesh(), _enamel(), Vector3(side * 1.6, 0.0, 0.0), crown, "Flue")
				stack.scale.y = 2.0
				_mesh(_cached_mesh("flue_lip", func(st: SurfaceTool):
					_append_ring(st, Vector3.ZERO, 0.4, 0.66, 0.22, 12)), trim, Vector3.UP, stack, "HotLip")
		"brood":
			# A mine lamp each: an iron drum with the glass in its outer end, behind bars. The glass alone burns.
			var pod := _cached_mesh("brood_pod_glass", func(st: SurfaceTool):
				_append_cyl(st, Vector3.UP * 0.76, 0.56, 0.44, 0.9, 6))
			var seats: Array[Transform3D] = []
			for i in 6:
				var turn := Basis(Vector3.UP, TAU * i / 6.0)
				var cell := _mesh(pod, Palette.solid(POD_LIGHT, 0.85), turn.x * 1.65, crown, "Pod")
				cell.basis = turn * Basis(Vector3.BACK, -0.62)
				seats.append(cell.transform)
			_mesh(_cached_mesh("brood_pod_drums", func(st: SurfaceTool):
				var drum := SurfaceTool.new()
				drum.begin(Mesh.PRIMITIVE_TRIANGLES)
				_append_cyl(drum, Vector3.DOWN * 0.48, 0.60, 0.68, 1.6, 6)
				_append_ring(drum, Vector3.UP * 0.32, 0.5, 0.80, 0.26, 6)
				_append_ring(drum, Vector3.UP * 1.2, 0.26, 0.60, 0.2, 6)
				for k in 6:
					var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 6.0)
					_append_box(drum, way * 0.60 + Vector3.UP * 0.76, Vector3(0.12, 0.9, 0.12))
				var one := drum.commit()
				for seat in seats:
					st.append_from(one, 0, seat)), PropMeshes.weathered_material(POD_IRON, 0.8, 0.3, 0.0, "brood_pod", true, 1.6), Vector3.ZERO, crown, "PodDrums")
		"choir":
			_horns(crown, Vector3.DOWN * 0.7)


func _enamel() -> StandardMaterial3D:
	var mat := Palette.solid(Roster.ANCIENT_ENAMEL.lightened(0.28), 0.36)
	mat.roughness = 0.35
	mat.metallic = 0.24
	return mat


func _mesh(mesh: Mesh, material: Material, at: Vector3, parent: Node3D = self, label := "") -> MeshInstance3D:
	var node := MeshInstance3D.new()
	if label != "":
		node.name = label
	node.mesh = mesh
	node.material_override = material
	node.position = at
	parent.add_child(node)
	return node


func _build_reactor() -> void:
	var enamel := _enamel()
	var stack_mesh := _reactor_stack_mesh()
	var band_mesh := _cached_mesh("kit_reactor_band", func(st: SurfaceTool):
		_append_ring(st, Vector3.ZERO, 0.45, 0.60, 0.22, 12))
	var stacks := 5 if warden.variant == "meltdown" else 3
	for i in stacks:
		var angle := TAU * (i + 0.25) / stacks
		var at := Vector3(cos(angle) * 1.9, DECK + 1.2, sin(angle) * 1.9)
		var stack := _mesh(stack_mesh, enamel, at, self, "ReactorStack%d" % i)
		if stacks == 5:
			stack.scale.y = 1.65
		stack.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stack.set_meta("no_shadow", true)
		stack.set_meta("no_ink", true)
		var band := _mesh(band_mesh, _seam_material, at + Vector3.UP * stack.scale.y, self, "ReactorBand%d" % i)
		band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		band.set_meta("no_shadow", true)
		band.set_meta("no_ink", true)
	_open_node = _mesh(_reactor_dome_mesh(), enamel, Vector3.UP * (DECK + 3.0), self, "ReactorDome")
	var seam_mesh := _cached_mesh("kit_reactor_seam", func(st: SurfaceTool):
		_append_ring(st, Vector3.ZERO, 1.12, 1.36, 0.24, 14))
	var core_seam := _mesh(seam_mesh, _seam_material, Vector3.UP * (DECK + 3.0), self, "ReactorCoreSeam")
	core_seam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core_seam.set_meta("no_shadow", true)
	core_seam.set_meta("no_ink", true)
	_attach_shutter_ring(_open_node, 4, 1.18, Vector3(0.18, 0.92, 0.68), enamel)


func _build_hive() -> void:
	var enamel := _enamel()
	for i in 6:
		var angle := TAU * i / 6.0
		var h := 1.1 + 0.3 * (i % 2)
		if warden.variant == "brood":
			h += 1.7 * (i % 2)
		var cell_mesh := _cached_mesh("kit_hive_cell_%.2f" % h, func(st: SurfaceTool):
			_append_cyl(st, Vector3.ZERO, 0.62, 0.56, h, 6)
			_append_ring(st, Vector3(0.0, h * 0.44, 0.0), 0.36, 0.58, 0.14, 6))
		var cell := _mesh(cell_mesh, enamel, Vector3(cos(angle) * 1.5, DECK + 2.5, sin(angle) * 1.5), self, "HiveCell%d" % i)
		cell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cell.set_meta("no_shadow", true)
		cell.set_meta("no_ink", true)
	var queen_mesh := _cached_mesh("kit_hive_queen", func(st: SurfaceTool):
		_append_cyl(st, Vector3.ZERO, 0.92, 0.78, 1.6, 6)
		_append_ring(st, Vector3(0.0, 0.62, 0.0), 0.52, 0.86, 0.22, 6))
	_open_node = _mesh(queen_mesh, _seam_material, Vector3.UP * (DECK + 2.9), self, "HiveQueenCore")
	_attach_shutter_ring(_open_node, 6, 0.88, Vector3(0.14, 0.82, 0.52), enamel)


func _build_mind() -> void:
	var enamel := _enamel()
	var rod_mesh := _cached_mesh("kit_mind_arm", func(st: SurfaceTool):
		_append_cyl(st, Vector3.ZERO, 0.26, 0.18, 3.0, 8)
		_append_ring(st, Vector3(0.0, 0.9, 0.0), 0.18, 0.32, 0.22, 8))
	var arm := _mesh(rod_mesh, enamel, Vector3(0.6, DECK + 3.2, 0.0), self, "MindArm")
	arm.rotation.z = 0.25
	arm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arm.set_meta("no_shadow", true)
	arm.set_meta("no_ink", true)
	var joint_mesh := _cached_mesh("kit_mind_joint", func(st: SurfaceTool):
		_append_cyl(st, Vector3.ZERO, 0.34, 0.34, 0.56, 10))
	var joint := _mesh(joint_mesh, _seam_material, Vector3(0.2, DECK + 4.7, 0.0), self, "MindJoint")
	joint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	joint.set_meta("no_shadow", true)
	joint.set_meta("no_ink", true)
	if warden.variant == "choir":
		_horns(self, joint.position)
	_lens = Node3D.new()
	_lens.name = "MindLensGimbal"
	_lens.position = Vector3(0.0, DECK + 5.4, 0.0)
	add_child(_lens)
	var glass_mesh := _cached_mesh("kit_mind_lens", func(st: SurfaceTool):
		_append_cyl(st, Vector3.ZERO, 0.86, 0.86, 1.32, 12)
		_append_ring(st, Vector3(0.0, 0.0, 0.0), 0.72, 1.02, 0.28, 12))
	_open_node = _mesh(glass_mesh, _seam_material, Vector3.ZERO, _lens, "MindLensCore")
	_attach_shutter_ring(_open_node, 4, 0.94, Vector3(0.16, 0.88, 0.62), enamel)


func _horns(parent: Node3D, at: Vector3) -> void:
	var horn := _cached_mesh("kit_choir_horn", func(st: SurfaceTool):
		_append_cyl(st, Vector3.UP, 0.18, 0.62, 2.0, 10)
		_append_ring(st, Vector3.UP * 2.0, 0.42, 0.72, 0.24, 10))
	for i in 3:
		var trumpet := _mesh(horn, _seam_material, at, parent, "ChoirHorn%d" % i)
		trumpet.basis = Basis(Vector3.UP, i * TAU / 3.0) * Basis(Vector3.BACK, 1.1)


func _attach_shutter_ring(parent: Node3D, count: int, radius: float, blade_size: Vector3, mat: Material) -> void:
	var blade_mesh := _cached_mesh("kit_shutter_%.2f_%.2f_%.2f" % [blade_size.x, blade_size.y, blade_size.z], func(st: SurfaceTool):
		_append_box(st, Vector3.ZERO, blade_size))
	for i in count:
		var angle := TAU * float(i) / float(count)
		var pivot := Node3D.new()
		pivot.name = "KitShutter%d" % i
		pivot.rotation.y = angle
		pivot.position = Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
		parent.add_child(pivot)
		var leaf := _mesh(blade_mesh, mat, Vector3(blade_size.x * 0.5, 0.0, 0.0), pivot, "KitShutterLeaf%d" % i)
		leaf.rotation.z = deg_to_rad(PHASE_SHUTTER_DEG[0])
		leaf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		leaf.set_meta("no_shadow", true)
		leaf.set_meta("no_ink", true)
		_shutters.append(leaf)


func open_node() -> Node3D:
	return _open_node


func lens_node() -> Node3D:
	return _lens


func seam_material() -> StandardMaterial3D:
	return _seam_material


func phase_visual_state() -> Dictionary:
	return {
		"family": family,
		"phase": _phase,
		"shutter_deg": _shutter_deg,
		"shutter_count": _shutters.size(),
		"seam_energy": _seam_material.emission_energy_multiplier if _seam_material != null else 0.0,
	}


func point_offset() -> Vector3:
	match family:
		Roster.REACTOR:
			return Vector3.UP * (DECK + 3.0)
		Roster.SWARM:
			return Vector3.UP * (DECK + 2.9)
		Roster.MIND:
			if mind_body():
				return MIND_BODY_POINTS[warden.mounting]
			return Vector3.UP * (DECK + 5.4)
	return Vector3.UP * DECK


func mind_body() -> bool:
	return family == Roster.MIND and warden != null and MIND_BODY_POINTS.has(String(warden.get("mounting"))) \
			and warden.uses_anchor_body()


func update(delta: float) -> void:
	if warden == null:
		return
	var calm := MotionPrefs.reduced_motion
	var chunks := int(warden.chunks_left()) if warden.has_method("chunks_left") else BossPosture.CHUNKS
	_phase = clampi(1 + BossPosture.CHUNKS - chunks, 1, 3)
	var staggered: bool = warden.has_method("staggered") and bool(warden.staggered())
	var open: bool = warden.family_open() or staggered
	if not calm:
		_clock += delta * (0.6 if staggered else (1.0 + 0.45 * float(_phase - 1)))
	var wave := 0.0 if calm else sin(_clock * TAU * 1.5)
	var amp := 0.08 if FlashGuard.on else 0.22
	var base_dim := SEAM_DIM + 0.45 * float(_phase - 1)
	var target_energy := FlashGuard.spike(SEAM_DIM, SEAM_OPEN) if open else FlashGuard.emit(base_dim * (1.0 + amp * 0.5 * wave))
	_seam_material.emission_energy_multiplier = target_energy
	var charge := clampf(float(warden.charge_fraction()), 0.0, 1.0) if warden.has_method("charge_fraction") else 0.0
	_shutter_deg = OPEN_SHUTTER_DEG if open else lerpf(float(PHASE_SHUTTER_DEG[_phase - 1]), OPEN_SHUTTER_DEG, charge)
	var rad := deg_to_rad(_shutter_deg + (0.0 if calm else 3.0 * wave))
	for leaf in _shutters:
		leaf.rotation.z = rad
	if _open_node != null:
		var phase_scale := 1.0 + 0.06 * float(_phase - 1)
		_open_node.scale = Vector3.ONE * (1.3 if open else phase_scale)
	if _lens != null:
		var to: Vector3 = warden.flat_to_ball() + Vector3.UP * -(DECK + 4.4)
		if to.length() > 0.5:
			var dir := to.normalized()
			_lens.basis = Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.95 else Vector3.FORWARD)


func _cached_mesh(key: String, builder: Callable) -> ArrayMesh:
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.call(st)
	st.generate_normals()
	st.generate_tangents()
	var mesh := st.commit()
	_mesh_cache[key] = mesh
	return mesh


func _reactor_stack_mesh() -> ArrayMesh:
	return _cached_mesh("kit_reactor_stack", func(st: SurfaceTool):
		_append_cyl(st, Vector3.ZERO, 0.56, 0.45, 2.4, 10)
		_append_ring(st, Vector3(0.0, -0.5, 0.0), 0.46, 0.62, 0.20, 10)
		_append_ring(st, Vector3(0.0, 0.4, 0.0), 0.42, 0.58, 0.20, 10))


func _reactor_dome_mesh() -> ArrayMesh:
	return _cached_mesh("kit_reactor_dome", func(st: SurfaceTool):
		_append_cyl(st, Vector3.ZERO, 1.32, 1.05, 1.45, 12))


static func _append_box(st: SurfaceTool, center: Vector3, size: Vector3) -> void:
	var h := size * 0.5
	_q(st, center + Vector3(-h.x, -h.y, h.z), center + Vector3(h.x, -h.y, h.z), center + Vector3(h.x, h.y, h.z), center + Vector3(-h.x, h.y, h.z))
	_q(st, center + Vector3(h.x, -h.y, -h.z), center + Vector3(-h.x, -h.y, -h.z), center + Vector3(-h.x, h.y, -h.z), center + Vector3(h.x, h.y, -h.z))
	_q(st, center + Vector3(h.x, -h.y, h.z), center + Vector3(h.x, -h.y, -h.z), center + Vector3(h.x, h.y, -h.z), center + Vector3(h.x, h.y, h.z))
	_q(st, center + Vector3(-h.x, -h.y, -h.z), center + Vector3(-h.x, -h.y, h.z), center + Vector3(-h.x, h.y, h.z), center + Vector3(-h.x, h.y, -h.z))
	_q(st, center + Vector3(-h.x, h.y, h.z), center + Vector3(h.x, h.y, h.z), center + Vector3(h.x, h.y, -h.z), center + Vector3(-h.x, h.y, -h.z))
	_q(st, center + Vector3(-h.x, -h.y, -h.z), center + Vector3(h.x, -h.y, -h.z), center + Vector3(h.x, -h.y, h.z), center + Vector3(-h.x, -h.y, h.z))


static func _append_cyl(st: SurfaceTool, center: Vector3, r_bot: float, r_top: float, height: float, segs: int) -> void:
	var hh := height * 0.5
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var b0 := center + Vector3(cos(a0) * r_bot, -hh, sin(a0) * r_bot)
		var b1 := center + Vector3(cos(a1) * r_bot, -hh, sin(a1) * r_bot)
		var t1 := center + Vector3(cos(a1) * r_top, hh, sin(a1) * r_top)
		var t0 := center + Vector3(cos(a0) * r_top, hh, sin(a0) * r_top)
		_q(st, b0, b1, t1, t0)
		_t(st, center + Vector3(0.0, hh, 0.0), t0, t1)
		_t(st, center + Vector3(0.0, -hh, 0.0), b1, b0)


static func _append_ring(st: SurfaceTool, center: Vector3, r_in: float, r_out: float, height: float, segs: int) -> void:
	var hh := height * 0.5
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var c0 := cos(a0)
		var s0 := sin(a0)
		var c1 := cos(a1)
		var s1 := sin(a1)
		var ti0 := center + Vector3(c0 * r_in, hh, s0 * r_in)
		var to0 := center + Vector3(c0 * r_out, hh, s0 * r_out)
		var ti1 := center + Vector3(c1 * r_in, hh, s1 * r_in)
		var to1 := center + Vector3(c1 * r_out, hh, s1 * r_out)
		var bi0 := center + Vector3(c0 * r_in, -hh, s0 * r_in)
		var bo0 := center + Vector3(c0 * r_out, -hh, s0 * r_out)
		var bi1 := center + Vector3(c1 * r_in, -hh, s1 * r_in)
		var bo1 := center + Vector3(c1 * r_out, -hh, s1 * r_out)
		_q(st, ti0, to0, to1, ti1)
		_q(st, bo0, bi0, bi1, bo1)
		_q(st, to0, bo0, bo1, to1)
		_q(st, bi0, ti0, ti1, bi1)


static func _q(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_t(st, a, b, c)
	_t(st, a, c, d)


static func _t(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	for v in [a, b, c]:
		st.set_uv(Vector2(v.x, v.y))
		st.add_vertex(v)
