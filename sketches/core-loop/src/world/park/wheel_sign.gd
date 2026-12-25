extends Node3D

# Wind-driven signal rig bolted to the crown of an Islands Warden rope wheel arch.
# Origin sits at wheel.mouth under Basis.looking_at(way) (+Z faces the approaching bowl, -Z follows the cable).
# Everything starts above y = 7.45 m (11+ m above ground), clear of ball reach and the 7 m ring opening.

const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const TEX_SAIL_ALB := "res://assets/textures/pbr/nb3_w3_sailcloth_canopy_albedo.png"
const TEX_SAIL_NRM := "res://assets/textures/pbr/nb3_w3_sailcloth_canopy_normal.png"
const TEX_SAIL_RGH := "res://assets/textures/pbr/nb3_w3_sailcloth_canopy_roughness.png"
const TEX_ASH_ALB := "res://assets/textures/pbr/w3_ash_beam_albedo.png"
const TEX_ASH_NRM := "res://assets/textures/pbr/w3_ash_beam_normal.png"
const TEX_ASH_RGH := "res://assets/textures/pbr/w3_ash_beam_roughness.png"
const TEX_ROPE_ALB := "res://assets/textures/pbr/w3_tarred_rope_albedo.png"
const TEX_ROPE_NRM := "res://assets/textures/pbr/w3_tarred_rope_normal.png"
const TEX_ROPE_RGH := "res://assets/textures/pbr/w3_tarred_rope_roughness.png"
const TEX_IRON_NRM := "res://assets/textures/pbr/w3_cast_bronze_normal.png"
const TEX_IRON_RGH := "res://assets/textures/pbr/w3_cast_bronze_roughness.png"

# Material tones: raw linen, earthy ochre-tan, tarred hemp, dark forged iron (no red, no amber, no glow).
const COL_LINEN := Color(0.87, 0.83, 0.74)
const COL_OCHRE := Color(0.50, 0.41, 0.28)
const COL_TAR := Color(0.14, 0.14, 0.13)
const COL_IRON := Color(0.17, 0.18, 0.19)
const COL_ASH := Color(0.76, 0.70, 0.60)
const COL_HEMP := Color(0.32, 0.28, 0.22)

# Geometry anchored on the arch crown at z = -0.2 m (clear of the rotating hemp hoops at z = +1.1, +3.3 m).
const MAST_Z := -0.2
const ARCH_R := 8.15
const PIVOT_Y := 8.95
const MAST_H := 20.6
const CROSS_YARD_Y := 9.8
const CROSS_YARD_W := 8.4
const ROTOR_Y := 19.2
const ROTOR_Z := 0.85
const ROTOR_R := 7.6
const BLADE_COUNT := 4

# Motion parameters.
const SPIN_RAD_S := 0.95
const CALM_SPIN_RAD_S := 0.24
const STOW_PITCH_RAD := -1.50
const DEPLOY_SPEED := 1.25
const SWAY_SPEED := 1.85

var _mats := {}
var _meshes := {}

var _on := true
var _deploy := 1.0
var _spin_phase := 0.0
var _sway_t := 0.0
var _boom: Node3D
var _rotor: Node3D
var _sail_ring: Node3D
var _banner: Node3D


func run(on: bool) -> void:
	_on = on
	if not is_inside_tree():
		_deploy = 1.0 if on else 0.0
		if is_instance_valid(_boom):
			_apply_pose()


func _ready() -> void:
	if _boom != null:
		return
	_ensure_assets()
	_build_saddle()
	_boom = Node3D.new()
	_boom.name = "SignalBoom"
	_boom.position = Vector3(0.0, PIVOT_Y, MAST_Z)
	add_child(_boom)
	_build_mast()
	_build_banner()
	_build_rotor()
	_deploy = 1.0 if _on else 0.0
	_spin_phase = fposmod(absf(global_position.x * 0.13 + global_position.z * 0.07), TAU)
	_sway_t = _spin_phase * 1.7
	_apply_pose()


func _process(delta: float) -> void:
	if _boom == null:
		return
	var target := 1.0 if _on else 0.0
	var changed := not is_equal_approx(_deploy, target)
	if changed:
		_deploy = move_toward(_deploy, target, delta * DEPLOY_SPEED)
	if _deploy <= 0.0001 and not changed:
		return
	var calm := MotionPrefs.reduced_motion
	var spin_rate := (CALM_SPIN_RAD_S if calm else SPIN_RAD_S) * _deploy
	_spin_phase = fposmod(_spin_phase + spin_rate * delta, TAU)
	_sway_t = fposmod(_sway_t + (0.6 if calm else SWAY_SPEED) * delta, TAU * 8.0)
	_apply_pose()


func _apply_pose() -> void:
	var eased := smoothstep(0.0, 1.0, _deploy)
	_boom.rotation.x = lerpf(STOW_PITCH_RAD, 0.0, eased)
	if is_instance_valid(_rotor):
		_rotor.rotation.z = _spin_phase
	if is_instance_valid(_sail_ring):
		var furl := lerpf(0.16, 1.0, eased)
		_sail_ring.scale = Vector3(1.0, 1.0, 1.0)
		for i in _sail_ring.get_child_count():
			var sail := _sail_ring.get_child(i) as Node3D
			sail.scale = Vector3(1.0, furl, 1.0)
	if is_instance_valid(_banner):
		var drop_y := lerpf(0.20, 1.0, eased)
		var sway := (0.015 if MotionPrefs.reduced_motion else 0.085) * eased
		_banner.scale = Vector3(1.0, drop_y, 1.0)
		_banner.rotation.x = sin(_sway_t) * sway + 0.04 * eased


func _build_saddle() -> void:
	var saddle := MeshInstance3D.new()
	saddle.name = "CrownSaddle"
	saddle.mesh = _meshes["saddle"]
	saddle.material_override = _mats["iron"]
	saddle.position = Vector3(0.0, 0.0, MAST_Z)
	saddle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(saddle)
	var straps := MeshInstance3D.new()
	straps.name = "CrownStraps"
	straps.mesh = _meshes["straps"]
	straps.material_override = _mats["rope"]
	straps.position = Vector3(0.0, 0.0, MAST_Z)
	straps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(straps)


func _build_mast() -> void:
	var spar := MeshInstance3D.new()
	spar.name = "MastSpar"
	spar.mesh = _meshes["mast_ash"]
	spar.material_override = _mats["ash"]
	spar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_boom.add_child(spar)
	var iron := MeshInstance3D.new()
	iron.name = "MastIron"
	iron.mesh = _meshes["mast_iron"]
	iron.material_override = _mats["iron"]
	iron.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_boom.add_child(iron)
	var rope := MeshInstance3D.new()
	rope.name = "MastLashings"
	rope.mesh = _meshes["mast_rope"]
	rope.material_override = _mats["rope"]
	rope.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_boom.add_child(rope)


func _build_banner() -> void:
	_banner = Node3D.new()
	_banner.name = "SignalBanner"
	_banner.position = Vector3(0.0, CROSS_YARD_Y - 0.32, 0.14)
	_boom.add_child(_banner)
	var cloth := MeshInstance3D.new()
	cloth.name = "BannerCloth"
	cloth.mesh = _meshes["banner_cloth"]
	cloth.material_override = _mats["cloth"]
	cloth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_banner.add_child(cloth)


func _build_rotor() -> void:
	_rotor = Node3D.new()
	_rotor.name = "WindRotor"
	_rotor.position = Vector3(0.0, ROTOR_Y, ROTOR_Z)
	_boom.add_child(_rotor)
	var spars := MeshInstance3D.new()
	spars.name = "RotorSpars"
	spars.mesh = _meshes["rotor_ash"]
	spars.material_override = _mats["ash"]
	spars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rotor.add_child(spars)
	var iron := MeshInstance3D.new()
	iron.name = "RotorIron"
	iron.mesh = _meshes["rotor_iron"]
	iron.material_override = _mats["iron"]
	iron.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rotor.add_child(iron)
	var guys := MeshInstance3D.new()
	guys.name = "RotorRigging"
	guys.mesh = _meshes["rotor_rope"]
	guys.material_override = _mats["rope"]
	guys.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rotor.add_child(guys)
	_sail_ring = Node3D.new()
	_sail_ring.name = "RotorSails"
	_rotor.add_child(_sail_ring)
	for i in BLADE_COUNT:
		var blade := MeshInstance3D.new()
		blade.name = "Sail%d" % (i + 1)
		blade.mesh = _meshes["blade_cloth"]
		blade.material_override = _mats["cloth"]
		blade.rotation.z = TAU * float(i) / float(BLADE_COUNT)
		blade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_sail_ring.add_child(blade)


func _ensure_assets() -> void:
	if not _mats.is_empty():
		return
	_mats["cloth"] = _make_cloth_mat()
	_mats["ash"] = _make_pbr_mat(TEX_ASH_ALB, TEX_ASH_NRM, TEX_ASH_RGH, COL_ASH, 0.90, 0.0, 0.65, false)
	_mats["rope"] = _make_pbr_mat(TEX_ROPE_ALB, TEX_ROPE_NRM, TEX_ROPE_RGH, COL_HEMP, 0.96, 0.0, 0.85, false)
	_mats["iron"] = _make_pbr_mat("", TEX_IRON_NRM, TEX_IRON_RGH, COL_IRON, 0.56, 0.72, 0.45, false)

	_meshes["saddle"] = _make_saddle_mesh()
	_meshes["straps"] = _make_saddle_straps_mesh()
	_meshes["mast_ash"] = _make_mast_ash_mesh()
	_meshes["mast_iron"] = _make_mast_iron_mesh()
	_meshes["mast_rope"] = _make_mast_rope_mesh()
	_meshes["banner_cloth"] = _make_banner_mesh()
	_meshes["rotor_ash"] = _make_rotor_ash_mesh()
	_meshes["rotor_iron"] = _make_rotor_iron_mesh()
	_meshes["rotor_rope"] = _make_rotor_rope_mesh()
	_meshes["blade_cloth"] = _make_blade_mesh()


static func _make_cloth_mat() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color.WHITE
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = load(TEX_SAIL_ALB) as Texture2D
	mat.normal_enabled = true
	mat.normal_texture = load(TEX_SAIL_NRM) as Texture2D
	mat.normal_scale = 0.45
	mat.roughness = 0.95
	mat.roughness_texture = load(TEX_SAIL_RGH) as Texture2D
	mat.metallic = 0.0
	mat.metallic_specular = 0.08
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.emission_enabled = false
	mat.uv1_scale = Vector3(1.5, 1.5, 1.0)
	return mat


static func _make_pbr_mat(alb: String, nrm: String, rgh: String, tint: Color, rough: float, metal: float, nrm_depth: float, cull_off: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	if alb != "":
		mat.albedo_texture = load(alb) as Texture2D
	if nrm != "":
		mat.normal_enabled = true
		mat.normal_texture = load(nrm) as Texture2D
		mat.normal_scale = nrm_depth
	if rgh != "":
		mat.roughness_texture = load(rgh) as Texture2D
	mat.roughness = rough
	mat.metallic = metal
	mat.metallic_specular = 0.14 if metal < 0.1 else 0.45
	mat.emission_enabled = false
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED if cull_off else BaseMaterial3D.CULL_BACK
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE * 0.45
	return mat


# Fixed dark-iron saddle hugging the ash arch crown from y = 7.45..9.15 m (clear of the 7.0 m opening).
static func _make_saddle_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Central saddle block astride the crown.
	_add_box(st, Vector3(0.0, 8.38, 0.0), Vector3(2.2, 0.78, 1.75))
	# Twin pivot ears holding the mast hinge pin.
	_add_box(st, Vector3(-0.78, PIVOT_Y, 0.0), Vector3(0.32, 1.12, 1.18))
	_add_box(st, Vector3(0.78, PIVOT_Y, 0.0), Vector3(0.32, 1.12, 1.18))
	# Horizontal hinge axle pin.
	_add_cyl(st, Vector3(-1.12, PIVOT_Y, 0.0), Vector3(1.12, PIVOT_Y, 0.0), 0.22, 0.22, 10)
	# Twin curved iron cheek braces hugging down the arch rim.
	for sx: float in [-1.0, 1.0]:
		var p0 := Vector3(sx * 1.05, 8.35, 0.0)
		var p1 := Vector3(sx * 2.55, 7.72, 0.0)
		_add_box_between(st, p0, p1, 0.48, 1.62)
		# Bolt bosses on both bowl and cable faces.
		for sz: float in [-0.84, 0.84]:
			_add_box(st, Vector3(sx * 2.35, 7.80, sz), Vector3(0.28, 0.28, 0.14))
			_add_box(st, Vector3(sx * 1.25, 8.26, sz), Vector3(0.28, 0.28, 0.14))
	return st.commit()


static func _make_saddle_straps_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sx: float in [-1.0, 1.0]:
		var p := Vector3(sx * 2.05, 7.92, 0.0)
		_add_cyl(st, p + Vector3(0.0, 0.0, -0.92), p + Vector3(0.0, 0.0, 0.92), 0.34, 0.34, 8)
	return st.commit()


# Tapered ash mast spar + horizontal cross-yard for the hanging signal cloth.
static func _make_mast_ash_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_cyl(st, Vector3(0.0, -0.3, 0.0), Vector3(0.0, MAST_H, 0.0), 0.46, 0.22, 10)
	_add_cyl(st, Vector3(-CROSS_YARD_W * 0.5, CROSS_YARD_Y, 0.12), Vector3(CROSS_YARD_W * 0.5, CROSS_YARD_Y, 0.12), 0.22, 0.22, 8)
	# Twin angled timber knee struts up to the cross-yard.
	for sx: float in [-1.0, 1.0]:
		_add_cyl(st, Vector3(sx * 0.38, 6.9, 0.05), Vector3(sx * 2.75, CROSS_YARD_Y - 0.1, 0.12), 0.14, 0.12, 6)
	return st.commit()


# Iron mast bands, collar socket, axle housing at the rotor hub, and cross-yard tip caps.
static func _make_mast_iron_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Base socket sleeve.
	_add_cyl(st, Vector3(0.0, -0.35, 0.0), Vector3(0.0, 1.15, 0.0), 0.56, 0.52, 10)
	# Structural hoops up the spar.
	for h: float in [4.2, 8.1, 11.4, 15.2, 18.2]:
		var r := lerpf(0.46, 0.22, h / MAST_H) + 0.06
		_add_cyl(st, Vector3(0.0, h - 0.22, 0.0), Vector3(0.0, h + 0.22, 0.0), r, r, 10)
	# Rotor axle housing & forward bearing stub.
	_add_box(st, Vector3(0.0, ROTOR_Y, 0.32), Vector3(1.18, 1.24, 1.18))
	_add_cyl(st, Vector3(0.0, ROTOR_Y, 0.0), Vector3(0.0, ROTOR_Y, ROTOR_Z + 0.55), 0.34, 0.30, 10)
	# Cross-yard clamp & end caps.
	_add_box(st, Vector3(0.0, CROSS_YARD_Y, 0.06), Vector3(0.84, 0.62, 0.72))
	for sx: float in [-1.0, 1.0]:
		_add_cyl(st, Vector3(sx * (CROSS_YARD_W * 0.5 - 0.35), CROSS_YARD_Y, 0.12), Vector3(sx * (CROSS_YARD_W * 0.5 + 0.18), CROSS_YARD_Y, 0.12), 0.27, 0.25, 8)
	# Mast finial cap.
	_add_cyl(st, Vector3(0.0, MAST_H - 0.15, 0.0), Vector3(0.0, MAST_H + 1.05, 0.0), 0.28, 0.06, 8)
	return st.commit()


# Hemp shrouds/stays stabilizing the cross-yard and lower spar.
static func _make_mast_rope_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sx: float in [-1.0, 1.0]:
		_add_cyl(st, Vector3(sx * 3.85, CROSS_YARD_Y + 0.08, 0.12), Vector3(0.0, 13.4, 0.0), 0.065, 0.065, 6)
		_add_cyl(st, Vector3(sx * 1.95, 0.15, 0.0), Vector3(sx * 0.28, 6.2, 0.0), 0.075, 0.075, 6)
	# Yard lashing wraps.
	for lx: float in [-3.4, -1.9, 1.9, 3.4]:
		_add_cyl(st, Vector3(lx - 0.12, CROSS_YARD_Y, 0.12), Vector3(lx + 0.12, CROSS_YARD_Y, 0.12), 0.26, 0.26, 6)
	return st.commit()


# Swallowtail canvas signal cloth hanging below the cross-yard.
# High-contrast dark tarred hem + pale raw linen body + muted ochre-tan middle bar for greyscale readability.
static func _make_banner_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_w := CROSS_YARD_W * 0.43
	var total_h := 6.8
	var cols := 8
	var rows := 10
	var border_u := 0.13
	var band_lo := 0.36
	var band_hi := 0.60
	var verts: Array[Vector3] = []
	var uvs: Array[Vector2] = []
	var cols_v: Array[Color] = []
	for j in rows + 1:
		var v := float(j) / float(rows)
		for i in cols + 1:
			var u := float(i) / float(cols)
			var x := lerpf(-half_w, half_w, u)
			var notch := 1.45 * (1.0 - absf(u * 2.0 - 1.0)) * smoothstep(0.65, 1.0, v)
			var y := -(v * total_h - notch)
			var belly := 0.55 * sin(PI * v) * (1.0 - pow(absf(u * 2.0 - 1.0), 2.5))
			verts.append(Vector3(x, y, belly))
			uvs.append(Vector2(u, v))
			var edge_u := minf(u, 1.0 - u)
			var edge_v := minf(v, 1.0 - v)
			var c := COL_LINEN
			if edge_u < border_u or edge_v < 0.08 or v > 0.90:
				c = COL_TAR
			elif v >= band_lo and v <= band_hi:
				c = COL_OCHRE
			cols_v.append(c)
	for j in rows:
		for i in cols:
			var a := j * (cols + 1) + i
			var b := a + 1
			var c := a + cols + 1
			var d := c + 1
			_add_colored_quad(st, verts[a], verts[b], verts[d], verts[c], uvs[a], uvs[b], uvs[d], uvs[c], cols_v[a], cols_v[b], cols_v[d], cols_v[c])
	return st.commit()


# Four radial ash spars for the spinning wind-signal rotor.
static func _make_rotor_ash_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in BLADE_COUNT:
		var a := TAU * float(i) / float(BLADE_COUNT)
		var dir := Vector3(cos(a), sin(a), 0.0)
		_add_cyl(st, dir * 0.72, dir * ROTOR_R, 0.24, 0.13, 8)
		# Cross-battens holding the canvas sails taut.
		var side := Vector3(-sin(a), cos(a), 0.0)
		for f: float in [0.40, 0.70, 0.95]:
			var p := dir * (ROTOR_R * f)
			var w := lerpf(1.4, 2.7, f)
			_add_cyl(st, p - side * 0.18, p + side * w, 0.09, 0.07, 6)
	return st.commit()


static func _make_rotor_iron_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Heavy iron hub wheel + rim ring + nose cap.
	_add_cyl(st, Vector3(0.0, 0.0, -0.38), Vector3(0.0, 0.0, 0.56), 1.02, 0.96, 12)
	_add_cyl(st, Vector3(0.0, 0.0, 0.56), Vector3(0.0, 0.0, 0.98), 0.48, 0.26, 10)
	# Tip ferrules & root collars on each spar.
	for i in BLADE_COUNT:
		var a := TAU * float(i) / float(BLADE_COUNT)
		var dir := Vector3(cos(a), sin(a), 0.0)
		_add_cyl(st, dir * 0.85, dir * 1.65, 0.30, 0.28, 8)
		_add_cyl(st, dir * (ROTOR_R - 0.55), dir * (ROTOR_R + 0.16), 0.17, 0.15, 8)
	return st.commit()


# Polygonal hemp guy-lines linking the 4 rotor spars (reads sharply at 120 m).
static func _make_rotor_rope_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring_r: float in [ROTOR_R * 0.52, ROTOR_R * 0.90]:
		var thick := 0.085 if ring_r > ROTOR_R * 0.7 else 0.065
		for i in BLADE_COUNT:
			var a0 := TAU * float(i) / float(BLADE_COUNT)
			var a1 := TAU * float(i + 1) / float(BLADE_COUNT)
			var p0 := Vector3(cos(a0) * ring_r, sin(a0) * ring_r, 0.0)
			var p1 := Vector3(cos(a1) * ring_r, sin(a1) * ring_r, 0.0)
			_add_cyl(st, p0, p1, thick, thick, 6)
	return st.commit()


# Single tapered canvas jib-sail blade extending along +X from r = 1.65..ROTOR_R.
# Vertex-coloured: dark tarred leading/outer hem, raw linen core, bold ochre-tan outer stripe.
static func _make_blade_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r0 := 1.70
	var r1 := ROTOR_R - 0.25
	var segs_r := 7
	var segs_w := 4
	var verts: Array[Vector3] = []
	var uvs: Array[Vector2] = []
	var cols_v: Array[Color] = []
	for j in segs_r + 1:
		var u := float(j) / float(segs_r)
		var r := lerpf(r0, r1, u)
		var width := lerpf(1.45, 3.05, u)
		for i in segs_w + 1:
			var v := float(i) / float(segs_w)
			var y := v * width
			# Pitch twist + subtle billow catches light differently on each quadrant as it spins.
			var z := -v * lerpf(0.28, 0.78, u) + sin(PI * v) * 0.34 * sin(PI * (0.15 + u * 0.75))
			verts.append(Vector3(r, y, z))
			uvs.append(Vector2(u, v))
			var c := COL_LINEN
			if i == 0 or i == segs_w or j == 0 or j == segs_r:
				c = COL_TAR
			elif u >= 0.56 and u <= 0.80:
				c = COL_OCHRE
			cols_v.append(c)
	for j in segs_r:
		for i in segs_w:
			var a := j * (segs_w + 1) + i
			var b := a + 1
			var c := a + segs_w + 1
			var d := c + 1
			_add_colored_quad(st, verts[a], verts[c], verts[d], verts[b], uvs[a], uvs[c], uvs[d], uvs[b], cols_v[a], cols_v[c], cols_v[d], cols_v[b])
	return st.commit()


static func _add_colored_quad(
	st: SurfaceTool,
	a: Vector3, b: Vector3, c: Vector3, d: Vector3,
	ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2,
	ca: Color, cb: Color, cc: Color, cd: Color,
) -> void:
	var n := (c - a).cross(b - a).normalized()
	if n.length_squared() < 0.01:
		n = Vector3.BACK
	st.set_normal(n)
	st.set_uv(ua); st.set_color(ca); st.add_vertex(a)
	st.set_uv(ub); st.set_color(cb); st.add_vertex(b)
	st.set_uv(uc); st.set_color(cc); st.add_vertex(c)
	st.set_uv(ua); st.set_color(ca); st.add_vertex(a)
	st.set_uv(uc); st.set_color(cc); st.add_vertex(c)
	st.set_uv(ud); st.set_color(cd); st.add_vertex(d)


static func _add_box(st: SurfaceTool, center: Vector3, size: Vector3) -> void:
	var h := size * 0.5
	var p := [
		center + Vector3(-h.x, -h.y, -h.z),
		center + Vector3(h.x, -h.y, -h.z),
		center + Vector3(h.x, h.y, -h.z),
		center + Vector3(-h.x, h.y, -h.z),
		center + Vector3(-h.x, -h.y, h.z),
		center + Vector3(h.x, -h.y, h.z),
		center + Vector3(h.x, h.y, h.z),
		center + Vector3(-h.x, h.y, h.z),
	]
	_emit_box_faces(st, p)


static func _add_box_between(st: SurfaceTool, a: Vector3, b: Vector3, thick_y: float, depth_z: float) -> void:
	var span := b - a
	var length := span.length()
	if length < 0.001:
		return
	var ax := span / length
	var ref := Vector3.BACK if absf(ax.z) < 0.9 else Vector3.UP
	var ay := ref.cross(ax).normalized()
	var az := ax.cross(ay).normalized()
	var mid := (a + b) * 0.5
	var basis := Basis(ax * length, ay * thick_y, az * depth_z)
	var xf := Transform3D(basis, mid)
	var p := [
		xf * Vector3(-0.5, -0.5, -0.5),
		xf * Vector3(0.5, -0.5, -0.5),
		xf * Vector3(0.5, 0.5, -0.5),
		xf * Vector3(-0.5, 0.5, -0.5),
		xf * Vector3(-0.5, -0.5, 0.5),
		xf * Vector3(0.5, -0.5, 0.5),
		xf * Vector3(0.5, 0.5, 0.5),
		xf * Vector3(-0.5, 0.5, 0.5),
	]
	_emit_box_faces(st, p)


static func _emit_box_faces(st: SurfaceTool, p: Array) -> void:
	var faces := [
		[4, 7, 6, 5],
		[1, 2, 3, 0],
		[5, 6, 2, 1],
		[0, 3, 7, 4],
		[7, 3, 2, 6],
		[0, 4, 5, 1],
	]
	for f: Array in faces:
		var a: Vector3 = p[f[0]]
		var b: Vector3 = p[f[1]]
		var c: Vector3 = p[f[2]]
		var d: Vector3 = p[f[3]]
		var n := (c - a).cross(b - a).normalized()
		st.set_normal(n)
		st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(a)
		st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(b)
		st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(c)
		st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(a)
		st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(c)
		st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(d)


static func _add_cyl(st: SurfaceTool, a: Vector3, b: Vector3, ra: float, rb: float, segs: int) -> void:
	var span := b - a
	var length := span.length()
	if length < 0.001:
		return
	var axis := span / length
	var ref := Vector3.UP if absf(axis.y) < 0.92 else Vector3.RIGHT
	var u := axis.cross(ref).normalized()
	var v := u.cross(axis).normalized()
	for i in segs:
		var t0 := TAU * float(i) / float(segs)
		var t1 := TAU * float(i + 1) / float(segs)
		var d0 := u * cos(t0) + v * sin(t0)
		var d1 := u * cos(t1) + v * sin(t1)
		var p0 := a + d0 * ra
		var p1 := a + d1 * ra
		var p2 := b + d1 * rb
		var p3 := b + d0 * rb
		var n := (d0 + d1).normalized()
		st.set_normal(n)
		st.set_uv(Vector2(float(i) / float(segs), 0.0)); st.add_vertex(p0)
		st.set_uv(Vector2(float(i + 1) / float(segs), 0.0)); st.add_vertex(p1)
		st.set_uv(Vector2(float(i + 1) / float(segs), 1.0)); st.add_vertex(p2)
		st.set_uv(Vector2(float(i) / float(segs), 0.0)); st.add_vertex(p0)
		st.set_uv(Vector2(float(i + 1) / float(segs), 1.0)); st.add_vertex(p2)
		st.set_uv(Vector2(float(i) / float(segs), 1.0)); st.add_vertex(p3)
	# End caps.
	for cap in [[a, ra, -axis, true], [b, rb, axis, false]]:
		var ctr: Vector3 = cap[0]
		var rad: float = cap[1]
		var n: Vector3 = cap[2]
		var flip: bool = cap[3]
		st.set_normal(n)
		for i in segs:
			var t0 := TAU * float(i) / float(segs)
			var t1 := TAU * float(i + 1) / float(segs)
			var q0 := ctr + (u * cos(t0) + v * sin(t0)) * rad
			var q1 := ctr + (u * cos(t1) + v * sin(t1)) * rad
			st.set_uv(Vector2(0.5, 0.5)); st.add_vertex(ctr)
			if flip:
				st.set_uv(Vector2(0.5 + 0.5 * cos(t1), 0.5 + 0.5 * sin(t1))); st.add_vertex(q1)
				st.set_uv(Vector2(0.5 + 0.5 * cos(t0), 0.5 + 0.5 * sin(t0))); st.add_vertex(q0)
			else:
				st.set_uv(Vector2(0.5 + 0.5 * cos(t0), 0.5 + 0.5 * sin(t0))); st.add_vertex(q0)
				st.set_uv(Vector2(0.5 + 0.5 * cos(t1), 0.5 + 0.5 * sin(t1))); st.add_vertex(q1)
