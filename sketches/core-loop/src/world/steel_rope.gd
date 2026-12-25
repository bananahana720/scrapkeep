extends RefCounted

# The drawn twisted rope and end tie-down clamp of a cable ride. Drawing only; the ride keeps its straight line and anchors.

const GuideMarks := preload("res://src/world/guide_marks.gd")
const LensWatch := preload("res://src/world/lens_watch.gd")
const SHADER := preload("res://src/world/steel_rope.gdshader")
const NEAR_SHADER := preload("res://src/world/steel_rope_near.gdshader")
# No rope is thinned farther from the lens than the first (ROPE_WHOLE_M in the shader). It takes the paint that can fade
# a little before and gives it back a little after.
const NEAR_M := Vector2(10.0, 10.0 + LensWatch.SLACK_M)
const HEMP_PATH := "res://assets/textures/pbr/w1_mooring_rope_%s.png"
const RADIUS_M := 0.085
const SIDES := 8
const STEP_M := 4.0
# What is fixed to the rope's end, bell and all: so far round it and so far back along it.
const CLAMP_R_M := 0.64
const CLAMP_LONG_M := 1.35

# World-matched rope finishes driven by spec["finish"] (never map IDs).
# "wind" uses the mountain's own mooring-rope hemp textures (greyer, fibrous, dark arm-wear on top).
# Deeper tones and darker grooves so ropes read from 100 m against both cloud and rock; zero emission.
const FINISHES := {
	"wind": {
		"use_hemp_tex": true,
		"hemp_tile_m": 1.15,
		"hemp_tint": Color(0.56, 0.56, 0.53),
		"hemp_desat": 0.62,
		"steel": Color(0.42, 0.41, 0.39),
		"groove": Color(0.11, 0.11, 0.10),
		"top_wear_col": Color(0.11, 0.10, 0.09),
		"far_edge_col": Color(0.08, 0.09, 0.10),
		"lay_m": 0.56,
		"strands": 3.0,
		"rope_rough": 0.90,
		"rope_metal": 0.0,
		"rope_spec": 0.18,
		"wear_rough": 0.72,
		"wear_strength": 0.76,
		"strand_relief": 0.70,
		"clamp": Color(0.76, 0.72, 0.66),
		"pin": Color(1.0, 0.86, 0.58),
	},
	"sluice": {
		"use_hemp_tex": false,
		"steel": Color(0.24, 0.27, 0.31),
		"groove": Color(0.06, 0.07, 0.09),
		"top_wear_col": Color(0.68, 0.72, 0.76),
		"far_edge_col": Color(0.06, 0.07, 0.09),
		"lay_m": 0.62,
		"strands": 6.0,
		"rope_rough": 0.44,
		"rope_metal": 0.52,
		"rope_spec": 0.55,
		"wear_rough": 0.62,
		"wear_strength": 0.56,
		"strand_relief": 0.60,
		"clamp": Color(0.74, 0.78, 0.82),
		"pin": Color(0.96, 0.98, 1.0),
	},
	"bore": {
		"use_hemp_tex": false,
		"steel": Color(0.32, 0.34, 0.36),
		"groove": Color(0.07, 0.08, 0.09),
		"top_wear_col": Color(0.78, 0.74, 0.64),
		"far_edge_col": Color(0.07, 0.08, 0.09),
		"lay_m": 0.62,
		"strands": 6.0,
		"rope_rough": 0.38,
		"rope_metal": 0.40,
		"rope_spec": 0.62,
		"wear_rough": 0.52,
		"wear_strength": 0.70,
		"strand_relief": 0.64,
		"clamp": Color(0.80, 0.82, 0.84),
		"pin": Color(1.0, 0.94, 0.80),
	},
	"default": {
		"use_hemp_tex": false,
		"steel": Color(0.28, 0.30, 0.32),
		"groove": Color(0.07, 0.08, 0.10),
		"top_wear_col": Color(0.72, 0.68, 0.58),
		"far_edge_col": Color(0.07, 0.08, 0.10),
		"lay_m": 0.62,
		"strands": 6.0,
		"rope_rough": 0.46,
		"rope_metal": 0.42,
		"rope_spec": 0.50,
		"wear_rough": 0.66,
		"wear_strength": 0.62,
		"strand_relief": 0.60,
		"clamp": Color(0.78, 0.80, 0.82),
		"pin": Color(0.98, 0.94, 0.84),
	},
}

static var _rope_mats := {}
static var _near_mats := {}
static var _clamp_mats := {}
static var _clamp_meshes := {}


# Gives a rope the paint that can fade while the lens is close to it.
class NearLens extends Node:
	var _view: MeshInstance3D
	var _to: Vector3
	var _slack := 0.0
	var _paints: Array[Material] = []

	func _init(view: MeshInstance3D, to: Vector3, sag_m: float, far: Material, near: Material) -> void:
		name = "NearLens"
		_view = view
		_to = to
		_slack = absf(sag_m)
		_paints = [far, near]

	func _enter_tree() -> void:
		LensWatch.join(self, _view.global_position, _view.to_global(_to), NEAR_M.x + _slack, false)
		LensWatch.ready_paint(self, _view.mesh, _paints[1], NEAR_SHADER)

	func _exit_tree() -> void:
		LensWatch.leave(self)

	func near_lens(near: bool) -> void:
		_view.material_override = _paints[int(near)]


static func reset_for_tests() -> void:
	_rope_mats.clear()
	_near_mats.clear()
	_clamp_mats.clear()
	_clamp_meshes.clear()


static func _preset_key(finish: String) -> String:
	return finish if FINISHES.has(finish) else "default"


static func _rope_material(finish: String) -> ShaderMaterial:
	var key := _preset_key(finish)
	if _rope_mats.has(key) and is_instance_valid(_rope_mats[key]):
		return _rope_mats[key]
	var p: Dictionary = FINISHES[key]
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("radius_m", RADIUS_M)
	mat.set_shader_parameter("steel", p["steel"])
	mat.set_shader_parameter("groove", p["groove"])
	mat.set_shader_parameter("top_wear_col", p["top_wear_col"])
	mat.set_shader_parameter("far_edge_col", p["far_edge_col"])
	mat.set_shader_parameter("lay_m", p["lay_m"])
	mat.set_shader_parameter("strands", p["strands"])
	mat.set_shader_parameter("rope_rough", p["rope_rough"])
	mat.set_shader_parameter("rope_metal", p["rope_metal"])
	mat.set_shader_parameter("rope_spec", p["rope_spec"])
	mat.set_shader_parameter("wear_rough", p["wear_rough"])
	mat.set_shader_parameter("wear_strength", p["wear_strength"])
	mat.set_shader_parameter("strand_relief", p["strand_relief"])
	var use_hemp: bool = p.get("use_hemp_tex", false)
	mat.set_shader_parameter("use_hemp_tex", use_hemp)
	if use_hemp:
		mat.set_shader_parameter("hemp_albedo", load(HEMP_PATH % "albedo"))
		mat.set_shader_parameter("hemp_normal", load(HEMP_PATH % "normal"))
		mat.set_shader_parameter("hemp_rough", load(HEMP_PATH % "roughness"))
		mat.set_shader_parameter("hemp_tile_m", p["hemp_tile_m"])
		mat.set_shader_parameter("hemp_tint", p["hemp_tint"])
		mat.set_shader_parameter("hemp_desat", p["hemp_desat"])
	_rope_mats[key] = mat
	return mat


static func _near_material(finish: String) -> ShaderMaterial:
	var key := _preset_key(finish)
	if not _near_mats.has(key) or not is_instance_valid(_near_mats[key]):
		var mat: ShaderMaterial = _rope_material(finish).duplicate()
		mat.shader = NEAR_SHADER
		_near_mats[key] = mat
	return _near_mats[key]


static func _clamp_material(finish: String) -> StandardMaterial3D:
	var key := _preset_key(finish)
	if _clamp_mats.has(key) and is_instance_valid(_clamp_mats[key]):
		return _clamp_mats[key]
	# Reuse scanned iron PBR (quarry iron for bore, sluice iron elsewhere) so clamps show real metal relief, not flat colour.
	var pbr_world := 2 if key == "bore" else 1
	var mat := GuideMarks.make_world_pbr_material(pbr_world, Color.WHITE, 0.36, 0.66, 0.9)
	mat.vertex_color_use_as_albedo = true
	_clamp_mats[key] = mat
	return mat


# Where the rope is at `u`, 0 at its start and 1 at its end.
static func at(from: Vector3, to: Vector3, sag_m: float, u: float) -> Vector3:
	return from.lerp(to, u) + Vector3.DOWN * sag_m * 4.0 * u * (1.0 - u)


static func build(from: Vector3, to: Vector3, sag_m: float, finish := "") -> MeshInstance3D:
	var rings := maxi(2, ceili(from.distance_to(to) / STEP_M)) + 1
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var faces := PackedInt32Array()
	var along := 0.0
	for r in rings:
		var u := r / float(rings - 1)
		var here := at(from, to, sag_m, u)
		if r > 0:
			along += here.distance_to(at(from, to, sag_m, (r - 1) / float(rings - 1)))
		var way := (at(from, to, sag_m, u + 0.01) - at(from, to, sag_m, u - 0.01)).normalized()
		var side := (way.cross(Vector3.UP) if absf(way.y) < 0.999 else Vector3.RIGHT).normalized()
		var up := side.cross(way)
		for s in SIDES + 1:
			var turn := s / float(SIDES)
			var out := side * cos(turn * TAU) + up * sin(turn * TAU)
			points.append(here - from + out * RADIUS_M)
			normals.append(out)
			tangents.append_array([way.x, way.y, way.z, 1.0])
			uvs.append(Vector2(along, turn))
			if r > 0 and s > 0:
				var k := r * (SIDES + 1) + s
				faces.append_array([k - 1, k - SIDES - 1, k, k - 1, k - SIDES - 2, k - SIDES - 1])
	var surface := []
	surface.resize(Mesh.ARRAY_MAX)
	surface[Mesh.ARRAY_VERTEX] = points
	surface[Mesh.ARRAY_NORMAL] = normals
	surface[Mesh.ARRAY_TANGENT] = tangents
	surface[Mesh.ARRAY_TEX_UV] = uvs
	surface[Mesh.ARRAY_INDEX] = faces
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface)
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = _rope_material(finish)
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.position = from
	view.add_child(NearLens.new(view, to - from, sag_m, view.material_override, _near_material(finish)))
	return view


# Compact forged tie-down fitting (socket sleeve, twin bolted U-clamps, eye/pin, and vertical mast saddle) at `to`.
# Visual only (zero collision), never blocks the ball. `mast_sy` is the scale Y of zip_anchor_mast.glb (0 if no mast).
static func build_end_clamp(from: Vector3, to: Vector3, sag_m: float, finish := "", has_arrival_bell := false, mast_sy := 0.0) -> Node3D:
	var way := (at(from, to, sag_m, 1.0) - at(from, to, sag_m, 0.98)).normalized()
	if way.length_squared() < 0.001:
		way = Vector3.FORWARD
	var up := Vector3.UP if absf(way.y) < 0.96 else Vector3.RIGHT
	var holder := Node3D.new()
	holder.position = to

	var key := "%s:%d" % [_preset_key(finish), 1 if has_arrival_bell else 0]
	var mesh: ArrayMesh
	if _clamp_meshes.has(key) and is_instance_valid(_clamp_meshes[key]):
		mesh = _clamp_meshes[key]
	else:
		mesh = _make_end_clamp_mesh(finish, has_arrival_bell)
		_clamp_meshes[key] = mesh
	var clamp_mat := _clamp_material(finish)
	var sleeve := MeshInstance3D.new()
	sleeve.name = "ClampSleeve"
	sleeve.mesh = mesh
	sleeve.material_override = clamp_mat
	sleeve.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Basis.looking_at maps -Z to `way`, so +Z runs back along the arriving rope toward `from`.
	sleeve.basis = Basis.looking_at(way, up)
	holder.add_child(sleeve)

	# World-vertical cast-iron pedestal/saddle connecting the fitting cleanly INTO the mast cradle trough.
	# In zip_anchor_mast.glb, the silver trough inner bottom sits at socket_cable (y=10.0) - 0.50 * sy -> world -0.18 - 0.50 * sy.
	if mast_sy > 0.0:
		var flat := Vector3(way.x, 0.0, way.z)
		var drop := 0.18 + 0.55 * mast_sy
		var top_off := -0.34 if has_arrival_bell else -0.06
		var saddle := MeshInstance3D.new()
		saddle.name = "MastSaddle"
		saddle.mesh = _make_saddle_mesh(finish, top_off, -drop, has_arrival_bell)
		saddle.material_override = clamp_mat
		saddle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if flat.length_squared() > 0.001:
			saddle.basis = Basis.looking_at(flat.normalized(), Vector3.UP)
		holder.add_child(saddle)

	return holder


static func _make_saddle_mesh(finish: String, top_y: float, bot_y: float, has_arrival_bell: bool) -> ArrayMesh:
	var p: Dictionary = FINISHES[_preset_key(finish)]
	var iron: Color = p["clamp"]
	var iron_dark := iron.darkened(0.32)
	var pin_col: Color = p["pin"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var h := maxf(0.12, top_y - bot_y)
	var mid_y := (top_y + bot_y) * 0.5
	var z_off := 0.02
	# Solid vertical post/pedestal reaching well into the silver cradle bottom.
	_add_box(st, Vector3(0.0, mid_y, z_off), Vector3(0.26 if has_arrival_bell else 0.30, h, 0.28 if has_arrival_bell else 0.30), iron_dark)
	# Wide curved-seat foot block resting squarely inside the silver U-trough.
	_add_box(st, Vector3(0.0, bot_y + 0.09, z_off), Vector3(0.54, 0.18, 0.42), iron)
	if not has_arrival_bell:
		# Clevis fork cheeks rising up around the eye ring at y=0, tied down with the cross pin.
		_add_box(st, Vector3(-0.125, -0.03, 0.02), Vector3(0.075, 0.24, 0.24), iron)
		_add_box(st, Vector3(0.125, -0.03, 0.02), Vector3(0.075, 0.24, 0.24), iron)
		_add_cyl(st, Vector3(-0.19, -0.01, 0.02), 0.056, 0.056, 0.045, 6, Vector3(0.0, 0.0, PI * 0.5), pin_col)
		_add_cyl(st, Vector3(0.19, -0.01, 0.02), 0.056, 0.056, 0.045, 6, Vector3(0.0, 0.0, PI * 0.5), pin_col)
	else:
		# Side cheek bolts anchoring the rear flange collar to the saddle.
		_add_cyl(st, Vector3(-0.29, bot_y + 0.10, z_off), 0.048, 0.048, 0.05, 6, Vector3(0.0, 0.0, PI * 0.5), pin_col)
		_add_cyl(st, Vector3(0.29, bot_y + 0.10, z_off), 0.048, 0.048, 0.05, 6, Vector3(0.0, 0.0, PI * 0.5), pin_col)
	return st.commit()


static func _make_end_clamp_mesh(finish: String, has_arrival_bell: bool) -> ArrayMesh:
	var p: Dictionary = FINISHES[_preset_key(finish)]
	var iron: Color = p["clamp"]
	var iron_dark := iron.darkened(0.30)
	var pin_col: Color = p["pin"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var z0 := 0.40 if has_arrival_bell else 0.08
	if not has_arrival_bell:
		# Forged eye loop + cross clevis pin holding the rope end where no arrival bell sits.
		_add_torus_x(st, Vector3(0.0, 0.0, -0.02), 0.16, 0.055, 14, 8, iron)
		_add_cyl(st, Vector3(0.0, 0.0, -0.02), 0.052, 0.052, 0.36, 8, Vector3(0.0, 0.0, PI * 0.5), pin_col)
	else:
		# Flush circular rear collar plate seated right behind CableArrivalFitting's dark sleeve (z=0.41).
		_add_cyl(st, Vector3(0.0, 0.0, 0.41), 0.24, 0.24, 0.07, 12, Vector3(PI * 0.5, 0.0, 0.0), iron_dark)

	# Tapered wire-rope socket / ferrule sleeve gripping the 0.085 m radius rope tightly.
	_add_cyl(st, Vector3(0.0, 0.0, z0 + 0.22), 0.118, 0.170, 0.44, 12, Vector3(PI * 0.5, 0.0, 0.0), iron)
	_add_cyl(st, Vector3(0.0, 0.0, z0 + 0.02), 0.185, 0.185, 0.06, 12, Vector3(PI * 0.5, 0.0, 0.0), iron_dark)

	# Twin solid bolted U-clamp saddles behind the socket, tight around the 0.085 m radius rope.
	for off in [0.58, 0.88]:
		var cz := z0 + float(off)
		_add_cyl(st, Vector3(0.0, 0.0, cz), 0.125, 0.125, 0.13, 10, Vector3(PI * 0.5, 0.0, 0.0), iron_dark)
		_add_box(st, Vector3(0.0, 0.122, cz), Vector3(0.29, 0.075, 0.14), iron)
		_add_cyl(st, Vector3(-0.095, 0.178, cz), 0.038, 0.038, 0.062, 6, Vector3.ZERO, pin_col)
		_add_cyl(st, Vector3(0.095, 0.178, cz), 0.038, 0.038, 0.062, 6, Vector3.ZERO, pin_col)

	return st.commit()


# Godot 4 cull_back expects CW front faces: (v1 - v0).cross(v2 - v0).dot(outward_normal) < 0.
static func _add_box(st: SurfaceTool, center: Vector3, size: Vector3, col: Color) -> void:
	var h := size * 0.5
	var c := [
		center + Vector3(-h.x, -h.y, -h.z), center + Vector3(h.x, -h.y, -h.z),
		center + Vector3(h.x, h.y, -h.z), center + Vector3(-h.x, h.y, -h.z),
		center + Vector3(-h.x, -h.y, h.z), center + Vector3(h.x, -h.y, h.z),
		center + Vector3(h.x, h.y, h.z), center + Vector3(-h.x, h.y, h.z),
	]
	for f in [
		[4, 5, 6, 7, Vector3.BACK], [1, 0, 3, 2, Vector3.FORWARD],
		[5, 1, 2, 6, Vector3.RIGHT], [0, 4, 7, 3, Vector3.LEFT],
		[7, 6, 2, 3, Vector3.UP], [0, 1, 5, 4, Vector3.DOWN],
	]:
		var n: Vector3 = f[4]
		for idx in [f[0], f[2], f[1], f[0], f[3], f[2]]:
			st.set_normal(n)
			st.set_color(col)
			st.add_vertex(c[idx])


static func _add_cyl(st: SurfaceTool, center: Vector3, r0: float, r1: float, length: float, segs: int, rot: Vector3, col: Color) -> void:
	var basis := Basis.from_euler(rot)
	var h := length * 0.5
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var p00 := center + basis * Vector3(cos(a0) * r0, -h, sin(a0) * r0)
		var p01 := center + basis * Vector3(cos(a1) * r0, -h, sin(a1) * r0)
		var p10 := center + basis * Vector3(cos(a0) * r1, h, sin(a0) * r1)
		var p11 := center + basis * Vector3(cos(a1) * r1, h, sin(a1) * r1)
		# Outward normal matches CW winding (p10 - p00) x (p01 - p00).
		var n := (p10 - p00).cross(p01 - p00).normalized()
		for v in [p00, p01, p11, p00, p11, p10]:
			st.set_normal(n)
			st.set_color(col)
			st.add_vertex(v)
	var c0 := center + basis * Vector3(0.0, -h, 0.0)
	var c1 := center + basis * Vector3(0.0, h, 0.0)
	var n0 := basis * Vector3.DOWN
	var n1 := basis * Vector3.UP
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var b0 := center + basis * Vector3(cos(a0) * r0, -h, sin(a0) * r0)
		var b1 := center + basis * Vector3(cos(a1) * r0, -h, sin(a1) * r0)
		var t0 := center + basis * Vector3(cos(a0) * r1, h, sin(a0) * r1)
		var t1 := center + basis * Vector3(cos(a1) * r1, h, sin(a1) * r1)
		for v in [c0, b1, b0]:
			st.set_normal(n0)
			st.set_color(col)
			st.add_vertex(v)
		for v in [c1, t0, t1]:
			st.set_normal(n1)
			st.set_color(col)
			st.add_vertex(v)


static func _add_torus_x(st: SurfaceTool, center: Vector3, major_r: float, minor_r: float, segs: int, sides: int, col: Color) -> void:
	for i in segs:
		var u0 := TAU * float(i) / float(segs)
		var u1 := TAU * float(i + 1) / float(segs)
		for j in sides:
			var v0 := TAU * float(j) / float(sides)
			var v1 := TAU * float(j + 1) / float(sides)
			var p00 := _torus_pt(center, major_r, minor_r, u0, v0)
			var p10 := _torus_pt(center, major_r, minor_r, u1, v0)
			var p11 := _torus_pt(center, major_r, minor_r, u1, v1)
			var p01 := _torus_pt(center, major_r, minor_r, u0, v1)
			var n := (p01 - p00).cross(p10 - p00).normalized()
			for v in [p00, p11, p10, p00, p01, p11]:
				st.set_normal(n)
				st.set_color(col)
				st.add_vertex(v)


static func _torus_pt(center: Vector3, major_r: float, minor_r: float, u: float, v: float) -> Vector3:
	var rad := major_r + cos(v) * minor_r
	return center + Vector3(sin(v) * minor_r, cos(u) * rad, sin(u) * rad)
