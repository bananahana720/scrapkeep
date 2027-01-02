extends StaticBody3D

const Augments := preload("res://src/movement/augments.gd")
const WeakPoints := preload("res://src/boss/weak_points.gd")
const Palette := preload("res://src/core/palette.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")

const REACH := 2.8
const GROUP := "weak_part"
const SIZE := Vector3(3.2, 2.4, 0.8)
const COVER := Palette.VERDIGRIS
const EDGE := Palette.SAND
const BORDER := Palette.CHARCOAL
const CAVITY := Palette.CHARCOAL
const WEAR := Palette.RUST
const NOTCH := Palette.ANCIENT
const NOTCH_ENERGY := 2.2
const NOTCH_COUNT := 8
const SHUTTER_OPEN_RAD := 0.92
const SHUTTER_PULSE_HZ := 2.2
const SMOKE_COUNT := 4
const VENT_MODEL_PATH := "res://assets/models/vfx/boss_shutter_vent.glb"

static var _vent_scene: PackedScene

var kind := "waking_part"
var point_id := ""
var state: int = WeakPoints.SHUT
var radius := 1.8

var _cover: Node3D
var _cavity: MeshInstance3D
var _cavity_material: StandardMaterial3D
var _notches: Node3D
var _notch_material: StandardMaterial3D
var _core_material: StandardMaterial3D
var _shutters: Node3D
var _shutter_leaves: Array[Node3D] = []
var _shutter_material: StandardMaterial3D
var _wreck: Node3D
var _smoke_wisps: Array[MeshInstance3D] = []
var _frame: Array = []
var _frame_materials: Array[StandardMaterial3D] = []
var _clock := 0.0


static func reset_for_tests() -> void:
	_vent_scene = null


static func instantiate_vent_model() -> Node3D:
	if _vent_scene == null and ResourceLoader.exists(VENT_MODEL_PATH):
		_vent_scene = ResourceLoader.load(VENT_MODEL_PATH) as PackedScene
	if _vent_scene != null:
		var inst := _vent_scene.instantiate() as Node3D
		for mi in inst.find_children("*", "MeshInstance3D", true, false):
			var m := (mi as MeshInstance3D).mesh
			if m != null and m.get_surface_count() > 0:
				var mat0 := m.surface_get_material(0) as StandardMaterial3D
				if mat0 != null:
					mat0.vertex_color_use_as_albedo = true
					mat0.metallic = 0.42
					mat0.roughness = 0.46
				if m.get_surface_count() > 1:
					var slat := Palette.solid(COVER.darkened(0.18), 0.0, false)
					slat.roughness = 0.62
					slat.metallic = 0.35
					m.surface_set_material(1, slat)
		return inst
	return null


func setup(id: String, _facing: Vector3) -> void:
	point_id = id
	name = "WeakPart_%s" % id
	add_to_group(GROUP)
	add_to_group(Augments.STAKE_GROUP)
	collision_mask = 0
	var shape := CollisionShape3D.new()
	var solid := BoxShape3D.new()
	solid.size = SIZE
	shape.shape = solid
	add_child(shape)
	_cavity_material = Palette.solid(CAVITY, 0.0, false)
	_cavity_material.roughness = 0.86
	_cavity_material.metallic = 0.25
	_cavity = _part("Cavity", _cavity_mesh(SIZE), Vector3.ZERO, _cavity_material, self)
	_frame.clear()
	_frame_materials.clear()
	for edge in [
		["Top", Vector3(3.8, 0.34, 0.74), Vector3(0.0, 1.35, -0.1)],
		["Bottom", Vector3(3.8, 0.34, 0.74), Vector3(0.0, -1.35, -0.1)],
		["Left", Vector3(0.34, 2.4, 0.74), Vector3(-1.75, 0.0, -0.1)],
		["Right", Vector3(0.34, 2.4, 0.74), Vector3(1.75, 0.0, -0.1)],
	]:
		var fmat := Palette.solid(BORDER, 0.0, false)
		fmat.roughness = 0.68
		fmat.metallic = 0.42
		_frame_materials.append(fmat)
		_frame.append(_part("Frame" + edge[0], _bevel_slab(edge[1], 0.06), edge[2], fmat, self))
	_build_cover()
	_build_shutters()
	_build_notches()
	_build_wreck()
	set_state(WeakPoints.SHUT)


static func _mat(color: Color, energy := 0.0, roughness := 0.58, metallic := 0.24) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	Palette.surface_grain(material)
	if energy > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = FlashGuard.emit(energy)
	return material


func _process(delta: float) -> void:
	if state == WeakPoints.SHUT:
		return
	var calm := MotionPrefs.reduced_motion
	if not calm:
		_clock += delta
	if state == WeakPoints.OPEN:
		var wave := 0.0 if calm else sin(_clock * TAU * FlashGuard.rate(SHUTTER_PULSE_HZ))
		var amp := 0.16
		var energy := NOTCH_ENERGY * (1.0 + amp * wave)
		if _notch_material != null:
			_notch_material.emission_energy_multiplier = FlashGuard.spike(NOTCH_ENERGY, energy)
		if _core_material != null:
			_core_material.emission_energy_multiplier = FlashGuard.spike(NOTCH_ENERGY * 1.25, NOTCH_ENERGY * 1.25 * (1.0 + amp * 0.75 * wave))
		if _notches != null and not calm:
			_notches.rotation.z = sin(_clock * 1.4) * 0.09
		_pose_shutters(SHUTTER_OPEN_RAD + (0.0 if calm else 0.06 * wave))
	elif state == WeakPoints.BROKEN:
		_step_smoke(calm)


static func _part(label: String, mesh: ArrayMesh, at: Vector3, material: Material, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = label
	mi.mesh = mesh
	mi.material_override = material
	mi.position = at
	if parent != null:
		parent.add_child(mi)
	return mi


func _build_cover() -> void:
	_cover = Node3D.new()
	_cover.name = "Cover"
	_cover.position = Vector3(0.0, 0.0, -0.15)
	add_child(_cover)
	var plate_mat := Palette.solid(COVER)
	plate_mat.roughness = 0.58
	plate_mat.metallic = 0.30
	_part("Plate", _bevel_slab(SIZE, 0.10), Vector3.ZERO, plate_mat, _cover)
	var edge := Palette.solid(EDGE)
	edge.roughness = 0.62
	edge.metallic = 0.20
	_part("EdgeTop", _bevel_slab(Vector3(3.26, 0.14, 0.14), 0.03), Vector3(0.0, 1.2, -0.4), edge, _cover)
	_part("EdgeBottom", _bevel_slab(Vector3(3.26, 0.14, 0.14), 0.03), Vector3(0.0, -1.2, -0.4), edge, _cover)
	_part("EdgeLeft", _bevel_slab(Vector3(0.14, 2.46, 0.14), 0.03), Vector3(-1.6, 0.0, -0.4), edge, _cover)
	_part("EdgeRight", _bevel_slab(Vector3(0.14, 2.46, 0.14), 0.03), Vector3(1.6, 0.0, -0.4), edge, _cover)
	var seam := Palette.solid(BORDER, 0.0, false)
	seam.roughness = 0.72
	seam.metallic = 0.36
	for louver_i in 3:
		var ly := -0.62 + float(louver_i) * 0.62
		var louver := _part("Louver%d" % louver_i, _bevel_slab(Vector3(2.85, 0.22, 0.12), 0.03), Vector3(0.0, ly, -0.42), seam, _cover)
		louver.rotation.x = 0.26
	_part("ClampBar", _bevel_slab(Vector3(0.24, 2.26, 0.16), 0.04), Vector3(0.0, 0.0, -0.46), seam, _cover)
	var vent := instantiate_vent_model()
	if vent != null:
		vent.name = "BossShutterVent"
		vent.position = Vector3(0.0, 0.0, -0.44)
		vent.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		vent.scale = Vector3(1.5, 0.85, 1.6)
		_cover.add_child(vent)


func _build_shutters() -> void:
	_shutters = Node3D.new()
	_shutters.name = "Shutters"
	_shutters.position = Vector3(0.0, 0.0, -0.34)
	add_child(_shutters)
	_shutter_leaves.clear()
	_shutter_material = Palette.solid(COVER.darkened(0.08))
	_shutter_material.roughness = 0.56
	_shutter_material.metallic = 0.38
	var trim_mat := Palette.solid(EDGE)
	trim_mat.roughness = 0.58
	var hinge_specs := [
		["ShutterTop", Vector3(0.0, 1.12, 0.0), Vector3(2.96, 0.56, 0.14), Vector3(0.0, -0.26, -0.04), Vector3(1.0, 0.0, 0.0), -1.0],
		["ShutterBottom", Vector3(0.0, -1.12, 0.0), Vector3(2.96, 0.56, 0.14), Vector3(0.0, 0.26, -0.04), Vector3(1.0, 0.0, 0.0), 1.0],
		["ShutterLeft", Vector3(-1.48, 0.0, 0.0), Vector3(0.64, 2.12, 0.14), Vector3(0.30, 0.0, -0.04), Vector3(0.0, 1.0, 0.0), 1.0],
		["ShutterRight", Vector3(1.48, 0.0, 0.0), Vector3(0.64, 2.12, 0.14), Vector3(-0.30, 0.0, -0.04), Vector3(0.0, 1.0, 0.0), -1.0],
	]
	for spec in hinge_specs:
		var pivot := Node3D.new()
		pivot.name = String(spec[0])
		pivot.position = spec[1]
		pivot.set_meta("axis", spec[4])
		pivot.set_meta("sign", float(spec[5]))
		_shutters.add_child(pivot)
		_part("Blade", _bevel_slab(spec[2], 0.04), spec[3], _shutter_material, pivot)
		var lip_size: Vector3 = spec[2]
		lip_size.z = 0.08
		if lip_size.x > lip_size.y:
			lip_size.y = 0.10
		else:
			lip_size.x = 0.10
		_part("Lip", _bevel_slab(lip_size, 0.02), spec[3] * 1.7 + Vector3(0.0, 0.0, -0.04), trim_mat, pivot)
		_shutter_leaves.append(pivot)


func _pose_shutters(open_rad: float) -> void:
	for leaf in _shutter_leaves:
		var axis: Vector3 = leaf.get_meta("axis")
		var sgn: float = float(leaf.get_meta("sign"))
		leaf.basis = Basis(axis, sgn * open_rad)


func _build_notches() -> void:
	_notches = Node3D.new()
	_notches.name = "Notches"
	_notches.position = Vector3(0.0, 0.0, -0.44)
	add_child(_notches)
	_notch_material = Palette.solid(NOTCH, NOTCH_ENERGY, false)
	_core_material = Palette.solid(NOTCH, NOTCH_ENERGY * 1.25, false)
	_part("ReactorCore", _octa_core_mesh(0.46, 0.22), Vector3(0.0, 0.0, 0.04), _core_material, _notches)
	_part("CoreCollar", _ring_mesh(0.56, 0.72, 0.12, 12), Vector3(0.0, 0.0, 0.02), _notch_material, _notches).rotation.x = PI * 0.5
	for i in NOTCH_COUNT:
		var angle := TAU * float(i) / float(NOTCH_COUNT)
		var notch := _part("Notch%d" % i, _bevel_slab(Vector3(0.32, 0.22, 0.12), 0.03), Vector3(cos(angle) * 0.88, sin(angle) * 0.88, 0.0), _notch_material, _notches)
		notch.rotation.z = angle


func _build_wreck() -> void:
	_wreck = Node3D.new()
	_wreck.name = "Wreck"
	add_child(_wreck)
	var wear := Palette.solid(WEAR.darkened(0.35), 0.0, false)
	wear.roughness = 0.88
	var char_mat := Palette.solid(BORDER.darkened(0.52), 0.0, false)
	char_mat.roughness = 0.94
	_part("StubA", _pipe_mesh(0.11, 0.62), Vector3(-0.55, 0.34, -0.32), wear, _wreck).rotation = Vector3(0.45, 0.3, 0.4)
	_part("StubB", _pipe_mesh(0.09, 0.48), Vector3(0.52, -0.32, -0.28), wear, _wreck).rotation = Vector3(0.6, -0.3, -0.5)
	_part("CharPlateA", _bevel_slab(Vector3(1.15, 0.42, 0.12), 0.03), Vector3(-0.68, -0.56, -0.38), char_mat, _wreck).rotation = Vector3(0.18, 0.22, -0.36)
	_part("CharPlateB", _bevel_slab(Vector3(0.92, 0.38, 0.12), 0.03), Vector3(0.62, 0.52, -0.36), char_mat, _wreck).rotation = Vector3(-0.24, -0.18, 0.42)
	_part("Grit", _bevel_slab(Vector3(1.05, 0.14, 0.54), 0.03), Vector3(0.18, -1.06, -0.48), Palette.solid(Palette.SANDSTONE.darkened(0.32), 0.0, false), _wreck)
	_smoke_wisps.clear()
	var smoke_mat := StandardMaterial3D.new()
	smoke_mat.albedo_color = Color(0.16, 0.15, 0.14, 0.55)
	smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke_mat.roughness = 0.98
	smoke_mat.emission_enabled = false
	for i in SMOKE_COUNT:
		var wisp := _part("SmokeVent%d" % i, _octa_core_mesh(0.24, 0.24), Vector3(-0.35 + float(i) * 0.24, -0.2 + float(i) * 0.42, -0.48 - float(i) * 0.08), smoke_mat, _wreck)
		wisp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_smoke_wisps.append(wisp)


func _step_smoke(calm: bool) -> void:
	for i in _smoke_wisps.size():
		var wisp := _smoke_wisps[i]
		var phase := fposmod(float(i) / float(SMOKE_COUNT) + (0.0 if calm else _clock * 0.42), 1.0)
		wisp.position = Vector3(-0.38 + float(i) * 0.26 + sin(phase * TAU + float(i)) * 0.12, -0.25 + phase * 1.45, -0.46 - phase * 0.32)
		var s := lerpf(0.65, 1.55, phase)
		wisp.scale = Vector3(s, s * 1.15, s)


func set_state(value: int) -> void:
	state = value
	collision_layer = Augments.STAKE_MASK if value == WeakPoints.OPEN else 0
	if _cover == null:
		return
	var is_shut := value == WeakPoints.SHUT
	var is_open := value == WeakPoints.OPEN
	var is_broken := value == WeakPoints.BROKEN
	_cover.visible = is_shut
	_cavity.visible = not is_shut
	_shutters.visible = is_open
	_notches.visible = is_open
	_wreck.visible = is_broken
	_frame[3].visible = not is_broken
	_frame[0].rotation.z = 0.22 if is_broken else 0.0
	_frame[0].position = Vector3(-0.3, 1.2, -0.1) if is_broken else Vector3(0.0, 1.35, -0.1)
	_cavity_material.albedo_color = CAVITY.darkened(0.55) if is_broken else CAVITY
	for fmat in _frame_materials:
		fmat.albedo_color = BORDER.darkened(0.45) if is_broken else BORDER
	_notch_material.emission_energy_multiplier = FlashGuard.emit(NOTCH_ENERGY if is_open else 0.0)
	if _core_material != null:
		_core_material.emission_energy_multiplier = FlashGuard.emit((NOTCH_ENERGY * 1.25) if is_open else 0.0)
	if is_open:
		_pose_shutters(SHUTTER_OPEN_RAD)
	elif is_broken:
		_step_smoke(true)


func lit_colors() -> Array:
	var out := []
	for mi in find_children("*", "MeshInstance3D", true, false):
		var material := (mi as MeshInstance3D).material_override as StandardMaterial3D
		if mi.is_visible_in_tree() and material != null and material.emission_enabled and material.emission_energy_multiplier > 0.0:
			out.append(material.emission)
	return out


func visual_state() -> Dictionary:
	return {
		"state": state,
		"shutters_visible": _shutters != null and _shutters.visible,
		"shutter_count": _shutter_leaves.size(),
		"smoke_count": _smoke_wisps.size(),
		"wreck_visible": _wreck != null and _wreck.visible,
		"lit_count": lit_colors().size(),
	}


static func make_plate() -> MeshInstance3D:
	var plate := _part("SeamPlate", _bevel_slab(Vector3(SIZE.x, SIZE.y, 0.2), 0.06), Vector3.ZERO, _mat(COVER, 0.0, 0.52, 0.24), null)
	_part("PlateEdge", _bevel_slab(Vector3(SIZE.x + 0.1, 0.12, 0.24), 0.025), Vector3(0.0, SIZE.y * 0.5, 0.0), _mat(EDGE, 0.0, 0.56, 0.18), plate)
	plate.set_meta("inert", true)
	return plate


func hookable() -> bool:
	return state == WeakPoints.OPEN and collision_layer == Augments.STAKE_MASK


func knock(_direction: Vector3, _force: float) -> void:
	pass


func flash() -> void:
	pass


static func _bevel_slab(size: Vector3, bevel: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_bevel_box(st, Vector3.ZERO, size, bevel)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()


static func _cavity_mesh(size: Vector3) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_bevel_box(st, Vector3(0.0, 0.0, 0.06), Vector3(size.x, size.y, size.z * 0.84), 0.08)
	for i in 5:
		var y := lerpf(-size.y * 0.34, size.y * 0.34, float(i) / 4.0)
		_append_bevel_box(st, Vector3(0.0, y, -size.z * 0.36), Vector3(size.x * 0.86, 0.10, 0.14), 0.02)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()


static func _octa_core_mesh(r: float, depth: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 8
	var front := Vector3(0.0, 0.0, -depth)
	var back := Vector3(0.0, 0.0, depth * 0.5)
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		var p0 := Vector3(cos(a0) * r, sin(a0) * r, 0.0)
		var p1 := Vector3(cos(a1) * r, sin(a1) * r, 0.0)
		_tri(st, front, p1, p0)
		_tri(st, back, p0, p1)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()


static func _ring_mesh(r_in: float, r_out: float, h: float, segs: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hh := h * 0.5
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var c0 := cos(a0)
		var s0 := sin(a0)
		var c1 := cos(a1)
		var s1 := sin(a1)
		var ti0 := Vector3(c0 * r_in, hh, s0 * r_in)
		var to0 := Vector3(c0 * r_out, hh, s0 * r_out)
		var ti1 := Vector3(c1 * r_in, hh, s1 * r_in)
		var to1 := Vector3(c1 * r_out, hh, s1 * r_out)
		var bi0 := Vector3(c0 * r_in, -hh, s0 * r_in)
		var bo0 := Vector3(c0 * r_out, -hh, s0 * r_out)
		var bi1 := Vector3(c1 * r_in, -hh, s1 * r_in)
		var bo1 := Vector3(c1 * r_out, -hh, s1 * r_out)
		_quad(st, ti0, to0, to1, ti1)
		_quad(st, bo0, bi0, bi1, bo1)
		_quad(st, to0, bo0, bo1, to1)
		_quad(st, bi0, ti0, ti1, bi1)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()


static func _pipe_mesh(r: float, length: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 8
	var hl := length * 0.5
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var c0 := cos(a0)
		var s0 := sin(a0)
		var c1 := cos(a1)
		var s1 := sin(a1)
		var p00 := Vector3(c0 * r, -hl, s0 * r)
		var p10 := Vector3(c1 * r, -hl, s1 * r)
		var p11 := Vector3(c1 * r, hl, s1 * r)
		var p01 := Vector3(c0 * r, hl, s0 * r)
		_quad(st, p00, p10, p11, p01)
		_tri(st, Vector3(0.0, hl, 0.0), p01, p11)
		_tri(st, Vector3(0.0, -hl, 0.0), p10, p00)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()


static func _append_bevel_box(st: SurfaceTool, center: Vector3, size: Vector3, bevel: float) -> void:
	var h := size * 0.5
	var b := minf(bevel, minf(h.x, minf(h.y, h.z)) * 0.35)
	var xi := h.x - b
	var yi := h.y - b
	var zi := h.z - b
	_quad(st, center + Vector3(-xi, -yi, h.z), center + Vector3(xi, -yi, h.z), center + Vector3(xi, yi, h.z), center + Vector3(-xi, yi, h.z))
	_quad(st, center + Vector3(xi, -yi, -h.z), center + Vector3(-xi, -yi, -h.z), center + Vector3(-xi, yi, -h.z), center + Vector3(xi, yi, -h.z))
	_quad(st, center + Vector3(h.x, -yi, zi), center + Vector3(h.x, -yi, -zi), center + Vector3(h.x, yi, -zi), center + Vector3(h.x, yi, zi))
	_quad(st, center + Vector3(-h.x, -yi, -zi), center + Vector3(-h.x, -yi, zi), center + Vector3(-h.x, yi, zi), center + Vector3(-h.x, yi, -zi))
	_quad(st, center + Vector3(-xi, h.y, zi), center + Vector3(xi, h.y, zi), center + Vector3(xi, h.y, -zi), center + Vector3(-xi, h.y, -zi))
	_quad(st, center + Vector3(-xi, -h.y, -zi), center + Vector3(xi, -h.y, -zi), center + Vector3(xi, -h.y, zi), center + Vector3(-xi, -h.y, zi))
	for sy in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var a := center + Vector3(-xi, sy * h.y, sz * zi)
			var c := center + Vector3(xi, sy * h.y, sz * zi)
			var d := center + Vector3(xi, sy * yi, sz * h.z)
			var e := center + Vector3(-xi, sy * yi, sz * h.z)
			if sy * sz > 0.0:
				_quad(st, a, c, d, e)
			else:
				_quad(st, e, d, c, a)
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var a := center + Vector3(sx * xi, sy * h.y, -zi)
			var c := center + Vector3(sx * xi, sy * h.y, zi)
			var d := center + Vector3(sx * h.x, sy * yi, zi)
			var e := center + Vector3(sx * h.x, sy * yi, -zi)
			if sx * sy > 0.0:
				_quad(st, a, c, d, e)
			else:
				_quad(st, e, d, c, a)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var a := center + Vector3(sx * h.x, -yi, sz * zi)
			var c := center + Vector3(sx * h.x, yi, sz * zi)
			var d := center + Vector3(sx * xi, yi, sz * h.z)
			var e := center + Vector3(sx * xi, -yi, sz * h.z)
			if sx * sz > 0.0:
				_quad(st, a, c, d, e)
			else:
				_quad(st, e, d, c, a)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_tri(st, a, b, c)
	_tri(st, a, c, d)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.set_uv(Vector2(a.x, a.y))
	st.add_vertex(a)
	st.set_uv(Vector2(b.x, b.y))
	st.add_vertex(b)
	st.set_uv(Vector2(c.x, c.y))
	st.add_vertex(c)
