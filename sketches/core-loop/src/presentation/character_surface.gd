extends RefCounted

# Dresses a model whose surfaces are named fur, gear, eye, glow and lens with the shared character shaders.
# Fur is grown here from the skin the model carries: one surface with LAYERS copies, layer height in UV2.

const FUR := preload("res://assets/shaders/character_fur.gdshader")
const GEAR := preload("res://assets/shaders/character_gear.gdshader")
const EYE := preload("res://assets/shaders/character_eye.gdshader")
const LENS := preload("res://assets/shaders/character_lens.gdshader")
const GLOW := preload("res://assets/shaders/character_glow.gdshader")
const FUR_SHADOW := preload("res://assets/shaders/character_fur_shadow.gdshader")
const ShadowBody := preload("res://src/presentation/shadow_body.gd")
const SHADERS: Array[Shader] = [FUR, GEAR, EYE, LENS, GLOW, FUR_SHADOW]
const LAYERS := 15
# From far away every second, third or fifth layer is enough: what is left stays closer together than the engine lets a
# model be out of true, one pixel on the high setting and four on the low one.
# The longest hair is CHR_FUR_MAX in the shader.
const STRIDES: Array[int] = [1, 2, 3, 5]
const LONGEST := 0.064

static var _grown := {}


static func reset_for_tests() -> void:
	_grown.clear()


# `plain_shadow`: every layer of fur would cast, for a shade nobody can tell from that of one coat.
static func dress(model: Node3D, art: Dictionary, look := {}, plain_shadow := false) -> Dictionary:
	var out := {}
	for view: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var names := _surface_names(view.mesh)
		if not names.has("fur") and not names.has("gear"):
			continue
		var grown: Dictionary = _grown.get(view.mesh, {})
		if grown.is_empty():
			grown = _grow(view.mesh, names)
			_grown[view.mesh] = grown
		var whole: Mesh = view.mesh
		view.mesh = grown.mesh
		var mats := []
		var coats := {}
		for i in grown.names.size():
			var mat := _material(grown.names[i], art, look, grown.metres)
			view.set_surface_override_material(i, mat)
			mats.append(mat)
			out[grown.names[i]] = mat
			if grown.names[i] == "fur":
				var coat := ShaderMaterial.new()
				coat.shader = FUR_SHADOW
				coat.set_shader_parameter("fur_flow", art.fur_f)
				coats[i] = coat
		view.set_meta("_dressed_mats", mats)
		if plain_shadow:
			ShadowBody.stand_in(view, whole, coats)
	return out


# True when seating this model grows nothing any more.
static func is_grown(model: Node3D) -> bool:
	return model.find_children("*", "MeshInstance3D", true, false).all(func(view: MeshInstance3D) -> bool:
		return _grown.has(view.mesh) or not _surface_names(view.mesh).has("fur"))


static func _surface_names(mesh: Mesh) -> Array:
	var names := []
	for i in mesh.get_surface_count():
		var mat := mesh.surface_get_material(i)
		names.append(mat.resource_name if mat != null else "")
	return names


static func _material(kind: String, art: Dictionary, look: Dictionary, metres: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	match kind:
		"fur":
			mat.shader = FUR
			mat.set_shader_parameter("fur_colour", art.fur_c)
			mat.set_shader_parameter("fur_flow", art.fur_f)
			mat.set_shader_parameter("metres_per_uv", metres)
		"gear":
			mat.shader = GEAR
			mat.set_shader_parameter("gear_colour", art.gear_c)
			mat.set_shader_parameter("gear_normal", art.gear_n)
			mat.set_shader_parameter("gear_orm", art.gear_m)
		"eye":
			mat.shader = EYE
		"glow":
			mat.shader = GLOW
		_:
			mat.shader = LENS
	for key in look.get(kind, {}):
		mat.set_shader_parameter(key, look[kind][key])
	return mat


static func _grow(mesh: ArrayMesh, names: Array, layers := LAYERS) -> Dictionary:
	var out := ArrayMesh.new()
	out.blend_shape_mode = mesh.blend_shape_mode
	for i in mesh.get_blend_shape_count():
		out.add_blend_shape(mesh.get_blend_shape_name(i))
	var metres := 1.0
	for i in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(i)
		var shapes: Array[Array] = mesh.surface_get_blend_shape_arrays(i)
		var steps := _steps(mesh, i)
		if names[i] == "fur":
			metres = _metres_per_uv(arrays)
			steps = _thin(steps, arrays[Mesh.ARRAY_INDEX], mesh.surface_get_array_len(i), layers)
			var stacked := _stack(arrays, shapes, layers)
			arrays = stacked[0]
			shapes = stacked[1]
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, shapes, steps)
	return {"mesh": out, "names": names, "metres": metres}


# The import's lower steps of detail: how far each is out of true, in metres, and its triangles.
static func _steps(mesh: ArrayMesh, surface: int) -> Dictionary:
	var steps := {}
	var made := RenderingServer.mesh_get_surface(mesh.get_rid(), surface)
	for step: Dictionary in made.get("lods", []):
		var packed: PackedByteArray = step.index_data
		var index := PackedInt32Array()
		if made.vertex_count > 65536:
			index = packed.to_int32_array()
		else:
			@warning_ignore("integer_division")
			index.resize(packed.size() / 2)
			for i in index.size():
				index[i] = packed.decode_u16(i * 2)
		steps[step.edge_length] = index
	return steps


# Fur gets coarser in two ways at once: fewer layers, and a plainer skin under each.
static func _thin(skins: Dictionary, whole: PackedInt32Array, count: int, layers: int) -> Dictionary:
	var gaps := {}
	for apart: int in STRIDES.slice(1):
		gaps[LONGEST * apart / layers] = apart
	var errors := skins.keys() + gaps.keys()
	errors.sort()
	var out := {}
	var skin := whole
	var stride := STRIDES[0]
	for error: float in errors:
		skin = skins.get(error, skin)
		stride = gaps.get(error, stride)
		out[error] = _pile(skin, count, layers, stride)
	return out


# Outer hair first: what it hides is then never shaded. The last layer is the skin, without which fur has holes.
static func _pile(index: PackedInt32Array, count: int, layers: int, stride := 1) -> PackedInt32Array:
	var all := PackedInt32Array()
	var kept := range(layers % stride, layers + 1, stride)
	@warning_ignore("return_value_discarded")
	all.resize(index.size() * kept.size())
	var at := 0
	for k: int in kept:
		for v in index:
			all[at] = v + k * count
			at += 1
	return all


static func _metres_per_uv(arrays: Array) -> float:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var real := 0.0
	var flat := 0.0
	for i in range(0, index.size(), 3):
		var a := index[i]
		var b := index[i + 1]
		var c := index[i + 2]
		real += (verts[b] - verts[a]).cross(verts[c] - verts[a]).length()
		flat += absf((uvs[b] - uvs[a]).cross(uvs[c] - uvs[a]))
	return sqrt(real / maxf(flat, 1e-9))


static func _stack(arrays: Array, shapes: Array[Array], layers: int) -> Array:
	var count: int = arrays[Mesh.ARRAY_VERTEX].size()
	var out := _repeat(arrays, layers)
	var heights := PackedVector2Array()
	heights.resize(count * (layers + 1))
	for k in layers + 1:
		var layer := layers - k
		for v in count:
			heights[k * count + v] = Vector2(float(layer) / layers, 0.0)
	out[Mesh.ARRAY_TEX_UV2] = heights
	out[Mesh.ARRAY_INDEX] = _pile(arrays[Mesh.ARRAY_INDEX], count, layers)
	var tall: Array[Array] = []
	for shape in shapes:
		tall.append(_repeat(shape, layers))
	return [out, tall]


static func _repeat(arrays: Array, layers: int) -> Array:
	var out := arrays.duplicate()
	for slot in arrays.size():
		if arrays[slot] == null or slot == Mesh.ARRAY_INDEX:
			continue
		var all = arrays[slot].duplicate()
		for k in layers:
			all.append_array(arrays[slot])
		out[slot] = all
	return out
