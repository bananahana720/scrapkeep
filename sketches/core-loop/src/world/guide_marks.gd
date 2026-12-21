extends Node3D

# Diegetic wayfinding marks for launchers and zip cables:
# - flight(): soft directional motes flowing along the real RideRail arc (faded out before the lens)
# - mouth_ring(): ground-conformed scuffed ring / mist lip around a launcher mouth
# - landing(): terrain-conformed painted/dusted target ring with a slow inward pulse
# - cable(): weathered steel hooded work lamps clipped along the cable + arrival bell bumper
# Pick per-world look from WORLD_LOOKS (zero map-name switches).

const MoteShader := preload("res://src/world/guide_mote.gdshader")
const LandingShader := preload("res://src/world/guide_landing.gdshader")
const LampShader := preload("res://src/world/guide_lamp.gdshader")
const BumperShader := preload("res://src/world/guide_bumper.gdshader")
const DebrisShader := preload("res://src/world/guide_debris.gdshader")
const ShackleShader := preload("res://src/world/guide_shackle.gdshader")
const MouthRingShader := preload("res://src/world/guide_mouth_ring.gdshader")

# Per-world existing PBR texture prefixes (no upward presentation-layer imports).
const WORLD_PBR := {
	1: {"prefix": "res://assets/textures/pbr/nb3_w1_sluice_iron", "tile": 3.4, "normal": 0.90, "rough": 0.72, "metal": 0.42},
	2: {"prefix": "res://assets/textures/pbr/nb3_w2_quarry_iron", "tile": 2.4, "normal": 0.92, "rough": 0.78, "metal": 0.44},
	3: {"prefix": "res://assets/textures/pbr/nb3_w3_aerial_deck", "tile": 3.2, "normal": 0.88, "rough": 0.68, "metal": 0.38},
}
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Palette := preload("res://src/core/palette.gd")

const FINISH_WORLD := {
	"sluice": 1,
	"bore": 2,
	"wind": 3,
}

# Data table for per-world look: dust/steam (Spillway), mineral grit + embers (The Dig), cloud shreds (Highdraft).
const WORLD_LOOKS := {
	1: {
		"name": "spillway",
		"sky_ref": Color("a6bdd4"),
		"mote_tint": Color("ead2a8"),
		"mote_accent": Color("f7faf8"),
		"mote_alpha": 0.64,
		"mote_feather": 0.84,
		"mote_width": 1.35,
		"mote_len": 6.4,
		"mote_count": 30,
		"mote_accent_every": 3,
		"mote_ember": 0.0,
		"mote_speed": 0.88,
		"debris_kind": "leaf",
		"debris_colors": [Color("6b2612"), Color("4a2b12"), Color("a15d10")],
		"debris_accent": Color("b86e16"),
		"debris_spark_every": 0,
		"debris_size": Vector3(1.15, 1.15, 1.65),
		"debris_count": 68,
		"debris_flutter": 0.10,
		"debris_speed": 0.82,
		"chalk": Color("f3ead2"),
		"scuff": Color("2a221c"),
		"lamp_bulb": Color("f2bc64"),
		"lamp_steel": Color("33322e"),
	},
	2: {
		"name": "dig",
		"sky_ref": Color("858783"),
		"mote_tint": Color("dce7ea"),
		"mote_accent": Color("f59842"),
		"mote_alpha": 0.66,
		"mote_feather": 0.78,
		"mote_width": 1.25,
		"mote_len": 5.8,
		"mote_count": 32,
		"mote_accent_every": 5,
		"mote_ember": 1.0,
		"mote_speed": 0.98,
		"debris_kind": "chip",
		"debris_colors": [Color("181b20"), Color("2a3038"), Color("121519")],
		"debris_accent": Color("ff9e2c"),
		"debris_spark_every": 3,
		"debris_size": Vector3(0.88, 0.88, 0.88),
		"debris_count": 72,
		"debris_flutter": 0.0,
		"debris_speed": 0.94,
		"chalk": Color("e8edf0"),
		"scuff": Color("16191c"),
		"lamp_bulb": Color("f4a64a"),
		"lamp_steel": Color("26292b"),
	},
	3: {
		"name": "highdraft",
		"sky_ref": Color("eef2f6"),
		"mote_tint": Color("f8fafb"),
		"mote_accent": Color("54738c"),
		"mote_alpha": 0.56,
		"mote_feather": 0.86,
		"mote_width": 1.50,
		"mote_len": 6.8,
		"mote_count": 28,
		"mote_accent_every": 3,
		"mote_ember": 0.0,
		"mote_speed": 1.04,
		"debris_kind": "pennant",
		"debris_colors": [Color("b81d18"), Color("c47112"), Color("941512")],
		"debris_accent": Color("d4841a"),
		"debris_spark_every": 0,
		"debris_size": Vector3(0.76, 0.76, 2.15),
		"debris_count": 70,
		"debris_flutter": 0.28,
		"debris_speed": 0.98,
		"chalk": Color("2c343b"),
		"scuff": Color("eef3f7"),
		"lamp_bulb": Color("ffd27d"),
		"lamp_steel": Color("2d3439"),
	},
}

const LAMP_SPACING_M := 8.5
const LAMP_MAX_COUNT := 26
const LANDING_SEGS := 36
const LANDING_RINGS := 5
const LANDING_LIFT_M := 0.08
const MOUTH_RING_LIFT_M := 0.07
const PLATFORM_SNAP_M := 2.5
const NEAR_FADE_END_M := 9.0
const NEAR_FADE_START_M := 16.0
const FAR_FADE_START_M := 148.0
const FAR_FADE_END_M := 104.0
const DEBRIS_FAR_FADE_START_M := 190.0
const DEBRIS_FAR_FADE_END_M := 136.0
const VIEW_END_M := 220.0
const MIN_SKY_CONTRAST := 0.25

var ground: Callable = Callable()
var world_id := 1
var clock := 0.0

var _mote_streams: Array[Dictionary] = []
var _debris_streams: Array[Dictionary] = []
var _landing_mats: Array[ShaderMaterial] = []
var _lamp_mats: Array[ShaderMaterial] = []
var _mote_mesh: ArrayMesh
var _debris_meshes: Dictionary = {}
var _lamp_mesh: ArrayMesh
var _bumper_mesh: ArrayMesh
var _bumper_mat: ShaderMaterial


static func luma(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b


static func color_contrast(fg: Color, bg: Color) -> float:
	return absf(luma(fg) - luma(bg))


static func debris_sky_contrast(for_world: int) -> float:
	var look: Dictionary = WORLD_LOOKS.get(clampi(for_world, 1, 3), WORLD_LOOKS[1])
	var sky: Color = look["sky_ref"]
	var best := 0.0
	for c: Color in look["debris_colors"]:
		best = maxf(best, color_contrast(c, sky))
	return best


static func world_for_spec(spec: Dictionary, fallback_world := 1) -> int:
	var finish := String(spec.get("finish", ""))
	if FINISH_WORLD.has(finish):
		return int(FINISH_WORLD[finish])
	return clampi(fallback_world, 1, 3)


func setup(ground_ref: Callable, initial_world := 1) -> void:
	name = "GuideMarks"
	ground = ground_ref
	world_id = clampi(initial_world, 1, 3)
	_mote_streams.clear()
	_debris_streams.clear()
	_landing_mats.clear()
	_lamp_mats.clear()
	clock = 0.0
	_mote_mesh = _make_mote_ribbon_mesh(1.0, 1.0)
	_debris_meshes = {
		"leaf": _make_leaf_flake_mesh(),
		"chip": _make_stone_chip_mesh(),
		"pennant": _make_pennant_strip_mesh(),
	}
	_lamp_mesh = _make_work_lamp_mesh()
	_bumper_mesh = _make_arrival_bumper_mesh()
	_bumper_mat = _make_bumper_material()


func _look(for_world: int) -> Dictionary:
	return WORLD_LOOKS.get(clampi(for_world, 1, 3), WORLD_LOOKS[1])


func flight(id: String, mouth: Vector3, ride, target: Vector3, radius: float, spec := {}) -> Node3D:
	var w_id := world_for_spec(spec, world_id)
	var look := _look(w_id)
	var holder := Node3D.new()
	holder.name = id + "_ArcGuide"
	var total_t := maxf(0.2, float(ride.flight))
	var count := int(look["mote_count"])
	var accent_every := int(look["mote_accent_every"])
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _mote_mesh
	mm.instance_count = count
	var mat := ShaderMaterial.new()
	mat.shader = MoteShader
	mat.set_shader_parameter("tint", look["mote_tint"])
	mat.set_shader_parameter("accent", look["mote_accent"])
	mat.set_shader_parameter("alpha", float(look["mote_alpha"]))
	mat.set_shader_parameter("feather", float(look["mote_feather"]))
	mat.set_shader_parameter("ember_accent", float(look.get("mote_ember", 0.0)))
	mat.set_shader_parameter("near_fade_start", NEAR_FADE_START_M)
	mat.set_shader_parameter("near_fade_end", NEAR_FADE_END_M)
	mat.set_shader_parameter("far_fade_start", FAR_FADE_START_M)
	mat.set_shader_parameter("far_fade_end", FAR_FADE_END_M)
	mat.set_shader_parameter("view_fade", 1.0)
	var offsets := PackedFloat32Array()
	var accents := PackedFloat32Array()
	offsets.resize(count)
	accents.resize(count)
	for i in count:
		offsets[i] = float(i) / float(count)
		accents[i] = 1.0 if (accent_every > 0 and i % accent_every == 0) else 0.0
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "FlightMoteStream"
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.extra_cull_margin = 16.0
	_range_part(mmi, VIEW_END_M)
	holder.add_child(mmi)
	var stream := {
		"id": id,
		"ride": ride,
		"flight_t": total_t,
		"mmi": mmi,
		"mm": mm,
		"mat": mat,
		"offsets": offsets,
		"accents": accents,
		"width": float(look["mote_width"]),
		"length": float(look["mote_len"]),
		"rate": float(look["mote_speed"]) / total_t,
		"mouth": mouth,
		"mid": ride.point_at(total_t * 0.5),
		"target": target,
		"phase": fmod(mouth.x * 0.04 + mouth.z * 0.03, 1.0),
		"last_u0": 0.0,
		"positions": PackedVector3Array(),
	}
	_pose_stream(stream, 0.0)
	_mote_streams.append(stream)
	# One solid world-lit wind-carried debris MultiMesh per launcher for 60 m readability in color & greyscale.
	var d_count := int(look["debris_count"])
	var d_spark_every := int(look["debris_spark_every"])
	var d_colors: Array = look["debris_colors"]
	var d_accent: Color = look["debris_accent"]
	var d_mm := MultiMesh.new()
	d_mm.transform_format = MultiMesh.TRANSFORM_3D
	d_mm.use_colors = true
	d_mm.use_custom_data = true
	d_mm.mesh = _debris_meshes.get(String(look["debris_kind"]), _debris_meshes["leaf"])
	d_mm.instance_count = d_count
	var d_mat := ShaderMaterial.new()
	d_mat.shader = DebrisShader
	d_mat.set_shader_parameter("arc_origin", ride.origin)
	d_mat.set_shader_parameter("arc_velocity", ride.velocity)
	d_mat.set_shader_parameter("arc_gravity", float(ride.gravity))
	d_mat.set_shader_parameter("arc_flight_t", total_t)
	d_mat.set_shader_parameter("arc_rate", float(look["debris_speed"]) / total_t)
	d_mat.set_shader_parameter("arc_phase", fmod(mouth.x * 0.04 + mouth.z * 0.03, 1.0))
	d_mat.set_shader_parameter("arc_time", 0.0)
	d_mat.set_shader_parameter("debris_size", look["debris_size"] as Vector3)
	d_mat.set_shader_parameter("flutter_amp", float(look["debris_flutter"]))
	d_mat.set_shader_parameter("near_fade_start", NEAR_FADE_START_M)
	d_mat.set_shader_parameter("near_fade_end", NEAR_FADE_END_M)
	d_mat.set_shader_parameter("far_fade_start", DEBRIS_FAR_FADE_START_M)
	d_mat.set_shader_parameter("far_fade_end", DEBRIS_FAR_FADE_END_M)
	d_mat.set_shader_parameter("view_fade", 1.0)
	d_mat.set_shader_parameter("spark_emit", FlashGuard.info(2.8) if FlashGuard.on else 2.8)
	var arc_min := Vector3(minf(mouth.x, target.x), minf(mouth.y, target.y), minf(mouth.z, target.z))
	var arc_max := Vector3(maxf(mouth.x, target.x), maxf(mouth.y, target.y), maxf(mouth.z, target.z))
	var apex_pt: Vector3 = ride.point_at(total_t * 0.5)
	arc_min = Vector3(minf(arc_min.x, apex_pt.x), minf(arc_min.y, apex_pt.y), minf(arc_min.z, apex_pt.z)) - Vector3.ONE * 12.0
	arc_max = Vector3(maxf(arc_max.x, apex_pt.x), maxf(arc_max.y, apex_pt.y), maxf(arc_max.z, apex_pt.z)) + Vector3.ONE * 12.0
	d_mm.custom_aabb = AABB(arc_min, arc_max - arc_min)
	for i in d_count:
		var offset := float(i) / float(d_count)
		var seed := fposmod(float(i) * 0.6180339 + mouth.x * 0.013, 1.0)
		var is_spark := d_spark_every > 0 and i % d_spark_every == 0
		# Static identity transform; vertex shader computes exact parabola pose from INSTANCE_CUSTOM + arc_time.
		d_mm.set_instance_transform(i, Transform3D.IDENTITY)
		d_mm.set_instance_color(i, d_accent if is_spark else (d_colors[i % d_colors.size()] as Color))
		d_mm.set_instance_custom_data(i, Color(offset, seed, 1.0 if is_spark else 0.0, 1.0))
	var d_mmi := MultiMeshInstance3D.new()
	d_mmi.name = "FlightDebrisStream"
	d_mmi.multimesh = d_mm
	d_mmi.material_override = d_mat
	d_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	d_mmi.extra_cull_margin = 20.0
	_range_part(d_mmi, VIEW_END_M)
	holder.add_child(d_mmi)
	var d_stream := {
		"id": id,
		"mmi": d_mmi,
		"mat": d_mat,
		"mouth": mouth,
		"mid": apex_pt,
	}
	_debris_streams.append(d_stream)
	# Conformed landing mark at the real arc target.
	var land_node := landing(id, target, maxf(3.2, radius * 1.1), w_id)
	holder.add_child(land_node)
	# Conformed mouth ring (replaces floating flat _RimHalo).
	var mouth_node := _mouth_ring(id, mouth, maxf(radius * 1.12, 3.0), w_id)
	holder.add_child(mouth_node)
	add_child(holder)
	return holder


func _mouth_ring(id: String, mouth: Vector3, radius: float, w_id: int) -> MeshInstance3D:
	var look := _look(w_id)
	var node := MeshInstance3D.new()
	node.name = id + "_MouthMark"
	node.mesh = _conformed_disc_mesh(Vector2(mouth.x, mouth.z), radius, MOUTH_RING_LIFT_M, mouth.y)
	var mat := ShaderMaterial.new()
	mat.shader = LandingShader
	mat.set_shader_parameter("chalk_color", look["chalk"])
	mat.set_shader_parameter("scuff_color", look["scuff"])
	mat.set_shader_parameter("opacity", 0.52)
	mat.set_shader_parameter("pulse_amp", 0.45 if FlashGuard.on else 0.75)
	mat.set_shader_parameter("pulse_phase", 0.0)
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_range_part(node, VIEW_END_M)
	_landing_mats.append(mat)
	return node


func landing(id: String, target: Vector3, radius := 3.8, for_world := -1) -> MeshInstance3D:
	var w_id := world_id if for_world < 0 else clampi(for_world, 1, 3)
	var look := _look(w_id)
	var node := MeshInstance3D.new()
	node.name = "LandingMark_" + id
	node.mesh = _conformed_disc_mesh(Vector2(target.x, target.z), radius, LANDING_LIFT_M, target.y)
	var mat := ShaderMaterial.new()
	mat.shader = LandingShader
	mat.set_shader_parameter("chalk_color", look["chalk"])
	mat.set_shader_parameter("scuff_color", look["scuff"])
	mat.set_shader_parameter("opacity", 0.88)
	mat.set_shader_parameter("pulse_amp", 0.55 if FlashGuard.on else 1.0)
	mat.set_shader_parameter("pulse_phase", 0.0)
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_range_part(node, VIEW_END_M)
	_landing_mats.append(mat)
	return node


func cable(id: String, from: Vector3, to: Vector3, spec := {}) -> Node3D:
	var span := from.distance_to(to)
	if span < LAMP_SPACING_M:
		return null
	var w_id := world_for_spec(spec, world_id)
	var look := _look(w_id)
	var holder := Node3D.new()
	holder.name = id + "_CableRunway"
	var dir := (to - from).normalized()
	var up := Vector3.UP if absf(dir.y) < 0.96 else Vector3.RIGHT
	var basis := Basis.looking_at(dir, up)
	var count := clampi(int(span / LAMP_SPACING_M), 2, LAMP_MAX_COUNT)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _lamp_mesh
	mm.instance_count = count - 1
	for i in range(1, count):
		var u := float(i) / float(count)
		var pos := from.lerp(to, u)
		mm.set_instance_transform(i - 1, Transform3D(basis, pos))
		mm.set_instance_custom_data(i - 1, Color(u, 0.0, 0.0, 1.0))
	var mat := ShaderMaterial.new()
	mat.shader = LampShader
	mat.set_shader_parameter("steel_color", look["lamp_steel"])
	mat.set_shader_parameter("bulb_base", look["lamp_bulb"])
	mat.set_shader_parameter("run_phase", 0.0)
	mat.set_shader_parameter("pulse_amp", 0.55 if FlashGuard.on else 1.0)
	mat.set_shader_parameter("emit_peak", FlashGuard.info(2.6) if FlashGuard.on else 2.6)
	mat.set_shader_parameter("emit_idle", 0.62)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "CableWorkLamps"
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_range_part(mmi, VIEW_END_M)
	holder.add_child(mmi)
	_lamp_mats.append(mat)
	# Physical arrival bell bumper fitting where the flat ring used to float.
	var bumper := MeshInstance3D.new()
	bumper.name = "CableArrivalFitting"
	bumper.mesh = _bumper_mesh
	bumper.material_override = _bumper_mat
	bumper.position = to
	var b_up := Vector3.UP if absf(dir.y) < 0.96 else Vector3.RIGHT
	bumper.basis = Basis.looking_at(-dir, b_up)
	bumper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_range_part(bumper, VIEW_END_M)
	holder.add_child(bumper)
	add_child(holder)
	return holder


func update(ball_pos: Vector3, camera: Camera3D, delta: float) -> void:
	var calm := MotionPrefs.reduced_motion
	if not calm and delta > 0.0:
		clock += delta
	var cam_pos := camera.global_position if camera != null else ball_pos
	var cam_fwd := -camera.global_basis.z if camera != null else Vector3.FORWARD
	var pulse_rate := 0.38 if not FlashGuard.on else 0.28
	var run_phase := fposmod(clock * pulse_rate, 1.0)
	for mat in _landing_mats:
		if is_instance_valid(mat):
			mat.set_shader_parameter("pulse_phase", fposmod(clock * 0.32, 1.0))
			mat.set_shader_parameter("pulse_amp", 0.0 if calm else (0.55 if FlashGuard.on else 1.0))
	for mat in _lamp_mats:
		if is_instance_valid(mat):
			mat.set_shader_parameter("run_phase", run_phase)
			mat.set_shader_parameter("pulse_amp", 0.0 if calm else (0.55 if FlashGuard.on else 1.0))
	if _bumper_mat != null and is_instance_valid(_bumper_mat):
		_bumper_mat.set_shader_parameter("run_phase", run_phase)
		_bumper_mat.set_shader_parameter("pulse_amp", 0.0 if calm else (0.55 if FlashGuard.on else 1.0))
	var ref_pos := cam_pos if camera != null else ball_pos
	for stream in _mote_streams:
		var mmi: MultiMeshInstance3D = stream["mmi"]
		if mmi == null or not is_instance_valid(mmi) or not mmi.visible:
			continue
		var mid: Vector3 = stream["mid"]
		var mouth: Vector3 = stream["mouth"]
		var d_ref := minf(ref_pos.distance_to(mouth), ref_pos.distance_to(mid))
		var prox := 1.0 - smoothstep(FAR_FADE_END_M, FAR_FADE_START_M, d_ref)
		var to_mid := mid - cam_pos
		var look_dot := cam_fwd.dot(to_mid.normalized()) if to_mid.length_squared() > 0.01 else 1.0
		var view_w := smoothstep(-0.35, 0.25, look_dot)
		var mat: ShaderMaterial = stream["mat"]
		mat.set_shader_parameter("view_fade", clampf(prox * mix_f(0.45, 1.0, view_w), 0.0, 1.0))
		if not calm and delta > 0.0 and prox > 0.001:
			_pose_stream(stream, clock)
	for d_stream in _debris_streams:
		var dmmi: MultiMeshInstance3D = d_stream["mmi"]
		if dmmi == null or not is_instance_valid(dmmi) or not dmmi.visible:
			continue
		var d_mid: Vector3 = d_stream["mid"]
		var d_mouth: Vector3 = d_stream["mouth"]
		var d_ref := minf(ref_pos.distance_to(d_mouth), ref_pos.distance_to(d_mid))
		var d_prox := 1.0 - smoothstep(DEBRIS_FAR_FADE_END_M, DEBRIS_FAR_FADE_START_M, d_ref)
		var d_to_mid := d_mid - cam_pos
		var d_look := cam_fwd.dot(d_to_mid.normalized()) if d_to_mid.length_squared() > 0.01 else 1.0
		var d_view := smoothstep(-0.35, 0.20, d_look)
		var d_mat: ShaderMaterial = d_stream["mat"]
		d_mat.set_shader_parameter("view_fade", clampf(d_prox * mix_f(0.55, 1.0, d_view), 0.0, 1.0))
		if not calm and delta > 0.0 and d_prox > 0.001:
			d_mat.set_shader_parameter("arc_time", clock)


static func mix_f(a: float, b: float, t: float) -> float:
	return a + (b - a) * t


func _pose_stream(stream: Dictionary, t_clock: float) -> void:
	var mm: MultiMesh = stream["mm"]
	var ride = stream["ride"]
	var total_t: float = float(stream["flight_t"])
	var offsets: PackedFloat32Array = stream["offsets"]
	var accents: PackedFloat32Array = stream["accents"]
	var width: float = float(stream["width"])
	var base_len: float = float(stream["length"])
	var rate: float = float(stream["rate"])
	var phase: float = float(stream["phase"])
	var positions := PackedVector3Array()
	positions.resize(offsets.size())
	var u0 := 0.0
	for i in offsets.size():
		var u := fposmod(offsets[i] + t_clock * rate + phase, 1.0)
		if i == 0:
			u0 = u
		var t := u * total_t
		var p: Vector3 = ride.point_at(t)
		var vel: Vector3 = ride.velocity_at(t)
		var speed := vel.length()
		var fwd := vel / maxf(speed, 0.001) if speed > 0.05 else Vector3.FORWARD
		var stretch := base_len * clampf(speed / 20.0, 0.78, 1.65)
		var size_var := 0.76 + 0.48 * fposmod(float(i) * 0.6180339, 1.0)
		var up := Vector3.UP if absf(fwd.y) < 0.96 else Vector3.RIGHT
		var basis := Basis.looking_at(fwd, up)
		# Small organic cross-stream drift so wisps never march like darts on a wire.
		var side_drift := sin(float(i) * 2.39996 + u * 6.28318) * 0.72
		var vert_drift := cos(float(i) * 1.732 + u * 4.1) * 0.45
		var pos := p + basis.x * side_drift + basis.y * vert_drift
		# Local -Z points along fwd; ribbon lies along Z with width on X.
		mm.set_instance_transform(i, Transform3D(basis.scaled_local(Vector3(width * size_var, width * size_var, stretch * size_var)), pos))
		mm.set_instance_color(i, Color(accents[i], u, 0.0, 1.0))
		positions[i] = p
	stream["last_u0"] = u0
	stream["positions"] = positions


func pulse_phase(stream_idx := 0) -> float:
	if stream_idx < 0 or stream_idx >= _mote_streams.size():
		return -1.0
	return float(_mote_streams[stream_idx]["last_u0"])


func mote_positions(stream_idx := 0) -> PackedVector3Array:
	if stream_idx < 0 or stream_idx >= _mote_streams.size():
		return PackedVector3Array()
	return _mote_streams[stream_idx]["positions"]


func stream_count() -> int:
	return _mote_streams.size()


func lamp_count() -> int:
	return _lamp_mats.size()


func landing_count() -> int:
	return _landing_mats.size()


func _sample_y(x: float, z: float, fallback_y: float) -> float:
	if ground.is_valid():
		return float((ground.call(x, z, 0.0) as Vector3).y)
	return fallback_y


func _conformed_disc_mesh(centre: Vector2, radius: float, lift_m: float, fallback_y: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array = []
	var center_ground_y := _sample_y(centre.x, centre.y, fallback_y)
	var seat_on_platform := absf(center_ground_y - fallback_y) > PLATFORM_SNAP_M
	for ri in range(LANDING_RINGS + 1):
		var frac := float(ri) / float(LANDING_RINGS)
		var rr := radius * frac
		var ring: PackedVector3Array = []
		ring.resize(LANDING_SEGS + 1)
		for si in range(LANDING_SEGS + 1):
			var a := TAU * float(si) / float(LANDING_SEGS)
			var wx := centre.x + cos(a) * rr
			var wz := centre.y + sin(a) * rr
			var wy := (fallback_y if seat_on_platform else _sample_y(wx, wz, fallback_y)) + lift_m
			ring[si] = Vector3(wx, wy, wz)
		rings.append(ring)
	for ri in LANDING_RINGS:
		var r0: PackedVector3Array = rings[ri]
		var r1: PackedVector3Array = rings[ri + 1]
		var v0 := float(ri) / float(LANDING_RINGS)
		var v1 := float(ri + 1) / float(LANDING_RINGS)
		for si in LANDING_SEGS:
			var u0 := float(si) / float(LANDING_SEGS)
			var u1 := float(si + 1) / float(LANDING_SEGS)
			var p00 := r0[si]
			var p01 := r0[si + 1]
			var p10 := r1[si]
			var p11 := r1[si + 1]
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(u0, v0))
			st.add_vertex(p00)
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(u1, v0))
			st.add_vertex(p01)
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(u1, v1))
			st.add_vertex(p11)
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(u0, v0))
			st.add_vertex(p00)
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(u1, v1))
			st.add_vertex(p11)
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(u0, v1))
			st.add_vertex(p10)
	return st.commit()


# Crossed elongated ribbon quad (readable from side AND above/below without flat billboard flipping).
static func _make_mote_ribbon_mesh(half_w: float, length: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z_head := -length * 0.5
	var z_tail := length * 0.5
	for tilt in [0.0, PI * 0.5]:
		var basis := Basis(Vector3.FORWARD, tilt)
		var p0 := basis * Vector3(-half_w, 0.0, z_head)
		var p1 := basis * Vector3(half_w, 0.0, z_head)
		var p2 := basis * Vector3(half_w, 0.0, z_tail)
		var p3 := basis * Vector3(-half_w, 0.0, z_tail)
		var n := basis * Vector3.UP
		for tri in [[p0, Vector2(0.0, 0.0)], [p1, Vector2(1.0, 0.0)], [p2, Vector2(1.0, 1.0)],
				[p0, Vector2(0.0, 0.0)], [p2, Vector2(1.0, 1.0)], [p3, Vector2(0.0, 1.0)]]:
			st.set_normal(n)
			st.set_uv(tri[1])
			st.add_vertex(tri[0])
	return st.commit()


# Small hooded work lamp clipped to a zip cable (r=0 steel body, r=1 hanging lantern globe).
# Bulb hangs clearly beneath the flared shade so the runway chase reads from behind AND ahead.
static func _make_work_lamp_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steel_col := Color(0.0, 0.0, 0.0, 1.0)
	var bulb_col := Color(1.0, 0.0, 0.0, 1.0)
	# Top cable saddle clamp.
	_add_box(st, Vector3(0.0, 0.14, 0.0), Vector3(0.30, 0.24, 0.44), steel_col)
	# Drop stem below the cable.
	_add_box(st, Vector3(0.0, -0.06, 0.0), Vector3(0.14, 0.22, 0.16), steel_col)
	# Flared protective steel shade hood sitting above the bulb.
	_add_cyl(st, Vector3(0.0, -0.19, 0.0), 0.34, 0.15, 0.14, 10, 0.0, steel_col)
	# Warm hanging glass lantern globe visible from 360 degrees (including from behind at takeoff).
	_add_cyl(st, Vector3(0.0, -0.37, 0.0), 0.14, 0.21, 0.24, 10, 0.0, bulb_col)
	_add_cyl(st, Vector3(0.0, -0.53, 0.0), 0.05, 0.14, 0.10, 8, 0.0, bulb_col)
	# Protective bottom guard cap rim.
	_add_cyl(st, Vector3(0.0, -0.59, 0.0), 0.07, 0.09, 0.04, 8, 0.0, steel_col)
	return st.commit()


# Arrival bell bumper / end-stop fitting replacing the flat floating ring.
static func _make_arrival_bumper_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steel := Palette.CHARCOAL.lerp(Palette.STEEL, 0.25)
	var copper := Palette.COPPER
	var amber := Palette.AMBER
	var dark := Palette.CHARCOAL.darkened(0.32)
	_add_cyl(st, Vector3(0.0, 0.0, -0.22), 0.24, 0.32, 0.38, 10, PI * 0.5, dark)
	_add_cyl(st, Vector3(0.0, 0.0, 0.0), 0.58, 0.46, 0.24, 12, PI * 0.5, steel)
	_add_cyl(st, Vector3(0.0, 0.0, 0.16), 0.64, 0.60, 0.12, 12, PI * 0.5, copper)
	_add_cyl(st, Vector3(0.0, 0.0, 0.26), 0.34, 0.28, 0.10, 10, PI * 0.5, amber)
	return st.commit()


static func _make_bumper_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = BumperShader
	mat.set_shader_parameter("run_phase", 0.0)
	mat.set_shader_parameter("pulse_amp", 0.55 if FlashGuard.on else 1.0)
	return mat


static func _add_box(st: SurfaceTool, center: Vector3, size: Vector3, col: Color) -> void:
	var h := size * 0.5
	var corners := [
		center + Vector3(-h.x, -h.y, -h.z), center + Vector3(h.x, -h.y, -h.z),
		center + Vector3(h.x, h.y, -h.z), center + Vector3(-h.x, h.y, -h.z),
		center + Vector3(-h.x, -h.y, h.z), center + Vector3(h.x, -h.y, h.z),
		center + Vector3(h.x, h.y, h.z), center + Vector3(-h.x, h.y, h.z),
	]
	var faces := [
		[4, 5, 6, 7, Vector3.BACK], [1, 0, 3, 2, Vector3.FORWARD],
		[5, 1, 2, 6, Vector3.RIGHT], [0, 4, 7, 3, Vector3.LEFT],
		[7, 6, 2, 3, Vector3.UP], [0, 1, 5, 4, Vector3.DOWN],
	]
	for f in faces:
		var n: Vector3 = f[4]
		for idx in [f[0], f[1], f[2], f[0], f[2], f[3]]:
			st.set_normal(n)
			st.set_color(col)
			st.add_vertex(corners[idx])


static func _add_cyl(st: SurfaceTool, center: Vector3, r0: float, r1: float, length: float, segs: int, rot_x: float, col: Color) -> void:
	var basis := Basis(Vector3.RIGHT, rot_x)
	var h := length * 0.5
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var p00 := center + basis * Vector3(cos(a0) * r0, -h, sin(a0) * r0)
		var p01 := center + basis * Vector3(cos(a1) * r0, -h, sin(a1) * r0)
		var p10 := center + basis * Vector3(cos(a0) * r1, h, sin(a0) * r1)
		var p11 := center + basis * Vector3(cos(a1) * r1, h, sin(a1) * r1)
		var n := (p01 - p00).cross(p10 - p00).normalized()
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


static func make_world_pbr_material(for_world: int, tint: Color, metallic: float, roughness: float, tile_m := 0.0) -> StandardMaterial3D:
	var cfg: Dictionary = WORLD_PBR.get(clampi(for_world, 1, 3), WORLD_PBR[1])
	var prefix := String(cfg["prefix"])
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.metallic = metallic
	mat.roughness = roughness
	mat.uv1_triplanar = true
	var t_m := float(cfg["tile"]) if tile_m <= 0.0 else tile_m
	mat.uv1_scale = Vector3.ONE / t_m
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var alb := load(prefix + "_albedo.png") as Texture2D if ResourceLoader.exists(prefix + "_albedo.png") else null
	if alb != null:
		mat.albedo_texture = alb
	var nrm := load(prefix + "_normal.png") as Texture2D if ResourceLoader.exists(prefix + "_normal.png") else null
	if nrm != null:
		mat.normal_enabled = true
		mat.normal_texture = nrm
		mat.normal_scale = float(cfg["normal"])
	var rgh := load(prefix + "_roughness.png") as Texture2D if ResourceLoader.exists(prefix + "_roughness.png") else null
	if rgh != null:
		mat.roughness_texture = rgh
	return mat


static func make_mouth_ring_material(for_world: int, radius := 3.5) -> ShaderMaterial:
	var cfg: Dictionary = WORLD_PBR.get(clampi(for_world, 1, 3), WORLD_PBR[1])
	var prefix := String(cfg["prefix"])
	var mat := ShaderMaterial.new()
	mat.shader = MouthRingShader
	mat.set_shader_parameter("paint_tint", Palette.AMBER)
	mat.set_shader_parameter("glow_color", Palette.AMBER.lightened(0.18))
	mat.set_shader_parameter("tile_metres", float(cfg["tile"]))
	mat.set_shader_parameter("metallic_val", float(cfg["metal"]))
	mat.set_shader_parameter("roughness_val", float(cfg["rough"]))
	mat.set_shader_parameter("normal_strength", float(cfg["normal"]))
	mat.set_shader_parameter("glow_energy", FlashGuard.info(1.65) if FlashGuard.on else 1.65)
	mat.set_shader_parameter("ring_radius", radius)
	var alb := load(prefix + "_albedo.png") as Texture2D if ResourceLoader.exists(prefix + "_albedo.png") else null
	if alb != null:
		mat.set_shader_parameter("albedo_tex", alb)
	var nrm := load(prefix + "_normal.png") as Texture2D if ResourceLoader.exists(prefix + "_normal.png") else null
	if nrm != null:
		mat.set_shader_parameter("normal_tex", nrm)
	var rgh := load(prefix + "_roughness.png") as Texture2D if ResourceLoader.exists(prefix + "_roughness.png") else null
	if rgh != null:
		mat.set_shader_parameter("rough_tex", rgh)
	return mat


static func _range_part(node: GeometryInstance3D, end_m: float) -> void:
	node.visibility_range_end = end_m
	node.visibility_range_end_margin = 20.0


# Curved dry leaf / rust flake mesh for World 1 wind-carried debris.
static func _make_leaf_flake_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: Array[Vector3] = [
		Vector3(0.0, 0.06, -0.58), Vector3(0.42, -0.05, -0.08),
		Vector3(0.18, 0.08, 0.56), Vector3(-0.36, -0.06, 0.14),
	]
	var n0: Vector3 = (pts[1] - pts[0]).cross(pts[2] - pts[0]).normalized()
	for v in [pts[0], pts[1], pts[2]]:
		st.set_normal(n0)
		st.add_vertex(v)
	var n1: Vector3 = (pts[2] - pts[0]).cross(pts[3] - pts[0]).normalized()
	for v in [pts[0], pts[2], pts[3]]:
		st.set_normal(n1)
		st.add_vertex(v)
	return st.commit()


# Compact jagged faceted basalt chip / ember octahedron for World 2.
static func _make_stone_chip_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := Vector3(0.0, 0.42, 0.06)
	var bot := Vector3(0.0, -0.36, -0.05)
	var ring := [
		Vector3(0.46, 0.04, 0.0), Vector3(0.05, -0.06, 0.40),
		Vector3(-0.42, 0.05, 0.08), Vector3(-0.08, -0.03, -0.44),
	]
	for i in 4:
		var a: Vector3 = ring[i]
		var b: Vector3 = ring[(i + 1) % 4]
		var nt := (b - top).cross(a - top).normalized()
		for v in [top, b, a]:
			st.set_normal(nt)
			st.add_vertex(v)
		var nb := (a - bot).cross(b - bot).normalized()
		for v in [bot, a, b]:
			st.set_normal(nb)
			st.add_vertex(v)
	return st.commit()


# Elongated torn pennant cloth strip with slight V-fold for World 3 fluttering read.
static func _make_pennant_strip_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 4
	for i in segs:
		var t0 := float(i) / float(segs)
		var t1 := float(i + 1) / float(segs)
		var z0 := -0.5 + t0
		var z1 := -0.5 + t1
		var w0 := mix_f(0.46, 0.16, t0)
		var w1 := mix_f(0.46, 0.16, t1)
		var y0 := sin(t0 * PI) * 0.08
		var y1 := sin(t1 * PI) * 0.08
		var p0 := Vector3(-w0, y0, z0)
		var p1 := Vector3(w0, -y0 * 0.4, z0)
		var p2 := Vector3(w1, -y1 * 0.4, z1)
		var p3 := Vector3(-w1, y1, z1)
		var n := (p1 - p0).cross(p2 - p0).normalized()
		for v in [p0, p1, p2, p0, p2, p3]:
			st.set_normal(n)
			st.add_vertex(v)
	return st.commit()


# Single smooth forged steel shackle / eye with thin inlaid mint enamel line (COLOR.r=1 enamel, 0 steel).
# Shared by every hook point in contraptions.gd (launchers, cables, valves, cracked/sealed walls).
static func make_shackle_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = ShackleShader
	mat.set_shader_parameter("emit_dim", FlashGuard.info(0.72) if FlashGuard.on else 0.72)
	mat.set_shader_parameter("emit_bright", FlashGuard.info(2.65) if FlashGuard.on else 2.65)
	return mat


static func shackle_mesh(major_r := 0.82, minor_r := 0.13, major_segs := 28, minor_segs := 14) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steel := Color(0.0, 0.0, 0.0, 1.0)
	var enamel := Color(1.0, 0.0, 0.0, 1.0)
	# Smooth forged bow torus spanning 290 degrees across the top/sides, open slightly at bottom pin ears.
	var span_start := -PI * 0.31
	var span_end := PI * 1.31
	for i in major_segs:
		var t0 := float(i) / float(major_segs)
		var t1 := float(i + 1) / float(major_segs)
		var a0 := mix_f(span_start, span_end, t0)
		var a1 := mix_f(span_start, span_end, t1)
		var c0 := Vector3(cos(a0) * major_r, sin(a0) * major_r, 0.0)
		var c1 := Vector3(cos(a1) * major_r, sin(a1) * major_r, 0.0)
		var r0_dir := Vector3(cos(a0), sin(a0), 0.0)
		var r1_dir := Vector3(cos(a1), sin(a1), 0.0)
		for j in minor_segs:
			var b0 := TAU * float(j) / float(minor_segs)
			var b1 := TAU * float(j + 1) / float(minor_segs)
			var off00 := r0_dir * (cos(b0) * minor_r) + Vector3.BACK * (sin(b0) * minor_r)
			var off01 := r0_dir * (cos(b1) * minor_r) + Vector3.BACK * (sin(b1) * minor_r)
			var off10 := r1_dir * (cos(b0) * minor_r) + Vector3.BACK * (sin(b0) * minor_r)
			var off11 := r1_dir * (cos(b1) * minor_r) + Vector3.BACK * (sin(b1) * minor_r)
			# Thin inlaid mint enamel groove along outer crest (cos(b) > 0.72).
			var mid_b := (b0 + b1) * 0.5
			var is_enamel := cos(mid_b) > 0.70 or cos(mid_b) < -0.78
			var col := enamel if is_enamel else steel
			for quad_v in [
				[c0 + off00, off00.normalized()], [c1 + off10, off10.normalized()], [c1 + off11, off11.normalized()],
				[c0 + off00, off00.normalized()], [c1 + off11, off11.normalized()], [c0 + off01, off01.normalized()],
			]:
				st.set_normal(quad_v[1])
				st.set_color(col)
				st.add_vertex(quad_v[0])
	# Forged cross-pin closing the bottom of the shackle bow horizontally along X + ear bosses.
	var pin_y := sin(span_start) * major_r
	var pin_half_x := cos(span_start) * major_r
	_add_cyl_x(st, Vector3(0.0, pin_y, 0.0), minor_r * 0.88, pin_half_x * 2.55, 12, steel)
	for side in [-1.0, 1.0]:
		_add_cyl(st, Vector3(pin_half_x * side, pin_y, 0.0), minor_r * 1.38, minor_r * 1.38, minor_r * 2.3, 12, PI * 0.5, steel)
	return st.commit()


static func _add_cyl_x(st: SurfaceTool, center: Vector3, radius: float, length: float, segs: int, col: Color) -> void:
	var h := length * 0.5
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var p00 := center + Vector3(-h, cos(a0) * radius, sin(a0) * radius)
		var p01 := center + Vector3(-h, cos(a1) * radius, sin(a1) * radius)
		var p10 := center + Vector3(h, cos(a0) * radius, sin(a0) * radius)
		var p11 := center + Vector3(h, cos(a1) * radius, sin(a1) * radius)
		var n := (p01 - p00).cross(p10 - p00).normalized()
		for v in [p00, p01, p11, p00, p11, p10]:
			st.set_normal(n)
			st.set_color(col)
			st.add_vertex(v)
	var c0 := center + Vector3(-h, 0.0, 0.0)
	var c1 := center + Vector3(h, 0.0, 0.0)
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var b0 := center + Vector3(-h, cos(a0) * radius, sin(a0) * radius)
		var b1 := center + Vector3(-h, cos(a1) * radius, sin(a1) * radius)
		var t0 := center + Vector3(h, cos(a0) * radius, sin(a0) * radius)
		var t1 := center + Vector3(h, cos(a1) * radius, sin(a1) * radius)
		for v in [c0, b1, b0]:
			st.set_normal(Vector3.LEFT)
			st.set_color(col)
			st.add_vertex(v)
		for v in [c1, t0, t1]:
			st.set_normal(Vector3.RIGHT)
			st.set_color(col)
			st.add_vertex(v)
