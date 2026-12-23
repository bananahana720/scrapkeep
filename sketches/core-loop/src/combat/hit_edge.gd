extends RefCounted

# A hit, a strike or a state cue shows as light along the outline, never as a filled body. A lit
# body wears one shared overlay: its own hull, grown a few pixels past the silhouette. It is an
# outline on flat faces and round ones alike. A hit grows only toward the striker.

const HIT := 1.0
const STRIKE := 2.0
const CUE := 3.0
# Flash guard holds the flash share to 0.3, so the edge is lit three times over.
const LIGHT := 3.0
# Widths in pixels of a 720p picture. The thin one is for a state cue and a hit whose side is not known.
const WIDE_PX := 4.0
const THIN_PX := 2.5
const WIDTH_CAP_M := 0.12
# A hit gives way near the lens, where the dent and the jolt say enough. Danger and a state the
# ball can act on do not.
const HIT_DARK_M := 6.0
const HIT_FULL_M := 12.0
# Two additions to a hit on trial beside the plain edge, both off until the picture tool turns them on (try_look): a
# width the edge keeps however far the body is, and a short see-through lift of the whole body toward cream.
const LIFT_S := 0.08

# xyz of inst_hit_edge points at the striker in world space (zero: not known), w says
# 0 off, HIT, STRIKE or CUE. The enemy body shader declares the same slot.
const _OVERLAY := """shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque, shadows_disabled, skip_vertex_transform;

instance uniform vec4 inst_hit_edge : instance_index(3) = vec4(0.0);
instance uniform vec4 inst_edge_light : source_color, instance_index(4) = vec4(0.0);
// The smallest width of a hit's edge, in pixels of a 900p picture.
uniform float hit_floor_px = 0.0;

void vertex() {
	// CUSTOM0 carries the welded normal of the ink hull; a skinned one sits in the N/T frame.
	vec3 welded = CUSTOM0.xyz;
	float has = step(0.25, dot(welded, welded));
	if (CUSTOM0.w > 0.5) {
		vec3 n = normalize(NORMAL);
		vec3 t = TANGENT - n * dot(n, TANGENT);
		t = dot(t, t) > 1e-8 ? normalize(t) : normalize(cross(n, abs(n.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
		welded = t * welded.x + cross(n, t) * welded.y + n * welded.z;
	}
	vec3 at = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 out_dir = normalize(MODELVIEW_NORMAL_MATRIX * mix(NORMAL, welded, has));
	bool cue = inst_hit_edge.w > 2.5;
	bool strike = inst_hit_edge.w > 1.5 && !cue;
	bool sided = !strike && !cue && dot(inst_hit_edge.xyz, inst_hit_edge.xyz) > 0.01;
	float lit = inst_hit_edge.w < 0.5 ? 0.0 : clamp(inst_edge_light.a * float(%f), 0.0, 1.0);
	if (!strike && !cue) {
		lit *= smoothstep(float(%f), float(%f), length(at));
	}
	float side = 1.0;
	if (sided) {
		vec3 world_normal = normalize((INV_VIEW_MATRIX * vec4(out_dir, 0.0)).xyz);
		side = smoothstep(-0.35, 0.6, dot(world_normal, normalize(inst_hit_edge.xyz)));
	}
	float per_px = 2.0 * max(-at.z, 0.01) / (VIEWPORT_SIZE.y * abs(PROJECTION_MATRIX[1][1]));
	float px = (strike || sided ? float(%f) : float(%f)) * VIEWPORT_SIZE.y / 720.0;
	float base = min(px * per_px, float(%f));
	if (!strike && !cue) {
		base = max(base, hit_floor_px * VIEWPORT_SIZE.y / 900.0 * per_px);
	}
	float w = base * side * lit;
	// Out along the welded normal, then a little back along the eye's ray, so the rim stays behind the body.
	at += out_dir * w + normalize(at) * (w * 0.35 + 0.005);
	VERTEX = at;
	NORMAL = out_dir;
	POSITION = PROJECTION_MATRIX * vec4(at, 1.0);
	if (IN_SHADOW_PASS || inst_hit_edge.w < 0.5 || inst_edge_light.a <= 0.0) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	} else if (lit <= 0.0) {
		// Behind the far end (depth is reversed), but at its own place on the screen: a triangle across the distance where
		// a hit fades is clipped inside the body's outline. One fixed spot would stretch it over the picture.
		POSITION.z = -2.0 * POSITION.w;
	}
}

void fragment() {
	ALBEDO = inst_edge_light.rgb;
}
"""

# Drawn over the body itself, so its own colours stay visible through the lift.
const _LIFT := """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;

instance uniform float inst_hit_lift : instance_index(5) = 0.0;

void vertex() {
	// A hair toward the eye, so it does not fight the body's own surface.
	POSITION = PROJECTION_MATRIX * vec4((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz * 0.998, 1.0);
	if (IN_SHADOW_PASS || inst_hit_lift <= 0.0) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	}
}

void fragment() {
	ALBEDO = vec3(1.0, 1.0, 0.85);
	ALPHA = inst_hit_lift;
}
"""

static var _material: ShaderMaterial
static var _lift_share := 0.0


static func reset_for_tests() -> void:
	_material = null
	_lift_share = 0.0


static func try_look(floor_px: float, lift_share: float) -> void:
	material().set_shader_parameter(&"hit_floor_px", floor_px)
	_lift_share = lift_share
	var over: ShaderMaterial = null
	if lift_share > 0.0:
		over = ShaderMaterial.new()
		over.shader = Shader.new()
		over.shader.code = _LIFT
	_material.next_pass = over


# The lift's share of cream this long after a hit.
static func lift_at(elapsed: float) -> float:
	return _lift_share * clampf(1.0 - elapsed / LIFT_S, 0.0, 1.0)


static func material() -> ShaderMaterial:
	if _material == null:
		var shader := Shader.new()
		shader.code = _OVERLAY % [LIGHT, HIT_DARK_M, HIT_FULL_M, WIDE_PX, THIN_PX, WIDTH_CAP_M]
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


static func light(views: Array, from: Vector3, color: Color, strength: float, kind: float, lift := 0.0) -> void:
	for view in views:
		if not is_instance_valid(view) or not (view is MeshInstance3D):
			continue
		var mi := view as MeshInstance3D
		mi.material_overlay = material()
		mi.set_instance_shader_parameter(&"inst_edge_light", Color(color.r, color.g, color.b, strength))
		mi.set_instance_shader_parameter(&"inst_hit_edge", Vector4(from.x, from.y, from.z, kind))
		mi.set_instance_shader_parameter(&"inst_hit_lift", lift)


static func clear(views: Array) -> void:
	for view in views:
		if is_instance_valid(view) and view is MeshInstance3D and _wears_overlay(view):
			(view as MeshInstance3D).material_overlay = null


# The colour and strength of the light on `root`; clear when nothing under it is lit.
static func light_on(root: Node) -> Color:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if _wears_overlay(mi):
			var lit: Color = mi.get_instance_shader_parameter(&"inst_edge_light")
			if lit.a > 0.0:
				return lit
	return Color(0.0, 0.0, 0.0, 0.0)


# The strongest lift on `root`; zero when nothing under it is lifted.
static func lift_on(root: Node) -> float:
	var out := 0.0
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if _wears_overlay(mi):
			out = maxf(out, float(mi.get_instance_shader_parameter(&"inst_hit_lift")))
	return out


# How many meshes under `root` show an edge.
static func worn_by(root: Node) -> int:
	var count := 0
	for node in root.find_children("*", "MeshInstance3D", true, false):
		if _wears_overlay(node):
			count += 1
	return count


static func _wears_overlay(mi: MeshInstance3D) -> bool:
	return _material != null and mi.material_overlay == _material


static func warm_view() -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = BoxMesh.new()
	light([view], Vector3.ZERO, Color.BLACK, 0.0, HIT)
	return view
