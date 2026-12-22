extends RefCounted

const VERTEX_BAKED := ["paint", "pilot", "ancient_enamel", "hydraulic"]
const AO_STRENGTH := 0.55
const EDGE := 0.18
const RAMP := 256
const Palette := preload("res://src/core/palette.gd")
const Worlds := preload("res://src/core/worlds.gd")

const LIFT_SLOTS := ["fleet_paint"]
const LIFT := 0.64
const LIFT_FROM := 0.68
const RIM := 0.44
const RIM_POWER := 4.2
const SKY_TINT := Color("b4cff0")
const SKY_GLOW := 0.58
const BEVEL_CRISP := 0.72
const RIM_SHADOW_BOOST := 0.22
const WORLD_RIM_STYLES := Worlds.RIM_STYLES
const BRASS_SLOTS := ["brass", "requisition_tag"]
const EDGE_LIFT_SHADER := preload("res://assets/shaders/edge_lift.gdshader")

static var _ramp: ImageTexture
static var _twins := {}
static var _lift: ShaderMaterial


static func edge_lift() -> ShaderMaterial:
	if _lift == null:
		_lift = ShaderMaterial.new()
		_lift.shader = EDGE_LIFT_SHADER
		_lift.resource_name = "edge_lift"
		_lift.set_shader_parameter("bone", Palette.SAND)
		_lift.set_shader_parameter("lift", LIFT)
		_lift.set_shader_parameter("from", LIFT_FROM)
		_lift.set_shader_parameter("rim", RIM)
		_lift.set_shader_parameter("rim_power", RIM_POWER)
		_lift.set_shader_parameter("sky", SKY_TINT)
		_lift.set_shader_parameter("glow", SKY_GLOW)
		_lift.set_shader_parameter("bevel_crisp", BEVEL_CRISP)
		_lift.set_shader_parameter("rim_shadow_boost", RIM_SHADOW_BOOST)
		_sync_rim_lut(_lift, WORLD_RIM_STYLES[Worlds.DEFAULT_LOOK_KEY])
		_lift.set_meta("rim_world", Worlds.DEFAULT_LOOK_KEY)
	return _lift


static func apply_world_rim(world_key: String) -> Dictionary:
	var key := world_key if WORLD_RIM_STYLES.has(world_key) else Worlds.DEFAULT_LOOK_KEY
	var style: Dictionary = WORLD_RIM_STYLES[key]
	var mat := edge_lift()
	if String(mat.get_meta("rim_world", "")) == key:
		return style
	mat.set_meta("rim_world", key)
	mat.set_shader_parameter("sky", style.sky)
	mat.set_shader_parameter("glow", float(style.glow))
	mat.set_shader_parameter("bevel_crisp", float(style.bevel_crisp))
	mat.set_shader_parameter("rim_shadow_boost", float(style.rim_shadow_boost))
	_sync_rim_lut(mat, style)
	return style


static func reset_world_rim() -> void:
	if _lift != null:
		apply_world_rim(Worlds.DEFAULT_LOOK_KEY)


static func _sync_rim_lut(mat: ShaderMaterial, style: Dictionary) -> void:
	var sky: Color = style.sky
	var lin := sky.srgb_to_linear()
	var img := Image.create_empty(2, 1, false, Image.FORMAT_RGBAF)
	img.set_pixel(0, 0, Color(lin.r, lin.g, lin.b, float(style.glow)))
	img.set_pixel(1, 0, Color(float(style.bevel_crisp), float(style.rim_shadow_boost),
		float(style.get("rim_scale", 1.0)), float(style.get("edge_scale", 1.0))))
	var lut := mat.get_shader_parameter("world_rim_lut") as ImageTexture
	if lut == null:
		lut = ImageTexture.create_from_image(img)
		mat.set_shader_parameter("world_rim_lut", lut)
	else:
		lut.update(img)


static func lift_alpha(wear_v: float, facing := 1.0) -> float:
	var edge := LIFT * smoothstep(LIFT_FROM, 1.0, clampf((0.5 - wear_v) * 2.0, 0.0, 1.0))
	var a := maxf(edge, RIM * pow(1.0 - clampf(facing, 0.0, 1.0), RIM_POWER))
	return a if a >= 0.004 else 0.0


static func finish_of(mesh: Mesh, surface: int) -> String:
	if not (mesh is ArrayMesh):
		return ""
	var slot := (mesh as ArrayMesh).surface_get_name(surface)
	if slot in LIFT_SLOTS:
		return "lift"
	if slot in BRASS_SLOTS:
		return "brass"
	return ""


static func finish(mat: StandardMaterial3D, kind: String) -> void:
	if kind == "lift":
		mat.next_pass = edge_lift()
	elif kind == "brass":
		Palette.brass_finish(mat)


# glTF flips V, so y=0 is convex wear and y=1 is deepest crease.
static func ramp() -> ImageTexture:
	if _ramp == null:
		var img := Image.create_empty(RAMP, RAMP, false, Image.FORMAT_RGB8)
		for j in RAMP:
			var wear := (1.0 - float(j) / (RAMP - 1) * 2.0) * EDGE
			for i in RAMP:
				var occluded := 1.0 - float(i) / (RAMP - 1)
				var shade := minf((1.0 - AO_STRENGTH * occluded) * (1.0 + wear), 1.0)
				img.set_pixel(i, j, Color(shade, shade, shade))
		_ramp = ImageTexture.create_from_image(img)
	return _ramp


static func has_bake(mesh: Mesh, surface: int) -> bool:
	return mesh is ArrayMesh and (mesh.surface_get_format(surface) & Mesh.ARRAY_FORMAT_TEX_UV2) != 0


static func vertex_baked(mesh: Mesh, surface: int) -> bool:
	return mesh is ArrayMesh and (mesh as ArrayMesh).surface_get_name(surface) in VERTEX_BAKED


static func apply(mat: StandardMaterial3D) -> void:
	if mat.get_meta("bake_look", false):
		return
	Palette.smooth(mat)
	mat.detail_enabled = true
	mat.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
	mat.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	mat.detail_albedo = ramp()
	mat.detail_mask = null
	mat.uv2_triplanar = false
	mat.uv2_world_triplanar = false
	mat.uv2_scale = Vector3(RAMP - 1.0, RAMP - 1.0, RAMP) / RAMP
	mat.uv2_offset = Vector3(0.5, 0.5, 0.0) / RAMP
	mat.set_meta("bake_look", true)


static func twin(mat: StandardMaterial3D, shade := true, kind := "") -> StandardMaterial3D:
	if mat.get_meta("bake_look", false) or mat.get_meta("bake_smooth", false):
		return mat
	var key := [mat.get_instance_id(), shade, kind]
	if not _twins.has(key) or not is_instance_valid(_twins[key]):
		var copy := mat.duplicate() as StandardMaterial3D
		if shade:
			apply(copy)
		else:
			Palette.smooth(copy)
			copy.set_meta("bake_smooth", true)
		finish(copy, kind)
		_twins[key] = copy
	return _twins[key]


static func unbaked(mat: Material) -> Material:
	if not (mat is StandardMaterial3D and mat.get_meta("bake_look", false)):
		return mat
	var key := [mat.get_instance_id(), "unbaked"]
	if not _twins.has(key) or not is_instance_valid(_twins[key]):
		var copy := mat.duplicate() as StandardMaterial3D
		copy.detail_enabled = false
		copy.detail_albedo = null
		copy.next_pass = null
		copy.set_meta("bake_look", false)
		_twins[key] = copy
	return _twins[key]


static func _warning(mat: StandardMaterial3D) -> bool:
	return mat == Palette.hazard_stripe() or mat.get_meta("no_bake", false) \
		or (mat.albedo_texture != null and mat.albedo_texture == (load("res://src/combat/threat_grammar.gd") as GDScript).Painter.stripe_texture())


const SECRET_PBR_SLOTS := {
	"brick": {"prefix": "w1_brick", "tile": 2.4, "normal": 1.0, "rough": 0.90, "metal": 0.0, "tint": Color(0.92, 0.88, 0.84)},
	"basalt_hex": {"prefix": "w2_basalt_hex", "tile": 2.6, "normal": 0.96, "rough": 0.88, "metal": 0.02, "tint": Color(0.88, 0.90, 0.95)},
	"basalt_columns": {"prefix": "w2_basalt_columns", "tile": 2.4, "normal": 1.05, "rough": 0.90, "metal": 0.02, "tint": Color(0.88, 0.90, 0.95)},
	"w2_timber_beam": {"prefix": "w2_timber_beam", "tile": 3.0, "normal": 0.96, "rough": 0.84, "metal": 0.04, "tint": Color(1.05, 1.00, 0.95)},
	"timber_beam": {"prefix": "w2_timber_beam", "tile": 3.0, "normal": 0.96, "rough": 0.84, "metal": 0.04, "tint": Color(1.05, 1.00, 0.95)},
	"timber_post": {"prefix": "w2_timber_post", "tile": 3.0, "normal": 0.96, "rough": 0.84, "metal": 0.04, "tint": Color(1.05, 1.00, 0.95)},
	"timber": {"prefix": "w1_timber_beam", "tile": 3.0, "normal": 0.96, "rough": 0.86, "metal": 0.0, "tint": Color(1.05, 1.00, 0.95)},
	"steel": {"prefix": "nb3_w2_quarry_iron", "tile": 2.2, "normal": 0.90, "rough": 0.78, "metal": 0.45, "tint": Color(1.04, 1.03, 1.02)},
	"ash_beam": {"prefix": "w3_ash_beam", "tile": 2.8, "normal": 0.95, "rough": 0.86, "metal": 0.0, "tint": Color(1.06, 1.02, 0.96)},
	"cast_bronze": {"prefix": "w3_cast_bronze", "tile": 2.0, "normal": 0.90, "rough": 0.48, "metal": 0.72, "tint": Color(1.04, 0.98, 0.88)},
}


static func dress_w1_slots(root: Node) -> void:
	load("res://src/presentation/spillway_scenery.gd").dress_w1_slots(root)


static func dress_secret_slots(root: Node) -> void:
	dress_w1_slots(root)
	var built := {}
	for view: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if view.mesh == null:
			continue
		for i in view.mesh.get_surface_count():
			var src := view.mesh.surface_get_material(i)
			if src == null:
				continue
			var slot := src.resource_name
			if not SECRET_PBR_SLOTS.has(slot):
				continue
			if not built.has(slot):
				var cfg: Dictionary = SECRET_PBR_SLOTS[slot]
				var mat := StandardMaterial3D.new()
				mat.resource_name = slot
				mat.albedo_color = cfg["tint"]
				mat.roughness = float(cfg["rough"])
				mat.metallic = float(cfg["metal"])
				var base := "res://assets/textures/pbr/" + String(cfg["prefix"])
				if ResourceLoader.exists(base + "_albedo.png"):
					mat.albedo_texture = load(base + "_albedo.png") as Texture2D
					mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
					mat.uv1_triplanar = true
					mat.uv1_scale = Vector3.ONE / float(cfg["tile"])
				if ResourceLoader.exists(base + "_normal.png"):
					mat.normal_enabled = true
					mat.normal_texture = load(base + "_normal.png") as Texture2D
					mat.normal_scale = float(cfg["normal"])
				if ResourceLoader.exists(base + "_roughness.png"):
					mat.roughness_texture = load(base + "_roughness.png") as Texture2D
					mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
				built[slot] = mat
			view.set_surface_override_material(i, built[slot])


static func dress(root: Node, owned: Array = []) -> int:
	var views: Array = root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		views.append(root)
	var wants := {}
	var finishes := {}
	for view: MeshInstance3D in views:
		if view.mesh == null:
			continue
		for i in view.mesh.get_surface_count():
			var mat := view.get_active_material(i)
			if not wants.has(mat):
				wants[mat] = {}
				finishes[mat] = {}
			wants[mat][_look(view.mesh, i)] = true
			finishes[mat][finish_of(view.mesh, i)] = true
	var dressed := 0
	for view: MeshInstance3D in views:
		if view.mesh == null:
			continue
		view.mesh = tangent_safe(view.mesh)
		var mesh := view.mesh
		for i in mesh.get_surface_count():
			var look := _look(mesh, i)
			var kind := finish_of(mesh, i)
			var mat := view.get_active_material(i)
			if look == 0 or not (mat is StandardMaterial3D) or mat.get_meta("bake_look", false) \
					or mat.get_meta("bake_smooth", false) or _warning(mat):
				continue
			if mat in owned:
				if wants[mat].size() > 1:
					continue
				if look == 1:
					apply(mat)
				else:
					Palette.smooth(mat)
					mat.set_meta("bake_smooth", true)
				if finishes[mat].size() == 1:
					finish(mat, kind)
			elif view.material_override == mat:
				if wants[mat].size() > 1:
					continue
				view.material_override = twin(mat, look == 1, kind if finishes[mat].size() == 1 else "")
			elif view.get_surface_override_material(i) == mat:
				view.set_surface_override_material(i, twin(mat, look == 1, kind))
			else:
				mesh.surface_set_material(i, twin(mat, look == 1, kind))
			dressed += 1
	return dressed


static func warm_view(view: MeshInstance3D) -> void:
	if view.mesh == null:
		return
	var mesh := tangent_safe(view.mesh)
	for i in mesh.get_surface_count():
		var look := _look(mesh, i)
		var mat := view.get_active_material(i)
		if look != 0 and mat is StandardMaterial3D and not _warning(mat):
			twin(mat, look == 1, finish_of(mesh, i))


static func tangent_safe(mesh: Mesh) -> Mesh:
	if not (mesh is ArrayMesh) or mesh.get_meta("bake_tangents_ok", false) or mesh.has_meta("ink_hull_of"):
		return mesh
	if mesh.has_meta("bake_safe"):
		return mesh.get_meta("bake_safe")
	var source := mesh as ArrayMesh
	var fix := []
	var plain := true
	var packed := false
	for i in source.get_surface_count():
		var format := source.surface_get_format(i)
		packed = packed or (format & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES) != 0
		fix.append(_tangent_fix(source, i) if _look(source, i) == 1 else 0)
		plain = plain and (format & _CUSTOM) == 0
	if (not fix.has(1) and not fix.has(2)) or not plain:
		mesh.set_meta("bake_tangents_ok", true)
		return mesh
	var blend_count := source.get_blend_shape_count()
	var out := ArrayMesh.new()
	out.resource_name = source.resource_name
	out.blend_shape_mode = source.blend_shape_mode
	for k in blend_count:
		out.add_blend_shape(source.get_blend_shape_name(k))
	for i in source.get_surface_count():
		var arrays := source.surface_get_arrays(i)
		var blend_shapes: Array = source.surface_get_blend_shape_arrays(i) if blend_count > 0 else []
		if fix[i] > 0:
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT] if arrays[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
			var had_tangents := (source.surface_get_format(i) & Mesh.ARRAY_FORMAT_TANGENT) != 0
			tangents.resize(normals.size() * 4)
			for v in normals.size():
				var n := normals[v]
				if fix[i] == 1 and not _bad(Vector3(tangents[v * 4], tangents[v * 4 + 1], tangents[v * 4 + 2]), n):
					continue
				var t := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
				tangents[v * 4] = t.x
				tangents[v * 4 + 1] = t.y
				tangents[v * 4 + 2] = t.z
				tangents[v * 4 + 3] = 1.0
			arrays[Mesh.ARRAY_TANGENT] = tangents
			if not blend_shapes.is_empty():
				for b in blend_shapes.size():
					var bs: Array = blend_shapes[b]
					if not had_tangents or bs[Mesh.ARRAY_TANGENT] == null:
						bs[Mesh.ARRAY_TANGENT] = tangents.duplicate()
					else:
						var bs_tan: PackedFloat32Array = bs[Mesh.ARRAY_TANGENT]
						var bs_nrms = bs[Mesh.ARRAY_NORMAL]
						for v in normals.size():
							var n: Vector3 = bs_nrms[v] if bs_nrms != null else normals[v]
							if fix[i] == 2 or _bad(Vector3(bs_tan[v * 4], bs_tan[v * 4 + 1], bs_tan[v * 4 + 2]), n):
								var t := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
								bs_tan[v * 4] = t.x
								bs_tan[v * 4 + 1] = t.y
								bs_tan[v * 4 + 2] = t.z
								bs_tan[v * 4 + 3] = 1.0
						bs[Mesh.ARRAY_TANGENT] = bs_tan
		out.add_surface_from_arrays(source.surface_get_primitive_type(i), arrays, blend_shapes, _lods(source, i),
			source.surface_get_format(i) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		if out.get_surface_count() != i + 1:
			mesh.set_meta("bake_tangents_ok", true)
			return mesh
		out.surface_set_name(i, source.surface_get_name(i))
		out.surface_set_material(i, source.surface_get_material(i))
	out.custom_aabb = source.custom_aabb
	if not packed:
		out.shadow_mesh = source.shadow_mesh
	out.set_meta("bake_tangents_ok", true)
	mesh.set_meta("bake_safe", out)
	return out


const _CUSTOM := Mesh.ARRAY_FORMAT_CUSTOM0 | Mesh.ARRAY_FORMAT_CUSTOM1 | Mesh.ARRAY_FORMAT_CUSTOM2 | Mesh.ARRAY_FORMAT_CUSTOM3


static func _tangent_fix(mesh: ArrayMesh, surface: int) -> int:
	var format := mesh.surface_get_format(surface)
	if (format & Mesh.ARRAY_FORMAT_NORMAL) == 0:
		return 0
	if (format & Mesh.ARRAY_FORMAT_TANGENT) == 0:
		return 2
	var arrays := mesh.surface_get_arrays(surface)
	if (format & Mesh.ARRAY_FORMAT_TEX_UV) == 0:
		return 2
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var single := true
	for uv in uvs:
		if not uv.is_equal_approx(uvs[0]):
			single = false
			break
	if single:
		return 2
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
	for v in normals.size():
		if _bad(Vector3(tangents[v * 4], tangents[v * 4 + 1], tangents[v * 4 + 2]), normals[v]):
			return 1
	return 0


static func _bad(tangent: Vector3, normal: Vector3) -> bool:
	return tangent.length() < 0.5 or absf(tangent.normalized().dot(normal)) > 0.9


static func _lods(mesh: ArrayMesh, surface: int) -> Dictionary:
	var lods := {}
	var count := mesh.surface_get_array_len(surface)
	var wide := count > 65536
	for lod in RenderingServer.mesh_get_surface(mesh.get_rid(), surface).get("lods", []):
		var data: PackedByteArray = lod.get("index_data", PackedByteArray())
		var indices := (data.to_int32_array() if wide else _u16(data))
		if indices.is_empty() or indices.size() % 3 != 0:
			continue
		var ok := true
		for index in indices:
			if index < 0 or index >= count:
				ok = false
				break
		if ok:
			lods[float(lod.get("edge_length", 0.0))] = indices
	return lods


static func _u16(data: PackedByteArray) -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(data.size() / 2)
	for i in out.size():
		out[i] = data.decode_u16(i * 2)
	return out


static func _look(mesh: Mesh, surface: int) -> int:
	if not has_bake(mesh, surface):
		return 0
	return 2 if vertex_baked(mesh, surface) else 1
