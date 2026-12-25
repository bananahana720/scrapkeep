extends Node3D

# Wind-driven signal rig bolted to the frame of an Islands Warden rope wheel arch.
# Origin sits at wheel.mouth under Basis.looking_at(way) (+Z faces the approaching bowl, -Z follows the cable).
# Everything starts above the ball's reach on the arch frame, clear of the 7 m ring and the rotating hemp hoops.
# Public API: run(on: bool), ball_away(metres: float).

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

# High-contrast neutral signal tones: raw linen + deep tarred charcoal, weathered ash, forged iron.
# No red, no amber, no teal, no glow.
const COL_LINEN := Color(0.96, 0.93, 0.85)
const COL_TAR := Color(0.11, 0.11, 0.10)
const COL_IRON := Color(0.17, 0.18, 0.19)
const COL_ASH := Color(0.76, 0.70, 0.59)
const COL_HEMP := Color(0.30, 0.26, 0.20)

# Frame anchor plane: behind the rotating hemp hoops (which sit at z = +1.1, +3.3 m).
const MAST_Z := -0.2

# Variant (a): single canted derrick mast off the arch's right flank (cable-exit side, |x| >= 6.4 m).
const A_LOW_X := 7.8
const A_LOW_Y := 2.8
const A_HIGH_X := 6.4
const A_HIGH_Y := 5.5
const A_MAST_X := 25.0
const A_MAST_Y := 10.6
const A_MAST_H := 18.0
const A_ROTOR_Y := 14.2
const A_ROTOR_R := 7.6
const A_YARD_Y := 5.2
const A_YARD_W := 8.2

# Variant (b): twin shorter gatepost masts bracketed symmetrically off both arch flanks (|x| >= 6.4 m).
const B_LOW_X := 7.8
const B_LOW_Y := 2.8
const B_HIGH_X := 6.4
const B_HIGH_Y := 5.5
const B_MAST_X := 16.8
const B_MAST_Y := 8.8
const B_MAST_H := 13.0
const B_ROTOR_Y := 10.4
const B_ROTOR_R := 5.4
const B_YARD_Y := 4.3
const B_YARD_W := 5.6

const BLADE_COUNT := 4
const SPIN_RAD_S := 3.0
const CALM_SPIN_RAD_S := 0.75
const BALL_BOOST_M := 40.0
const BALL_BOOST_MAX := 1.5
const COAST_DECEL := 3.2
const SPIN_ACCEL := 4.5
const DEPLOY_SPEED := 0.72
const STOW_PITCH_RAD := -1.68
const SWAY_SPEED := 2.4

var _variant := "a"
var _mats := {}
var _meshes := {}

var _on := true
var _deploy := 1.0
var _spin_speed := SPIN_RAD_S
var _spin_phase := 0.0
var _ball_m := INF
var _sway_t := 0.0
var _units: Array[Dictionary] = []


func run(on: bool) -> void:
	if on == _on and is_inside_tree():
		return
	_on = on
	if not is_inside_tree():
		_deploy = 1.0 if on else 0.0
		_spin_speed = _target_spin() if on else 0.0
		if not _units.is_empty():
			_apply_pose()


func ball_away(metres: float) -> void:
	_ball_m = maxf(0.0, metres)


func _ready() -> void:
	if not _units.is_empty():
		return
	_ensure_assets()
	if _variant == "b":
		_build_gatepost(-1.0)
		_build_gatepost(1.0)
	else:
		_build_side_derrick()
	_deploy = 1.0 if _on else 0.0
	_spin_speed = _target_spin() if _on else 0.0
	_spin_phase = fposmod(absf(global_position.x * 0.13 + global_position.z * 0.07), TAU)
	_sway_t = _spin_phase * 1.7
	_apply_pose()


func _process(delta: float) -> void:
	if _units.is_empty():
		return
	var target_spin := _target_spin() if _on else 0.0
	var rate := SPIN_ACCEL if _on else COAST_DECEL
	if not is_equal_approx(_spin_speed, target_spin):
		_spin_speed = move_toward(_spin_speed, target_spin, delta * rate)
	# At run(false), let the last turn run down before the boom folds.
	var target_deploy := 1.0 if _on else 0.0
	var folding_allowed := _on or _spin_speed <= 0.45
	var changed := false
	if folding_allowed and not is_equal_approx(_deploy, target_deploy):
		_deploy = move_toward(_deploy, target_deploy, delta * DEPLOY_SPEED)
		changed = true
	if _deploy <= 0.0001 and _spin_speed <= 0.0001 and not changed:
		return
	_spin_phase = fposmod(_spin_phase + _spin_speed * delta, TAU)
	var calm := MotionPrefs.reduced_motion
	_sway_t = fposmod(_sway_t + (0.7 if calm else SWAY_SPEED) * delta, TAU * 8.0)
	_apply_pose()


func _target_spin() -> float:
	var base := CALM_SPIN_RAD_S if MotionPrefs.reduced_motion else SPIN_RAD_S
	if is_inf(_ball_m) or _ball_m >= BALL_BOOST_M:
		return base
	var close := 1.0 - smoothstep(0.0, BALL_BOOST_M, _ball_m)
	return base * lerpf(1.0, BALL_BOOST_MAX, close)


func _apply_pose() -> void:
	var eased := smoothstep(0.0, 1.0, _deploy)
	var calm := MotionPrefs.reduced_motion
	for u: Dictionary in _units:
		var boom: Node3D = u["boom"]
		var rotor: Node3D = u["rotor"]
		var sail_ring: Node3D = u["sail_ring"]
		var banner: Node3D = u["banner"]
		var spin_dir: float = u["spin_dir"]
		boom.rotation.x = lerpf(STOW_PITCH_RAD, 0.0, eased)
		rotor.rotation.z = _spin_phase * spin_dir
		var furl := lerpf(0.16, 1.0, eased)
		for i in sail_ring.get_child_count():
			var sail := sail_ring.get_child(i) as Node3D
			sail.scale = Vector3(1.0, furl, 1.0)
		var drop_y := lerpf(0.18, 1.0, eased)
		var sway := (0.015 if calm else 0.095) * eased
		banner.scale = Vector3(1.0, drop_y, 1.0)
		banner.rotation.x = sin(_sway_t + spin_dir) * sway + 0.05 * eased


# Variant (a): single sturdy flank-mounted outrigger bracket + tall mast on the right side of the wheel arch.
func _build_side_derrick() -> void:
	var pivot := Vector3(A_MAST_X, A_MAST_Y, MAST_Z)
	_add_bracket("SideBracket", Vector3(A_LOW_X, A_LOW_Y, MAST_Z), Vector3(A_HIGH_X, A_HIGH_Y, MAST_Z), pivot, 1.0)
	_add_unit("SideMast", pivot, A_MAST_H, A_ROTOR_Y, A_ROTOR_R, A_YARD_Y, A_YARD_W, 1.0, true)


# Variant (b): twin shorter gatepost masts bracketed symmetrically off the wheel's free flanks.
func _build_gatepost(side: float) -> void:
	var tag := "Right" if side > 0.0 else "Left"
	var pivot := Vector3(side * B_MAST_X, B_MAST_Y, MAST_Z)
	_add_bracket(tag + "Bracket", Vector3(side * B_LOW_X, B_LOW_Y, MAST_Z), Vector3(side * B_HIGH_X, B_HIGH_Y, MAST_Z), pivot, side)
	_add_unit(tag + "Mast", pivot, B_MAST_H, B_ROTOR_Y, B_ROTOR_R, B_YARD_Y, B_YARD_W, side, false)


func _add_bracket(node_name: String, shoulder: Vector3, crown: Vector3, pivot: Vector3, side: float) -> void:
	var st_iron := SurfaceTool.new()
	st_iron.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_ash := SurfaceTool.new()
	st_ash.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_rope := SurfaceTool.new()
	st_rope.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Heavy clamped iron collar gripping the arch shoulder + upper tie lug (above ball reach).
	_add_box(st_iron, shoulder, Vector3(1.35, 1.35, 1.72))
	_add_box(st_iron, crown, Vector3(1.05, 0.95, 1.55))
	# Pivot yoke ears + axle pin at the outer mast base.
	_add_box(st_iron, pivot + Vector3(-0.62, 0.05, 0.0), Vector3(0.28, 1.05, 1.15))
	_add_box(st_iron, pivot + Vector3(0.62, 0.05, 0.0), Vector3(0.28, 1.05, 1.15))
	_add_cyl(st_iron, pivot + Vector3(-0.98, 0.05, 0.0), pivot + Vector3(0.98, 0.05, 0.0), 0.20, 0.20, 8)

	# Twin triangulated ash outrigger beams from shoulder & crown out to the pivot block.
	var low_out := pivot + Vector3(-side * 0.45, -0.35, 0.0)
	var high_out := pivot + Vector3(-side * 0.45, 0.35, 0.0)
	_add_cyl(st_ash, shoulder + Vector3(0.0, -0.35, -0.38), low_out + Vector3(0.0, 0.0, -0.38), 0.26, 0.22, 8)
	_add_cyl(st_ash, shoulder + Vector3(0.0, -0.35, 0.38), low_out + Vector3(0.0, 0.0, 0.38), 0.26, 0.22, 8)
	_add_cyl(st_ash, crown + Vector3(0.0, 0.12, 0.0), high_out, 0.22, 0.19, 8)
	# Diagonal truss web struts connecting the upper and lower outrigger beams.
	var segs := 3 if absf(pivot.x) > 20.0 else 2
	for k in segs:
		var t0 := float(k) / float(segs)
		var t1 := float(k + 1) / float(segs)
		var pa := (shoulder + Vector3(0.0, -0.35, 0.0)).lerp(low_out, t0)
		var pb := crown.lerp(high_out, t0)
		var pc := (shoulder + Vector3(0.0, -0.35, 0.0)).lerp(low_out, t1)
		_add_cyl(st_ash, pa, pb, 0.11, 0.11, 6)
		_add_cyl(st_ash, pb, pc, 0.10, 0.10, 6)
		# Iron gusset bands at truss joints.
		_add_box(st_iron, pb, Vector3(0.38, 0.38, 0.72))

	# Taut hemp tension backstays along the upper chord.
	_add_cyl(st_rope, crown + Vector3(0.0, 0.36, -0.25), high_out + Vector3(0.0, 0.26, -0.25), 0.08, 0.08, 6)
	_add_cyl(st_rope, crown + Vector3(0.0, 0.36, 0.25), high_out + Vector3(0.0, 0.26, 0.25), 0.08, 0.08, 6)

	var holder := Node3D.new()
	holder.name = node_name
	add_child(holder)
	_add_mesh(holder, "Iron", st_iron.commit(), _mats["iron"])
	_add_mesh(holder, "Ash", st_ash.commit(), _mats["ash"])
	_add_mesh(holder, "Rope", st_rope.commit(), _mats["rope"])


func _add_unit(
	node_name: String,
	pivot: Vector3,
	mast_h: float,
	rotor_y: float,
	rotor_r: float,
	yard_y: float,
	yard_w: float,
	spin_dir: float,
	big: bool,
) -> void:
	var boom := Node3D.new()
	boom.name = node_name + "Boom"
	boom.position = pivot
	add_child(boom)

	var st_ash := SurfaceTool.new()
	st_ash.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_iron := SurfaceTool.new()
	st_iron.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_rope := SurfaceTool.new()
	st_rope.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r_bot := 0.42 if big else 0.34
	var r_top := 0.20 if big else 0.17
	_add_cyl(st_ash, Vector3(0.0, -0.3, 0.0), Vector3(0.0, mast_h, 0.0), r_bot, r_top, 10)
	_add_cyl(st_ash, Vector3(-yard_w * 0.5, yard_y, 0.14), Vector3(yard_w * 0.5, yard_y, 0.14), 0.19, 0.19, 8)
	for sx: float in [-1.0, 1.0]:
		_add_cyl(st_ash, Vector3(sx * 0.34, yard_y - 2.3, 0.04), Vector3(sx * yard_w * 0.32, yard_y - 0.1, 0.14), 0.11, 0.09, 6)
		_add_cyl(st_rope, Vector3(sx * yard_w * 0.46, yard_y + 0.06, 0.14), Vector3(0.0, yard_y + 2.8, 0.0), 0.06, 0.06, 6)
	_add_cyl(st_iron, Vector3(0.0, -0.35, 0.0), Vector3(0.0, 1.0, 0.0), r_bot + 0.10, r_bot + 0.06, 10)
	for h_frac: float in [0.22, 0.48, 0.72, 0.90]:
		var hh := mast_h * h_frac
		var hr := lerpf(r_bot, r_top, h_frac) + 0.055
		_add_cyl(st_iron, Vector3(0.0, hh - 0.18, 0.0), Vector3(0.0, hh + 0.18, 0.0), hr, hr, 10)
	_add_box(st_iron, Vector3(0.0, rotor_y, 0.30), Vector3(1.05, 1.12, 1.05))
	_add_cyl(st_iron, Vector3(0.0, rotor_y, 0.0), Vector3(0.0, rotor_y, 1.32), 0.32, 0.28, 10)
	_add_box(st_iron, Vector3(0.0, yard_y, 0.06), Vector3(0.76, 0.56, 0.66))
	_add_cyl(st_iron, Vector3(0.0, mast_h - 0.12, 0.0), Vector3(0.0, mast_h + 0.92, 0.0), r_top + 0.05, 0.05, 8)
	_add_mesh(boom, "MastAsh", st_ash.commit(), _mats["ash"])
	_add_mesh(boom, "MastIron", st_iron.commit(), _mats["iron"])
	_add_mesh(boom, "MastRope", st_rope.commit(), _mats["rope"])

	var banner := Node3D.new()
	banner.name = node_name + "Banner"
	banner.position = Vector3(0.0, yard_y - 0.26, 0.16)
	boom.add_child(banner)
	var bh := 5.6 if big else 4.2
	_add_mesh(banner, "BannerCloth", _make_banner_mesh(yard_w * 0.88, bh), _mats["cloth"])

	var rotor := Node3D.new()
	rotor.name = node_name + "Rotor"
	rotor.position = Vector3(0.0, rotor_y, 0.82)
	boom.add_child(rotor)
	_add_mesh(rotor, "RotorAsh", _make_rotor_ash_mesh(rotor_r), _mats["ash"])
	_add_mesh(rotor, "RotorIron", _make_rotor_iron_mesh(rotor_r), _mats["iron"])
	_add_mesh(rotor, "RotorRope", _make_rotor_rope_mesh(rotor_r), _mats["rope"])

	var sail_ring := Node3D.new()
	sail_ring.name = node_name + "Sails"
	rotor.add_child(sail_ring)
	var light_mesh := _make_blade_mesh(rotor_r, false)
	var dark_mesh := _make_blade_mesh(rotor_r, true)
	for i in BLADE_COUNT:
		var blade := _add_mesh(sail_ring, "Sail%d" % (i + 1), dark_mesh if i == 0 else light_mesh, _mats["cloth"])
		blade.rotation.z = TAU * float(i) / float(BLADE_COUNT)

	_units.append({
		"boom": boom,
		"rotor": rotor,
		"sail_ring": sail_ring,
		"banner": banner,
		"spin_dir": spin_dir,
	})


func _add_mesh(parent: Node3D, node_name: String, mesh: ArrayMesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _ensure_assets() -> void:
	if not _mats.is_empty():
		return
	_mats["cloth"] = _make_cloth_mat()
	_mats["ash"] = _make_pbr_mat(TEX_ASH_ALB, TEX_ASH_NRM, TEX_ASH_RGH, COL_ASH, 0.90, 0.0, 0.65)
	_mats["rope"] = _make_pbr_mat(TEX_ROPE_ALB, TEX_ROPE_NRM, TEX_ROPE_RGH, COL_HEMP, 0.96, 0.0, 0.85)
	_mats["iron"] = _make_pbr_mat("", TEX_IRON_NRM, TEX_IRON_RGH, COL_IRON, 0.56, 0.72, 0.45)


static func _make_cloth_mat() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color.WHITE
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = load(TEX_SAIL_ALB) as Texture2D
	mat.normal_enabled = true
	mat.normal_texture = load(TEX_SAIL_NRM) as Texture2D
	mat.normal_scale = 0.40
	mat.roughness = 0.95
	mat.roughness_texture = load(TEX_SAIL_RGH) as Texture2D
	mat.metallic = 0.0
	mat.metallic_specular = 0.08
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.emission_enabled = false
	mat.uv1_scale = Vector3(1.5, 1.5, 1.0)
	return mat


static func _make_pbr_mat(alb: String, nrm: String, rgh: String, tint: Color, rough: float, metal: float, nrm_depth: float) -> StandardMaterial3D:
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
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE * 0.45
	return mat


# Swallowtail signal banner with bold dark/light horizontal stripes (no red, amber, or teal).
static func _make_banner_mesh(width: float, total_h: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_w := width * 0.5
	var cols := 8
	var rows := 8
	var verts: Array[Vector3] = []
	var uvs: Array[Vector2] = []
	for j in rows + 1:
		var v := float(j) / float(rows)
		for i in cols + 1:
			var u := float(i) / float(cols)
			var x := lerpf(-half_w, half_w, u)
			var notch := total_h * 0.20 * (1.0 - absf(u * 2.0 - 1.0)) * smoothstep(0.68, 1.0, v)
			var y := -(v * total_h - notch)
			var belly := 0.48 * sin(PI * v) * (1.0 - pow(absf(u * 2.0 - 1.0), 2.5))
			verts.append(Vector3(x, y, belly))
			uvs.append(Vector2(u, v))
	for j in rows:
		var stripe := (j / 2) % 2
		var cell_col := COL_TAR if stripe == 0 else COL_LINEN
		for i in cols:
			var a := j * (cols + 1) + i
			var b := a + 1
			var c := a + cols + 1
			var d := c + 1
			_add_colored_quad(st, verts[a], verts[b], verts[d], verts[c], uvs[a], uvs[b], uvs[d], uvs[c], cell_col)
	return st.commit()


static func _make_rotor_ash_mesh(rotor_r: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w_scale := rotor_r / A_ROTOR_R
	for i in BLADE_COUNT:
		var a := TAU * float(i) / float(BLADE_COUNT)
		var dir := Vector3(cos(a), sin(a), 0.0)
		_add_cyl(st, dir * 0.65, dir * rotor_r, 0.23, 0.13, 8)
		var side := Vector3(-sin(a), cos(a), 0.0)
		for f: float in [0.36, 0.68, 0.94]:
			var p := dir * (rotor_r * f)
			var w := lerpf(2.2, 4.4, f) * w_scale
			_add_cyl(st, p - side * 0.18, p + side * w, 0.09, 0.07, 6)
	return st.commit()


static func _make_rotor_iron_mesh(rotor_r: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_cyl(st, Vector3(0.0, 0.0, -0.34), Vector3(0.0, 0.0, 0.56), 0.96, 0.90, 12)
	_add_cyl(st, Vector3(0.0, 0.0, 0.56), Vector3(0.0, 0.0, 0.96), 0.45, 0.24, 10)
	for i in BLADE_COUNT:
		var a := TAU * float(i) / float(BLADE_COUNT)
		var dir := Vector3(cos(a), sin(a), 0.0)
		_add_cyl(st, dir * 0.80, dir * 1.50, 0.29, 0.26, 8)
		_add_cyl(st, dir * (rotor_r - 0.50), dir * (rotor_r + 0.16), 0.17, 0.15, 8)
	return st.commit()


static func _make_rotor_rope_mesh(rotor_r: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring_r: float in [rotor_r * 0.52, rotor_r * 0.90]:
		var thick := 0.09 if ring_r > rotor_r * 0.7 else 0.07
		for i in BLADE_COUNT:
			var a0 := TAU * float(i) / float(BLADE_COUNT)
			var a1 := TAU * float(i + 1) / float(BLADE_COUNT)
			var p0 := Vector3(cos(a0) * ring_r, sin(a0) * ring_r, 0.0)
			var p1 := Vector3(cos(a1) * ring_r, sin(a1) * ring_r, 0.0)
			_add_cyl(st, p0, p1, thick, thick, 6)
	return st.commit()


# Wider sail (1.5x previous width, same radius) with bold dark/light signal stripes.
# One of the four sails is tarred dark with a single narrow pale stripe so rotation pops at 120 m.
static func _make_blade_mesh(rotor_r: float, dark_blade: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r0 := 1.45
	var r1 := rotor_r - 0.22
	var w_scale := rotor_r / A_ROTOR_R
	var segs_r := 8
	var segs_w := 6
	var verts: Array[Vector3] = []
	var uvs: Array[Vector2] = []
	for j in segs_r + 1:
		var u := float(j) / float(segs_r)
		var r := lerpf(r0, r1, u)
		var width := lerpf(2.20, 4.55, u) * w_scale
		for i in segs_w + 1:
			var v := float(i) / float(segs_w)
			var y := v * width
			var z := -v * lerpf(0.28, 0.85, u) + sin(PI * v) * 0.36 * sin(PI * (0.15 + u * 0.75))
			verts.append(Vector3(r, y, z))
			uvs.append(Vector2(u, v))
	for j in segs_r:
		var cell_col := COL_LINEN
		if dark_blade:
			cell_col = COL_LINEN if j == 4 else COL_TAR
		else:
			cell_col = COL_TAR if ((j / 2) % 2 == 0) else COL_LINEN
		for i in segs_w:
			var a := j * (segs_w + 1) + i
			var b := a + 1
			var c := a + segs_w + 1
			var d := c + 1
			_add_colored_quad(st, verts[a], verts[c], verts[d], verts[b], uvs[a], uvs[c], uvs[d], uvs[b], cell_col)
	return st.commit()


static func _add_colored_quad(
	st: SurfaceTool,
	a: Vector3, b: Vector3, c: Vector3, d: Vector3,
	ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2,
	col: Color,
) -> void:
	var n := (c - a).cross(b - a).normalized()
	if n.length_squared() < 0.01:
		n = Vector3.BACK
	st.set_normal(n)
	st.set_color(col)
	st.set_uv(ua); st.add_vertex(a)
	st.set_uv(ub); st.add_vertex(b)
	st.set_uv(uc); st.add_vertex(c)
	st.set_uv(ua); st.add_vertex(a)
	st.set_uv(uc); st.add_vertex(c)
	st.set_uv(ud); st.add_vertex(d)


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
