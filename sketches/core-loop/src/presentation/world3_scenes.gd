extends RefCounted

const CampSurfaces := preload("res://src/presentation/camp_surfaces.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")

const MODEL_DIR := "res://assets/models/world_three/"
const IRON_NORMAL := "res://assets/textures/pbr/w3_cast_bronze_normal.png"
const IRON_ROUGH := "res://assets/textures/pbr/w3_cast_bronze_roughness.png"
const ASH_SPAR_ALBEDO := "res://assets/textures/pbr/w3_ash_spar_albedo.png"
const ASH_SPAR_NORMAL := "res://assets/textures/pbr/w3_ash_spar_normal.png"
const ASH_SPAR_ROUGH := "res://assets/textures/pbr/w3_ash_spar_roughness.png"
const ASH_BEAM_ALBEDO := "res://assets/textures/pbr/w3_ash_beam_albedo.png"
const ASH_BEAM_NORMAL := "res://assets/textures/pbr/w3_ash_beam_normal.png"
const ASH_BEAM_ROUGH := "res://assets/textures/pbr/w3_ash_beam_roughness.png"
const ROPE_ALBEDO := "res://assets/textures/pbr/w3_tarred_rope_albedo.png"
const ROPE_NORMAL := "res://assets/textures/pbr/w3_tarred_rope_normal.png"
const ROPE_ROUGH := "res://assets/textures/pbr/w3_tarred_rope_roughness.png"
const LOD_RANGES := [
	[0.0, 62.0],
	[56.0, 185.0],
	[175.0, 460.0],
]

# Data rows for World 3 work scenes (zero colliders; final placement owned by each park).
const SCENES := [
	{
		"id": "rope_walk",
		"marker_row": "tram_halt",
		"model": "w3_rope_walk",
		"at": Vector2(24.0, -438.0),
		"yaw_deg": 0.0,
		"slope_span_z": 24.0,
		"node_materials": {
			"Hit_wheel": "iron",
			"Hit_strands": "hemp",
		},
	},
	{
		"id": "lightning_hut",
		"marker_row": "yard",
		"model": "w3_lightning_hut",
		"at": Vector2(24.0, -258.0),
		"yaw_deg": -150.3,
		"y_offset": 0.62,
		"slope_span_z": 0.0,
		"ground_legs": {
			"embed_m": 0.08,
			"posts": [
				{"at": Vector2(-1.64, -1.36), "top_y": 0.02, "size": 0.20, "foot": 0.52},
				{"at": Vector2(0.0,   -1.36), "top_y": 0.02, "size": 0.20, "foot": 0.52},
				{"at": Vector2(1.64,  -1.36), "top_y": 0.02, "size": 0.20, "foot": 0.52},
				{"at": Vector2(-1.64,  1.96), "top_y": 0.02, "size": 0.20, "foot": 0.52},
				{"at": Vector2(0.0,    1.96), "top_y": 0.02, "size": 0.20, "foot": 0.52},
				{"at": Vector2(1.64,   1.96), "top_y": 0.02, "size": 0.20, "foot": 0.52},
			],
			"step_legs": [
				{"at": Vector2(-0.52, 2.40), "top_y": -0.22, "size": 0.12, "foot": 0.28},
				{"at": Vector2( 0.52, 2.40), "top_y": -0.22, "size": 0.12, "foot": 0.28},
				{"at": Vector2(-0.52, 2.78), "top_y": -0.50, "size": 0.12, "foot": 0.28},
				{"at": Vector2( 0.52, 2.78), "top_y": -0.50, "size": 0.12, "foot": 0.28},
			],
			"braces": [
				[Vector2(-1.64, 1.96), Vector2(0.0, 1.96)],
				[Vector2(0.0, 1.96), Vector2(1.64, 1.96)],
				[Vector2(-1.64, -1.36), Vector2(-1.64, 1.96)],
				[Vector2(1.64, -1.36), Vector2(1.64, 1.96)],
			],
			"uphill_ropes": {
				"anchors_local": [Vector3(-1.48, 1.92, -1.18), Vector3(-1.48, 1.92, 1.18)],
				"reach_m": 3.5,
				"spread_z": 0.45,
				"radius": 0.032,
			},
		},
		"door_patch": {
			"deck_at": Vector3(0.0, 0.105, 1.69),
			"deck_size": Vector2(2.60, 0.98),
			"deck_color": Color(1.0, 0.72, 0.26, 0.36),
			"cloth_color": Color(1.0, 0.68, 0.22, 0.28),
		},
		"node_materials": {
			"Lamp": "amber_lamp",
		},
	},
	{
		"id": "glove_bench",
		"marker_row": "yard",
		"model": "w3_glove_bench",
		"at": Vector2(24.0, -140.0),
		"yaw_deg": -155.0,
		"y_offset": 0.68,
		"slope_span_z": 0.0,
		"ground_legs": {
			"embed_m": 0.08,
			"posts": [
				{"at": Vector2(-1.56, -0.34), "top_y": -0.02, "size": 0.14, "foot": 0.38},
				{"at": Vector2( 1.56, -0.34), "top_y": -0.02, "size": 0.14, "foot": 0.38},
				{"at": Vector2(-1.56,  0.34), "top_y": -0.02, "size": 0.14, "foot": 0.38},
				{"at": Vector2( 1.56,  0.34), "top_y": -0.02, "size": 0.14, "foot": 0.38},
			],
			"step_legs": [],
			"braces": [
				[Vector2(-1.56, -0.34), Vector2(1.56, -0.34)],
				[Vector2(-1.56,  0.34), Vector2(1.56,  0.34)],
			],
			"uphill_ropes": {
				"anchors_local": [Vector3(-1.62, 0.64, -0.35)],
				"reach_m": 2.4,
				"spread_z": 0.0,
				"radius": 0.028,
			},
		},
	},
]


static func place(parent: Node3D, map, ground: Callable) -> Node3D:
	if not ("park" in map) or not (map.park is Dictionary):
		return null
	var row_ids := {}
	for row: Dictionary in (map.park as Dictionary).get("park_rows", []):
		row_ids[String(row.get("id", ""))] = true
	var holder: Node3D = null
	for spec: Dictionary in SCENES:
		if not row_ids.has(String(spec["marker_row"])):
			continue
		var built := _build_scene(spec, map, ground)
		if built == null:
			continue
		if holder == null:
			holder = Node3D.new()
			holder.name = "WorldThreeScenes"
			parent.add_child(holder)
		holder.add_child(built)
	return holder


static func _build_scene(spec: Dictionary, map, ground: Callable) -> Node3D:
	var model := String(spec["model"])
	var near_path := MODEL_DIR + model + ".glb"
	if not ResourceLoader.exists(near_path):
		return null
	var at: Vector2 = spec["at"]
	var yaw := deg_to_rad(float(spec.get("yaw_deg", 0.0)))
	var by := _ground_y(ground, map, at.x, at.y)
	var pitch := 0.0
	var span := float(spec.get("slope_span_z", 0.0))
	if span > 0.0:
		var fwd := Vector2(sin(yaw), cos(yaw)) * (span * 0.5)
		var y_back := _ground_y(ground, map, at.x - fwd.x, at.y - fwd.y)
		var y_front := _ground_y(ground, map, at.x + fwd.x, at.y + fwd.y)
		pitch = atan2(y_back - y_front, span)

	var node := Node3D.new()
	node.name = "Scene_" + String(spec["id"])
	node.position = Vector3(at.x, by + float(spec.get("y_offset", 0.0)), at.y)
	node.rotation = Vector3(pitch, yaw, 0.0)

	var mat_cache := {}
	var suffixes := PackedStringArray(["", "_lod1", "_lod2"])
	for lvl in suffixes.size():
		var path: String = MODEL_DIR + model + suffixes[lvl] + ".glb"
		if not ResourceLoader.exists(path):
			continue
		var packed := load(path) as PackedScene
		if packed == null:
			continue
		var inst := packed.instantiate() as Node3D
		inst.name = "Lod%d" % lvl
		CampSurfaces.apply_to_node(inst, 3, false)
		_apply_node_materials(inst, spec.get("node_materials", {}), mat_cache)
		var bounds: Array = LOD_RANGES[lvl]
		for child in inst.find_children("*", "GeometryInstance3D", true, false):
			var gi := child as GeometryInstance3D
			gi.visibility_range_begin = float(bounds[0])
			gi.visibility_range_end = float(bounds[1])
			gi.visibility_range_begin_margin = 4.0 if lvl > 0 else 0.0
			gi.visibility_range_end_margin = 4.0
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if lvl == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(inst)
	if spec.has("ground_legs"):
		node.add_child(_build_ground_legs(spec["ground_legs"], node.position, yaw, map, ground, mat_cache))
	if spec.has("door_patch"):
		var dp: Dictionary = spec["door_patch"]
		node.add_child(_build_deck_warm_patch(dp["deck_at"], dp["deck_size"], dp["deck_color"]))
		node.add_child(_build_cloth_warm_patch(node.position, yaw, map, ground, dp["cloth_color"]))
	return node


static func _build_ground_legs(cfg: Dictionary, origin: Vector3, yaw: float, map, ground: Callable, mat_cache: Dictionary) -> Node3D:
	var holder := Node3D.new()
	holder.name = "GroundLegs"
	var xf := Transform3D(Basis(Vector3.UP, yaw), origin)
	var xf_inv := xf.affine_inverse()
	var embed := float(cfg.get("embed_m", 0.08))
	var spar_mat := _scene_material("ash_spar_tex", mat_cache)
	var beam_mat := _scene_material("ash_beam_tex", mat_cache)
	var rope_mat := _scene_material("hemp_tex", mat_cache)
	var iron_mat := _scene_material("iron_flat", mat_cache)

	var leg_bottoms := {}
	var groups := [
		["HutLeg", cfg.get("posts", []), true],
		["HutStepLeg", cfg.get("step_legs", []), false],
	]
	for g in groups:
		var prefix := String(g[0])
		var list: Array = g[1]
		var is_main := bool(g[2])
		for idx in list.size():
			var row: Dictionary = list[idx]
			var loc2: Vector2 = row["at"]
			var top_y := float(row["top_y"])
			var sz := float(row["size"])
			var foot_sz := float(row["foot"])
			var wp := xf * Vector3(loc2.x, 0.0, loc2.y)
			var gy := _ground_y(ground, map, wp.x, wp.z)
			var local_gy := gy - origin.y
			var bot_y := minf(top_y - 0.10, local_gy - embed)
			var h := maxf(0.10, top_y - bot_y)
			var bm := BoxMesh.new()
			bm.size = Vector3(sz, h, sz)
			var leg := MeshInstance3D.new()
			leg.name = "%s_%d" % [prefix, idx]
			leg.mesh = bm
			leg.position = Vector3(loc2.x, bot_y + h * 0.5, loc2.y)
			leg.material_override = spar_mat
			leg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			holder.add_child(leg)
			leg_bottoms[loc2] = local_gy

			# Broad foot board lying flush with the sampled cloth slope under this leg
			var foot_h := 0.08 if is_main else 0.06
			var fm := BoxMesh.new()
			fm.size = Vector3(foot_sz, foot_h, foot_sz)
			var foot := MeshInstance3D.new()
			foot.name = "%sFoot_%d" % [prefix, idx]
			foot.mesh = fm
			var nrm := _ground_normal_local(wp.x, wp.z, yaw, map, ground)
			var right := nrm.cross(Vector3.BACK)
			if right.length_squared() < 0.001:
				right = Vector3.RIGHT
			else:
				right = right.normalized()
			var fwd := right.cross(nrm).normalized()
			foot.basis = Basis(right, nrm, fwd)
			foot.position = Vector3(loc2.x, local_gy + foot_h * 0.25, loc2.y)
			foot.material_override = beam_mat
			foot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			holder.add_child(foot)

			# Hemp lashings near the top of each main post when long enough to show
			if is_main and top_y - local_gy > 0.28:
				for ly_off in [0.14, 0.25]:
					var lm := CylinderMesh.new()
					lm.top_radius = sz * 0.68
					lm.bottom_radius = sz * 0.68
					lm.height = 0.055
					lm.radial_segments = 8
					var lash := MeshInstance3D.new()
					lash.name = "HutLash_%d_%d" % [idx, int(ly_off * 100)]
					lash.mesh = lm
					lash.position = Vector3(loc2.x, top_y - ly_off, loc2.y)
					lash.material_override = rope_mat
					holder.add_child(lash)

	# Diagonal timber cross-braces between main legs where space permits above cloth
	for b_idx in (cfg.get("braces", []) as Array).size():
		var pair: Array = cfg["braces"][b_idx]
		var a2: Vector2 = pair[0]
		var b2: Vector2 = pair[1]
		var ga := float(leg_bottoms.get(a2, -0.3))
		var gb := float(leg_bottoms.get(b2, -0.3))
		var low_y := minf(ga, gb)
		if low_y > -0.34:
			continue
		var p_low := Vector3(a2.x, ga + 0.16, a2.y) if ga < gb else Vector3(b2.x, gb + 0.16, b2.y)
		var p_hi := Vector3(b2.x, -0.14, b2.y) if ga < gb else Vector3(a2.x, -0.14, a2.y)
		holder.add_child(_beam_between("HutBrace_%d" % b_idx, p_low, p_hi, 0.075, beam_mat))

	# Two uphill storm tie ropes anchored into the exact uphill cloth height
	if cfg.has("uphill_ropes"):
		var rcfg: Dictionary = cfg["uphill_ropes"]
		var gx := (_ground_y(ground, map, origin.x + 1.0, origin.z) - _ground_y(ground, map, origin.x - 1.0, origin.z)) * 0.5
		var gz := (_ground_y(ground, map, origin.x, origin.z + 1.0) - _ground_y(ground, map, origin.x, origin.z - 1.0)) * 0.5
		var up_w := Vector2(gx, gz)
		if up_w.length_squared() < 0.0001:
			up_w = Vector2(1.0, 0.0)
		else:
			up_w = up_w.normalized()
		var side_w := Vector2(-up_w.y, up_w.x)
		var reach := float(rcfg.get("reach_m", 3.4))
		var spread := float(rcfg.get("spread_z", 0.45))
		var rad := float(rcfg.get("radius", 0.036))
		var anchors: Array = rcfg.get("anchors_local", [])
		for r_idx in anchors.size():
			var a_loc: Vector3 = anchors[r_idx]
			var a_w := xf * a_loc
			var s_sign := 0.0 if anchors.size() == 1 else (-1.0 if r_idx == 0 else 1.0)
			var peg_wx := a_w.x + up_w.x * reach + side_w.x * spread * s_sign
			var peg_wz := a_w.z + up_w.y * reach + side_w.y * spread * s_sign
			var peg_gy := _ground_y(ground, map, peg_wx, peg_wz)
			var peg_bot := xf_inv * Vector3(peg_wx, peg_gy - 0.16, peg_wz)
			var peg_top := xf_inv * Vector3(peg_wx + up_w.x * 0.10, peg_gy + 0.30, peg_wz + up_w.y * 0.10)
			holder.add_child(_rod_between("HutStormPeg_%d" % r_idx, peg_bot, peg_top, 0.034, iron_mat))
			var tie_loc := xf_inv * Vector3(peg_wx + up_w.x * 0.06, peg_gy + 0.18, peg_wz + up_w.y * 0.06)
			var segs := 3
			for s_idx in segs:
				var t0 := float(s_idx) / float(segs)
				var t1 := float(s_idx + 1) / float(segs)
				var p0 := a_loc.lerp(tie_loc, t0) + Vector3(0.0, -0.56 * t0 * (1.0 - t0), 0.0)
				var p1 := a_loc.lerp(tie_loc, t1) + Vector3(0.0, -0.56 * t1 * (1.0 - t1), 0.0)
				holder.add_child(_rod_between("HutStormRope_%d_%d" % [r_idx, s_idx], p0, p1, rad, rope_mat))
	return holder


static func _ground_normal_local(wx: float, wz: float, yaw: float, map, ground: Callable) -> Vector3:
	var step := 0.5
	var hx := (_ground_y(ground, map, wx + step, wz) - _ground_y(ground, map, wx - step, wz)) / (2.0 * step)
	var hz := (_ground_y(ground, map, wx, wz + step) - _ground_y(ground, map, wx, wz - step)) / (2.0 * step)
	var n_world := Vector3(-hx, 1.0, -hz).normalized()
	return (Basis(Vector3.UP, -yaw) * n_world).normalized()


static func _beam_between(label: String, a: Vector3, b: Vector3, thickness: float, mat: Material) -> MeshInstance3D:
	var span := a.distance_to(b)
	var bm := BoxMesh.new()
	bm.size = Vector3(thickness, thickness, maxf(0.05, span))
	var mi := MeshInstance3D.new()
	mi.name = label
	mi.mesh = bm
	mi.material_override = mat
	mi.position = (a + b) * 0.5
	var dir := (b - a).normalized()
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.96 else Vector3.RIGHT
	mi.basis = Basis.looking_at(dir, up)
	return mi


static func _rod_between(label: String, a: Vector3, b: Vector3, radius: float, mat: Material) -> MeshInstance3D:
	var span := a.distance_to(b)
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = maxf(0.05, span)
	cm.radial_segments = 6
	var mi := MeshInstance3D.new()
	mi.name = label
	mi.mesh = cm
	mi.material_override = mat
	mi.position = (a + b) * 0.5
	var dir := (b - a).normalized()
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.96 else Vector3.RIGHT
	var b_z := Basis.looking_at(dir, up)
	mi.basis = b_z * Basis(Vector3.RIGHT, PI * 0.5)
	return mi


static func _make_soft_patch_material(label: String, col: Color) -> StandardMaterial3D:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.35, 0.72, 1.0])
	grad.colors = PackedColorArray([
		col,
		Color(col.r, col.g, col.b, col.a * 0.56),
		Color(col.r, col.g, col.b, col.a * 0.14),
		Color(col.r, col.g, col.b, 0.0),
	])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	# Radius 0.40 < 0.50 guarantees alpha hits exact 0.0 before all four edges.
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.90)
	tex.width = 128
	tex.height = 128
	var mat := StandardMaterial3D.new()
	mat.resource_name = label
	mat.albedo_texture = tex
	mat.albedo_color = Color.WHITE
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	return mat


static func _build_deck_warm_patch(at: Vector3, sz: Vector2, col: Color) -> MeshInstance3D:
	var qm := PlaneMesh.new()
	qm.size = sz
	var mi := MeshInstance3D.new()
	mi.name = "DoorDeckWarmPatch"
	mi.mesh = qm
	mi.position = at
	mi.material_override = _make_soft_patch_material("w3_scene_door_deck_patch", col)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func _build_cloth_warm_patch(origin: Vector3, yaw: float, map, ground: Callable, col: Color) -> MeshInstance3D:
	var xf := Transform3D(Basis(Vector3.UP, yaw), origin)
	var nx := 6
	var nz := 6
	var x0 := -2.5
	var x1 := 2.5
	var z0 := 1.7
	var z1 := 5.1
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in nz:
		for i in nx:
			var u0 := float(i) / float(nx)
			var u1 := float(i + 1) / float(nx)
			var v0 := float(j) / float(nz)
			var v1 := float(j + 1) / float(nz)
			var corners := [
				Vector2(lerp(x0, x1, u0), lerp(z0, z1, v0)),
				Vector2(lerp(x0, x1, u1), lerp(z0, z1, v0)),
				Vector2(lerp(x0, x1, u1), lerp(z0, z1, v1)),
				Vector2(lerp(x0, x1, u0), lerp(z0, z1, v1)),
			]
			var uvs := [Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1)]
			var pts: Array[Vector3] = []
			for c: Vector2 in corners:
				var wp := xf * Vector3(c.x, 0.0, c.y)
				var ly := _ground_y(ground, map, wp.x, wp.z) - origin.y + 0.035
				pts.append(Vector3(c.x, ly, c.y))
			for idx in [0, 1, 2, 0, 2, 3]:
				st.set_uv(uvs[idx])
				st.add_vertex(pts[idx])
	var mi := MeshInstance3D.new()
	mi.name = "DoorClothWarmPatch"
	mi.mesh = st.commit()
	mi.material_override = _make_soft_patch_material("w3_scene_door_cloth_patch", col)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func _apply_node_materials(inst: Node3D, overrides: Dictionary, mat_cache: Dictionary) -> void:
	for node_name: String in overrides.keys():
		var kind := String(overrides[node_name])
		var mat := _scene_material(kind, mat_cache)
		if mat == null:
			continue
		var target := inst.find_child(node_name, true, false) as MeshInstance3D
		if target == null or target.mesh == null:
			continue
		for s in target.mesh.get_surface_count():
			target.set_surface_override_material(s, mat)


static func _scene_material(kind: String, mat_cache: Dictionary) -> StandardMaterial3D:
	if mat_cache.has(kind):
		return mat_cache[kind] as StandardMaterial3D
	var mat: StandardMaterial3D = null
	if kind == "iron":
		mat = _pbr_vc_mat("w3_scene_iron", Color(1.0, 1.0, 1.0), 0.50, 0.72, IRON_NORMAL, IRON_ROUGH, 2.4, 0.45, true)
	elif kind == "hemp":
		mat = _pbr_vc_mat("w3_scene_hemp", Color(1.06, 0.94, 0.80), 0.88, 0.0, ROPE_NORMAL, ROPE_ROUGH, 1.0, 0.95, false)
	elif kind == "amber_lamp":
		mat = _pbr_vc_mat("w3_scene_amber_lamp", Color(1.18, 1.08, 0.94), 0.85, 0.0, IRON_NORMAL, IRON_ROUGH, 2.0, 0.0, false)
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.emission_enabled = false
	elif kind == "ash_spar_tex":
		mat = _pbr_tex_mat("w3_scene_ash_spar", Color(0.86, 0.82, 0.74), 0.86, 0.02, ASH_SPAR_ALBEDO, ASH_SPAR_NORMAL, ASH_SPAR_ROUGH)
	elif kind == "ash_beam_tex":
		mat = _pbr_tex_mat("w3_scene_ash_beam", Color(0.82, 0.77, 0.69), 0.86, 0.02, ASH_BEAM_ALBEDO, ASH_BEAM_NORMAL, ASH_BEAM_ROUGH)
	elif kind == "hemp_tex":
		mat = _pbr_tex_mat("w3_scene_hemp_tex", Color(1.24, 1.14, 0.96), 0.88, 0.0, ROPE_ALBEDO, ROPE_NORMAL, ROPE_ROUGH)
	elif kind == "iron_flat":
		mat = _pbr_tex_mat("w3_scene_iron_flat", Color(0.24, 0.24, 0.25), 0.52, 0.74, "", IRON_NORMAL, IRON_ROUGH)
	if mat != null:
		mat_cache[kind] = mat
	return mat


static func _pbr_tex_mat(label: String, tint: Color, rough: float, metal: float, a_path: String, n_path: String, r_path: String) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.resource_name = label
	mat.albedo_color = tint
	mat.roughness = rough
	mat.metallic = metal
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE * 0.75
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if not a_path.is_empty() and ResourceLoader.exists(a_path):
		mat.albedo_texture = load(a_path) as Texture2D
	if ResourceLoader.exists(n_path):
		mat.normal_enabled = true
		mat.normal_texture = load(n_path) as Texture2D
		mat.normal_scale = 0.85
	if ResourceLoader.exists(r_path):
		mat.roughness_texture = load(r_path) as Texture2D
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	return mat


static func _pbr_vc_mat(label: String, tint: Color, rough: float, metal: float, n_path: String, r_path: String, tile: float, n_scale: float, triplanar: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.resource_name = label
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = tint
	mat.roughness = rough
	mat.metallic = metal
	mat.uv1_triplanar = triplanar
	mat.uv1_world_triplanar = false
	mat.uv1_scale = Vector3.ONE / tile if triplanar else Vector3.ONE
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if ResourceLoader.exists(n_path):
		mat.normal_enabled = true
		mat.normal_texture = load(n_path) as Texture2D
		mat.normal_scale = n_scale
	if ResourceLoader.exists(r_path):
		mat.roughness_texture = load(r_path) as Texture2D
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	return mat


static func _ground_y(ground: Callable, map, x: float, z: float) -> float:
	if ground.is_valid():
		return (ground.call(x, z, 0.0) as Vector3).y
	if map != null and map.has_method("sample"):
		return float(map.sample(x, z)[0])
	return 0.0
