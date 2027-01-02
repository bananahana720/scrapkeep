extends RefCounted

const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")
const BodyPixels := preload("res://src/core/body_pixels.gd")
const Palette := preload("res://src/core/palette.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const BakeLook := preload("res://src/presentation/bake_look.gd")
const BallLooks := preload("res://src/presentation/ball_looks.gd")


const INK := Color(0.08, 0.09, 0.11)
const ROLES := ["pilot", "enemy", "warden", "boss"]
const WIDTH_PX := {"pilot": 1.75, "enemy": 2.0, "warden": 2.5, "boss": 3.4}
const WIDTH_CAP := {"pilot": 0.036, "enemy": 0.072, "warden": 0.135, "boss": 0.22}
# Extra depth the line hides behind its own body, in metres. A pilot wears thin layers (lapels, fur fans, brows) a few
# centimetres apart, and without it the line of the layer under breaks through the one on top as black shards.
const TUCK := {"pilot": 0.05, "enemy": 0.0, "warden": 0.0, "boss": 0.0}
const FADE_FROM := 65.0
const FADE_TO := 95.0
const FADE_RANGE := {
	"pilot": Vector2(85.0, 150.0),
	"enemy": Vector2(80.0, 145.0),
	"warden": Vector2(FADE_FROM, FADE_TO),
	"boss": Vector2(115.0, 185.0),
}
const BOSS_KINDS := ["boss", "brindle", "waking", "mind"]
const SKIP_NAMES := ["glass", "lens", "glow", "canopy", "window", "visor", "lamp", "screen", "flame", "class_accent", "kest_fuse",
	"ancient_light", "hazard", "weak_point", "puff", "dust", "smoke", "plume", "trail", "vfx", "jet", "spark", "mote", "dunk"]
const SKIP_NODES := ["Cockpit", "Control"]
const GLOW_LIMIT := 0.3
const WELD := 0.0001
const _CUSTOM := Mesh.ARRAY_FORMAT_CUSTOM0 | Mesh.ARRAY_FORMAT_CUSTOM1 | Mesh.ARRAY_FORMAT_CUSTOM2 | Mesh.ARRAY_FORMAT_CUSTOM3

# Godot skins NORMAL and TANGENT, never CUSTOM0; skinned welded normals use the N/T frame (CUSTOM0.w > 0.5).
const SHADER := """shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque, shadows_disabled, skip_vertex_transform;
stencil_mode write, compare_always, 128;
uniform vec4 ink : source_color = vec4(0.08, 0.09, 0.11, 1.0);
uniform float width_px = 1.8;
uniform float width_cap = 0.06;
uniform float tuck = 0.0;
uniform float fade_from = 65.0;
uniform float fade_to = 95.0;
%s
void vertex() {
	%s
	vec3 welded = CUSTOM0.xyz;
	float has = step(0.25, dot(welded, welded));
	if (CUSTOM0.w > 0.5) {
		// A bone may scale a frame unevenly: square it up before reading the welded normal back out of it.
		vec3 n = normalize(NORMAL);
		vec3 t = TANGENT - n * dot(n, TANGENT);
		t = dot(t, t) > 1e-8 ? normalize(t) : normalize(cross(n, abs(n.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
		welded = t * welded.x + cross(n, t) * welded.y + n * welded.z;
	}
	vec3 at = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 out_dir = normalize(MODELVIEW_NORMAL_MATRIX * mix(vec3(0.0, 0.0, 1.0), welded, has));
	float depth = max(-at.z, 0.01);
	// The renderer may flip Y in the projection, so its scale is read unsigned.
	float per_px = 2.0 * depth / (VIEWPORT_SIZE.y * abs(PROJECTION_MATRIX[1][1]));
	float w = min(width_px * per_px, width_cap) * (1.0 - smoothstep(fade_from, fade_to, depth)) * has;
	// Out along the welded normal, then back along the eye's ray by as much: the rim keeps its place on screen but
	// tucks behind the body's own creases instead of crossing them.
	at += out_dir * w + normalize(at) * (w + tuck);
	VERTEX = at;
	NORMAL = out_dir;
	POSITION = PROJECTION_MATRIX * vec4(at, 1.0);
	if (IN_SHADOW_PASS) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	} else if (w <= 0.0) {
		// Behind the far end (depth is reversed), but at its own place on the screen: a triangle across the end of the
		// fade is clipped inside the body's outline. One fixed spot would stretch it over the whole picture.
		POSITION.z = -2.0 * POSITION.w;
	}
	%s
}
void fragment() {
	%s
	ALBEDO = ink.rgb;
}
"""
const CUT_UNIFORMS := """#include "res://assets/shaders/fitting_sink.gdshaderinc"
uniform float sink_from = 1.0;
uniform float window = 0.76;
uniform bool held = false;
uniform vec3 centre_at = vec3(0.0);
uniform vec3 centre_local = vec3(0.0);
uniform float tube = 0.0;
uniform float seat_back_top = 9.0;
varying float model_scale;
varying vec3 from_centre;
varying vec3 to_camera;"""
const CUT_VERTEX_IN := """if (VERTEX.y > seat_back_top && VERTEX.y < -0.05 && abs(VERTEX.x) < 0.26 && VERTEX.z > 0.13 && VERTEX.z < 0.27) {
		VERTEX.y = seat_back_top;
	}
	if (sink_from < 1.0) {
		VERTEX = sink_fitting(VERTEX, (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz, sink_from);
	}"""
const CUT_VERTEX_OUT := """model_scale = length(MODEL_MATRIX[0].xyz);
	vec3 centre = held ? centre_at : (MODEL_MATRIX * vec4(centre_local, 1.0)).xyz;
	from_centre = (INV_VIEW_MATRIX * vec4(at, 1.0)).xyz - centre;
	to_camera = CAMERA_POSITION_WORLD - centre;"""
const CUT_FRAGMENT := """float facing = dot(normalize(from_centre), normalize(to_camera));
	if (tube > 0.0) {
		vec3 axis = normalize(to_camera);
		float along = dot(from_centre, axis) / model_scale;
		float across = length(from_centre / model_scale - axis * along);
		facing = along > 0.0 ? sqrt(max(0.0, 1.0 - (across / tube) * (across / tube))) : -1.0;
	}
	// The window keeps the cockpit's parts but not their lines. A line is drawn from back faces, which lie deeper than
	// the front that was cut: for a part at the cockpit's edge it would fill the window as a solid black shape.
	if (facing > window) {
		discard;
	}"""
const CUT_PARAMETERS := ["window", "held", "centre_at", "centre_local", "tube", "seat_back_top", "sink_from"]

static var enabled := true
static var _shaders := {}
static var _inks := {}
static var _lifts := {}
static var _stripped := {}


static func apply(root: Node, role := "enemy", owned: Array = []) -> int:
	if root == null:
		return 0
	var views: Array = root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		views.append(root)
	# A pilot, the ball, a machine or a boss stands in a danger mark and never wears it.
	if role in ROLES:
		for view: MeshInstance3D in views:
			BodyPixels.mark_part(view)
	else:
		role = "enemy"
	if not enabled:
		return 0
	var lined := 0
	for view: MeshInstance3D in views:
		if view.mesh == null or _sheltered(view, root) or view.transparency > 0.0 or view.get_meta("no_ink", false) or _named_off(String(view.name)):
			continue
		var wanted := []
		for i in view.mesh.get_surface_count():
			if drawable(view.mesh, i, view.get_active_material(i)):
				wanted.append(i)
		if wanted.is_empty():
			continue
		var mesh := hull(view.mesh)
		if mesh == null:
			continue
		if view.mesh != mesh:
			view.mesh = mesh
		for i: int in wanted:
			if _line(view, i, role, owned):
				lined += 1
	return lined


static func rider_material(view: MeshInstance3D, fallback: Material, lined: bool) -> Material:
	var cut := BallLooks.rider_window(view)
	if cut == null:
		return fallback
	if not lined:
		return strip(cut)
	if cut.next_pass == null:
		cut.next_pass = _cut_ink(cut, "pilot")
	return cut


static func strip(mat: Material) -> Material:
	if mat == null:
		return null
	if mat.has_meta("ink_source"):
		var source := instance_from_id(mat.get_meta("ink_source")) as Material
		if source != null:
			return source
	if mat.next_pass == null or not mat.next_pass.has_meta("ink_role"):
		return mat
	if mat is ShaderMaterial and mat.has_meta(BallLooks.SOURCE_META) and mat.get_shader_parameter("held"):
		return BallLooks.unlined_rider(mat)
	var key := mat.get_instance_id()
	if not _stripped.has(key) or not is_instance_valid(_stripped[key]):
		var copy := mat.duplicate() as Material
		copy.next_pass = BakeLook.edge_lift() if mat.next_pass.has_meta("ink_lift") else null
		_stripped[key] = copy
	return _stripped[key]


static func reset_for_tests() -> void:
	enabled = true
	_inks.clear()
	_lifts.clear()
	_stripped.clear()


static func role_for(kind: String) -> String:
	var low := kind.to_lower()
	if low in BOSS_KINDS:
		return "boss"
	if low in ["warden", "miniboss"]:
		return "warden"
	if low == "pilot":
		return "pilot"
	return "enemy"


static func fade_range(role: String) -> Vector2:
	if not role in ROLES:
		role = "enemy"
	return FADE_RANGE[role]


static func ink(role: String) -> ShaderMaterial:
	if not role in ROLES:
		role = "enemy"
	if not _inks.has(role):
		var fade := fade_range(role)
		var mat := ShaderMaterial.new()
		mat.shader = _shader_for(false)
		mat.resource_name = "ink_" + role
		mat.set_shader_parameter("ink", INK)
		mat.set_shader_parameter("width_px", WIDTH_PX[role])
		mat.set_shader_parameter("width_cap", WIDTH_CAP[role])
		mat.set_shader_parameter("tuck", TUCK[role])
		mat.set_shader_parameter("fade_from", fade.x)
		mat.set_shader_parameter("fade_to", fade.y)
		mat.set_meta("ink_role", role)
		_inks[role] = mat
	return _inks[role]


static func width_at(role: String, depth: float, per_px: float) -> float:
	if not role in ROLES:
		role = "enemy"
	var fade := fade_range(role)
	return minf(WIDTH_PX[role] * per_px, WIDTH_CAP[role]) * (1.0 - smoothstep(fade.x, fade.y, depth))


static func drawable(mesh: Mesh, surface: int, mat: Material) -> bool:
	if mat == null or mat.has_meta("ink_role"):
		return false
	if mesh is ArrayMesh and _named_off((mesh as ArrayMesh).surface_get_name(surface)):
		return false
	if _named_off(mat.resource_name) or mat.get_meta("no_bake", false) or mat.get_meta("no_ink", false):
		return false
	if mat is BaseMaterial3D:
		var base := mat as BaseMaterial3D
		if base.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or base.albedo_color.a < 0.99 or base.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED \
				or base.blend_mode != BaseMaterial3D.BLEND_MODE_MIX:
			return false
		if base.emission_enabled and base.emission.get_luminance() * base.emission_energy_multiplier > GLOW_LIMIT:
			return false
		return not (mat == Palette.hazard_stripe() or (base.albedo_texture != null and base.albedo_texture == Threat.Painter.stripe_texture()))
	if mat is ShaderMaterial:
		var shader := (mat as ShaderMaterial).shader
		if shader == null:
			return false
		if _cutaway(mat):
			return true
		var code := shader.code
		for mark in ["unshaded", "blend_add", "blend_sub", "blend_mul", "depth_draw_never", "ALPHA", "discard"]:
			if code.contains(mark):
				return false
		return true
	return false


static func hull(mesh: Mesh) -> Mesh:
	if mesh == null or mesh.has_meta("ink_hull_of"):
		return mesh
	if mesh.has_meta("ink_hull"):
		return mesh.get_meta("ink_hull") as Mesh if mesh.get_meta("ink_hull") is Mesh else null
	var made := _weld(mesh)
	if made != null:
		mesh.set_meta("ink_hull", made)
	else:
		mesh.set_meta("ink_hull", false)
	return made


static func _weld(mesh: Mesh) -> ArrayMesh:
	var surfaces := read(mesh)
	if surfaces.is_empty():
		return null
	return _hull_of(mesh as ArrayMesh, surfaces, weld(surfaces))


# The hull in three steps, so that the long one, weld(), can run on a worker: it touches nothing but these arrays.
# Only this first step asks the graphics card for the mesh, and waits for it. Empty for a mesh that gets no hull.
static func read(mesh: Mesh) -> Array[Dictionary]:
	var surfaces: Array[Dictionary] = []
	if not takes_hull(mesh):
		return surfaces
	var source := mesh as ArrayMesh
	for i in source.get_surface_count():
		surfaces.append({"arrays": source.surface_get_arrays(i), "lods": _lods(source, i),
			"blends": source.surface_get_blend_shape_arrays(i) if source.get_blend_shape_count() > 0 else []})
	return surfaces


static func takes_hull(mesh: Mesh) -> bool:
	if not (mesh is ArrayMesh):
		return false
	var source := mesh as ArrayMesh
	for i in source.get_surface_count():
		var format := source.surface_get_format(i)
		if source.surface_get_primitive_type(i) != Mesh.PRIMITIVE_TRIANGLES or (format & _CUSTOM) != 0 \
				or (format & Mesh.ARRAY_FORMAT_NORMAL) == 0:
			return false
	return true


static func weld(surfaces: Array[Dictionary]) -> Dictionary:
	var sums := {}
	var seen := {}
	for surface in surfaces:
		var arrays: Array = surface.arrays
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for v in points.size():
			var key := points[v].snappedf(WELD)
			var n := normals[v].normalized()
			var known: PackedVector3Array = seen.get(key, PackedVector3Array())
			var fresh := true
			for k in known:
				if k.dot(n) > 0.999:
					fresh = false
					break
			if fresh:
				known.append(n)
				seen[key] = known
				sums[key] = sums.get(key, Vector3.ZERO) + n
	for surface in surfaces:
		var arrays: Array = surface.arrays
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var tangents = arrays[Mesh.ARRAY_TANGENT]
		var skinned: bool = typeof(arrays[Mesh.ARRAY_BONES]) != TYPE_NIL and typeof(tangents) != TYPE_NIL
		var custom := PackedFloat32Array()
		custom.resize(points.size() * 4)
		for v in points.size():
			var welded: Vector3 = sums[points[v].snappedf(WELD)]
			welded = welded.normalized() if welded.length_squared() > 1e-8 else normals[v].normalized()
			var frame := 0.0
			if skinned:
				var n := normals[v].normalized()
				var t := Vector3(tangents[v * 4], tangents[v * 4 + 1], tangents[v * 4 + 2])
				t = t - n * n.dot(t)
				t = t.normalized() if t.length_squared() > 1e-8 else n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
				welded = Vector3(welded.dot(t), welded.dot(n.cross(t)), welded.dot(n))
				frame = 1.0
			custom[v * 4] = welded.x
			custom[v * 4 + 1] = welded.y
			custom[v * 4 + 2] = welded.z
			custom[v * 4 + 3] = frame
		arrays[Mesh.ARRAY_CUSTOM0] = custom
	return sums


static func keep(mesh: ArrayMesh, surfaces: Array[Dictionary], sums: Dictionary) -> void:
	var made := _hull_of(mesh, surfaces, sums)
	mesh.set_meta("ink_hull", made if made != null else false)


static func has_hull(mesh: Mesh) -> bool:
	return mesh.has_meta("ink_hull_of") or mesh.has_meta("ink_hull")


static func _hull_of(source: ArrayMesh, surfaces: Array[Dictionary], sums: Dictionary) -> ArrayMesh:
	var blend_count := source.get_blend_shape_count()
	var packed := false
	for i in source.get_surface_count():
		packed = packed or (source.surface_get_format(i) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES) != 0
	var out := ArrayMesh.new()
	out.resource_name = source.resource_name
	out.blend_shape_mode = source.blend_shape_mode
	for k in blend_count:
		out.add_blend_shape(source.get_blend_shape_name(k))
	for i in surfaces.size():
		var arrays: Array = surfaces[i].arrays
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var blend_shapes := _welded_blend_shapes(surfaces[i].blends, points, normals, sums)
		var flags := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) \
			| (source.surface_get_format(i) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, blend_shapes, surfaces[i].lods, flags)
		if out.get_surface_count() != i + 1:
			return null
		out.surface_set_name(i, source.surface_get_name(i))
		out.surface_set_material(i, source.surface_get_material(i))
	out.custom_aabb = source.custom_aabb
	if not packed:
		out.shadow_mesh = source.shadow_mesh
	if source.get_meta("bake_tangents_ok", false):
		out.set_meta("bake_tangents_ok", true)
	out.set_meta("ink_hull_of", source.get_instance_id())
	return out


static func _welded_blend_shapes(blend_shapes: Array, points: PackedVector3Array,
		normals: PackedVector3Array, sums: Dictionary) -> Array:
	if blend_shapes.is_empty():
		return blend_shapes
	var weld_groups := {}
	for v in points.size():
		var key := points[v].snappedf(WELD)
		var sum_n: Vector3 = sums.get(key, Vector3.ZERO)
		if sum_n.length_squared() <= 0.1:
			continue
		if normals[v].normalized().dot(sum_n.normalized()) <= 0.1:
			continue
		var bucket: PackedInt32Array = weld_groups.get(key, PackedInt32Array())
		bucket.append(v)
		weld_groups[key] = bucket
	for b in blend_shapes.size():
		var bs: Array = blend_shapes[b]
		var bs_verts = bs[Mesh.ARRAY_VERTEX]
		if not (bs_verts is PackedVector3Array):
			continue
		var verts: PackedVector3Array = bs_verts
		var changed := false
		for key in weld_groups:
			var bucket: PackedInt32Array = weld_groups[key]
			if bucket.size() <= 1:
				continue
			var first := verts[bucket[0]]
			var mismatch := false
			var avg := first
			for idx in range(1, bucket.size()):
				var cur := verts[bucket[idx]]
				if not cur.is_equal_approx(first):
					mismatch = true
				avg += cur
			if mismatch:
				avg /= float(bucket.size())
				for idx in bucket:
					verts[idx] = avg
				changed = true
		if changed:
			bs[Mesh.ARRAY_VERTEX] = verts
	return blend_shapes


static func _line(view: MeshInstance3D, surface: int, role: String, owned: Array) -> bool:
	var mat := view.get_active_material(surface)
	if mat == null:
		return false
	if mat.has_meta("ink_source") or (mat.next_pass != null and mat.next_pass.has_meta("ink_role")):
		return true
	if mat in owned or mat is ShaderMaterial:
		return _chain(mat, role, _cut_ink(mat, role) if _cutaway(mat) else ink(role))
	var twin := _twin(mat, role)
	if twin == null:
		return false
	if view.material_override == mat:
		view.material_override = twin
	else:
		view.set_surface_override_material(surface, twin)
	return true


static func _twin(mat: Material, role: String) -> Material:
	var key := "ink_twin_" + role
	var twin := mat.get_meta(key) as Material if mat.has_meta(key) else null
	if twin == null or twin.get_meta("ink_source", 0) != mat.get_instance_id() \
			or not (twin.next_pass == ink(role) or twin.next_pass == _lift(role)):
		twin = mat.duplicate() as Material
		for meta in twin.get_meta_list():
			if String(meta).begins_with("ink_twin_"):
				twin.remove_meta(meta)
		if not _chain(twin, role, ink(role)):
			return null
		twin.set_meta("ink_source", mat.get_instance_id())
		mat.set_meta(key, twin)
	return twin


static func _chain(mat: Material, role: String, line: ShaderMaterial) -> bool:
	var after := mat.next_pass
	if after == null:
		mat.next_pass = line
	elif after.has_meta("ink_role"):
		return true
	elif after == BakeLook.edge_lift() and line == ink(role):
		mat.next_pass = _lift(role)
	else:
		return false
	return true


static func _cutaway(mat: Material) -> bool:
	if not (mat is ShaderMaterial):
		return false
	var shader := (mat as ShaderMaterial).shader
	if shader == null:
		return false
	return EnemyModelKit.uses_sightline(shader) or shader == BallLooks.CUTAWAY_SHADER_RES or shader.code == BallLooks.CUTAWAY_SHADER


static func _cut_ink(mat: ShaderMaterial, role: String) -> ShaderMaterial:
	var line := ink(role).duplicate() as ShaderMaterial
	line.set_meta("ink_role", role)
	if EnemyModelKit.uses_sightline(mat.shader):
		if not _shaders.has("crowd"):
			var shader := Shader.new()
			shader.code = SHADER % [EnemyModelKit.SIGHT_UNIFORMS, "", EnemyModelKit.SIGHT_VERTEX, EnemyModelKit.SIGHT_FRAGMENT]
			_shaders["crowd"] = shader
		line.shader = _shaders["crowd"]
		line.set_shader_parameter("lens_fade", mat.get_shader_parameter("lens_fade"))
		return line
	line.shader = _shader_for(true)
	for key in CUT_PARAMETERS:
		var value = mat.get_shader_parameter(key)
		if value != null:
			line.set_shader_parameter(key, value)
	BallLooks.follow_rider(mat, line)
	return line


static func _shader_for(cut: bool) -> Shader:
	if not _shaders.has(cut):
		var shader := Shader.new()
		shader.code = SHADER % ([CUT_UNIFORMS, CUT_VERTEX_IN, CUT_VERTEX_OUT, CUT_FRAGMENT] if cut else ["", "", "", ""])
		_shaders[cut] = shader
	return _shaders[cut]


static func _lift(role: String) -> ShaderMaterial:
	if not _lifts.has(role):
		var copy := BakeLook.edge_lift().duplicate() as ShaderMaterial
		copy.next_pass = ink(role)
		copy.set_meta("ink_role", role)
		copy.set_meta("ink_lift", true)
		_lifts[role] = copy
	return _lifts[role]


static func _named_off(slot: String) -> bool:
	var low := slot.to_lower()
	for word in SKIP_NAMES:
		if low.contains(word):
			return true
	return false


static func _sheltered(view: Node, root: Node) -> bool:
	var node := view
	while node != null:
		for word in SKIP_NODES:
			if String(node.name).begins_with(word):
				return true
		if node == root:
			break
		if BallLooks.is_occupant_root(node):
			return true
		node = node.get_parent()
	return false


static func _lods(mesh: ArrayMesh, surface: int) -> Dictionary:
	var lods := {}
	var count := mesh.surface_get_array_len(surface)
	for lod in RenderingServer.mesh_get_surface(mesh.get_rid(), surface).get("lods", []):
		var data: PackedByteArray = lod.get("index_data", PackedByteArray())
		var indices := PackedInt32Array()
		if count > 65536:
			indices = data.to_int32_array()
		else:
			indices.resize(data.size() / 2)
			for i in indices.size():
				indices[i] = data.decode_u16(i * 2)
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
