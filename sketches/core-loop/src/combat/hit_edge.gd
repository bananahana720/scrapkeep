extends RefCounted

# A hit or a strike shows as light along the outline, never as a filled body. The enemy
# shader draws it itself; a body in a plain material wears one shared overlay while lit.

const HIT := 1.0
const STRIKE := 2.0
# Flash guard holds the flash share to 0.3, so the edge is lit three times over.
const LIGHT := 3.0

# xyz of inst_hit_edge points at the striker in world space (zero: not known), w says
# 0 off, HIT or STRIKE.
const GLSL := """instance uniform vec4 inst_hit_edge = vec4(0.0);

float hit_edge(vec3 view_normal, vec3 view_dir, vec3 world_normal, float view_dist) {
	if (inst_hit_edge.w < 0.5) {
		return 0.0;
	}
	bool strike = inst_hit_edge.w > 1.5;
	vec3 from = inst_hit_edge.xyz;
	bool sided = !strike && dot(from, from) > 0.01;
	float grazing = 1.0 - clamp(dot(normalize(view_normal), view_dir), 0.0, 1.0);
	// Thin all round when the side is not known.
	float band = sided || strike ? smoothstep(0.58, 0.70, grazing) : smoothstep(0.70, 0.80, grazing);
	if (sided) {
		band *= smoothstep(-0.35, 0.85, dot(world_normal, from));
	}
	// A hit gives way near the lens, where the dent and the jolt say enough. Danger does not.
	if (!strike) {
		band *= smoothstep(6.0, 12.0, view_dist);
	}
	return band;
}"""

const _OVERLAY := """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;

instance uniform vec4 inst_edge_light = vec4(0.0);

%s

void fragment() {
	vec3 world_normal = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	ALBEDO = inst_edge_light.rgb * inst_edge_light.a * float(%f)
			* hit_edge(NORMAL, VIEW, world_normal, length(VERTEX));
}
"""

static var _material: ShaderMaterial


static func reset_for_tests() -> void:
	_material = null


static func material() -> ShaderMaterial:
	if _material == null:
		var shader := Shader.new()
		shader.code = _OVERLAY % [GLSL, LIGHT]
		_material = ShaderMaterial.new()
		_material.shader = shader
	return _material


# The meshes under `root` that wear any of `materials`.
static func wearing(root: Node, materials: Array) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for surface in mi.mesh.get_surface_count():
			if materials.has(mi.get_active_material(surface)):
				out.append(mi)
				break
	return out


static func light(meshes: Array[MeshInstance3D], from: Vector3, color: Color, strength: float, kind: float) -> void:
	for mi in meshes:
		if not is_instance_valid(mi):
			continue
		mi.material_overlay = material()
		mi.set_instance_shader_parameter(&"inst_edge_light", Color(color.r, color.g, color.b, strength))
		mi.set_instance_shader_parameter(&"inst_hit_edge", Vector4(from.x, from.y, from.z, kind))


static func clear(meshes: Array[MeshInstance3D]) -> void:
	for mi in meshes:
		if is_instance_valid(mi) and mi.material_overlay == _material and _material != null:
			mi.material_overlay = null


# How many meshes under `root` are lit.
static func worn_by(root: Node) -> int:
	var count := 0
	for node in root.find_children("*", "MeshInstance3D", true, false):
		if _material != null and (node as MeshInstance3D).material_overlay == _material:
			count += 1
	return count


static func warm_view() -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = BoxMesh.new()
	light([view], Vector3.ZERO, Color.BLACK, 0.0, HIT)
	return view
