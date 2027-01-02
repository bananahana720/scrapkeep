extends RefCounted

const PaintCopy := preload("res://src/core/paint_copy.gd")
const WornPaint := preload("res://src/core/worn_paint.gd")
const Palette := preload("res://src/core/palette.gd")
const DIGITS := preload("res://assets/textures/surfaces/worn_digits.webp")

# Inside the chase arm, dissolve foreground armour before it fills the lens.
# Tall articulated parts can cross the sight line farther down the arm.
const LENS_FADE := Vector2(2.75, 4.5)
const SIGHT_BALL := &"horde_sight_ball"
const CLEAR_EFFECTS := &"horde_clear_effects"
const FLEET_ENAMEL := {
	"mag_trapper": 0.31, "jolt_layer": 0.27, "hooker": 0.35, "ramp_flipper": 0.37,
	"boom_tender": 0.29, "foreman": 0.33, "dispatcher": 0.30,
}

static var _parts: Dictionary = {}
static var _named: Dictionary = {}
static var _slots: Dictionary = {}
static var _rigs: Dictionary = {}
static var _sockets: Dictionary = {}
static var _warned: Dictionary = {}
static var _meshes: Dictionary = {}
static var _opened: Dictionary = {}
static var _opened_shaders: Dictionary = {}
static var _archetype_mats: Dictionary = {}
static var _shared_painted: Dictionary = {}
static var _shared_charcoal: StandardMaterial3D
static var _archetype_shader_base: Shader
static var single_pass_outline_enabled := true
static var _sight_ball := Vector4.ZERO
static var _sight_held := false
static var _clear_effects := false

# The optional second ink pass must open the same pixels as its painted hull.
const SIGHT_UNIFORMS := """uniform vec2 lens_fade;
global uniform vec4 horde_sight_ball;
global uniform bool horde_clear_effects;
uniform bool loose_scrap = false;
uniform float surface_opacity = 1.0;
// How much stays of a machine that goes near the lens, and whether it is about to strike.
instance uniform vec2 near_kept : instance_index(8) = vec2(1.0, 0.0);
varying flat vec3 ball_view;"""
const SIGHT_VERTEX := "ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;"
const SIGHT_FRAGMENT := """float view_dist = length(VERTEX);
	float coverage = smoothstep(lens_fade.x, lens_fade.y, view_dist) * near_kept.x * surface_opacity;
	// Armour opens in front. Flying scrap also shows through the cage from behind.
	bool occludes = loose_scrap ? horde_clear_effects : VERTEX.z > ball_view.z;
	if (horde_sight_ball.w > 0.0 && occludes) {
		vec3 offset = VERTEX - ball_view;
		vec3 across = offset - VIEW * dot(offset, VIEW);
		float radius_sq = horde_sight_ball.w * horde_sight_ball.w;
		coverage = min(coverage, smoothstep(radius_sq, 2.25 * radius_sq, dot(across, across)));
	}
	// The light sees it whole: its shadow says that something stands there.
	if (coverage < 1.0 && !IN_SHADOW_PASS) {
		// A fixed screen-door pattern keeps the hull in the opaque pass.
		float threshold = fract(52.982 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		if (coverage <= threshold) {
			discard;
		}
	}"""

const _ARCHETYPE_SHADER_CODE := """shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
stencil_mode write, compare_always, 128;

uniform vec4 base_albedo : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform bool use_vertex_color = false;
uniform vec3 surface_glow = vec3(0.0);
uniform bool use_glow_mask = false;
uniform float glow_mask_adds = 0.0;
uniform sampler2D glow_mask : source_color, hint_default_white, filter_nearest;
uniform bool mask_reaction = false;
%s
uniform bool use_painted_tex = true;
uniform bool use_uv_atlas = false;
uniform bool use_own_uv = false;
uniform vec4 own_uv = vec4(1.0, 1.0, 0.0, 0.0);
uniform bool use_finish_rows = false;
uniform sampler2D finish_rows : hint_default_white, filter_nearest;
uniform sampler2D painted_tex : source_color, filter_linear_mipmap_anisotropic;
uniform float tex_scale = 0.5;
uniform float mat_roughness = 0.8;
uniform float mat_metallic = 0.0;
uniform float mat_specular = 0.5;
uniform bool single_pass_outline = false;
uniform vec4 ink_color : source_color = vec4(0.08, 0.09, 0.11, 1.0);
uniform float ink_rim_power = 2.6;
uniform float ink_fade_from = 48.0;
uniform float ink_fade_to = 70.0;

instance uniform vec4 inst_flash_albedo = vec4(1.0, 1.0, 0.85, 0.0);
// The place a hit struck, in the world, and how far round it the cream reaches. No reach paints all of it.
instance uniform vec4 inst_flash_spot : instance_index(10) = vec4(0.0);
instance uniform vec4 inst_emit_color = vec4(0.0, 0.0, 0.0, 0.0);
instance uniform float inst_emit_energy = 0.0;
// 0 is the paint as issued. Towards 1 it flakes off in patches down to worn steel,
// from the blow outwards and never more than about half of it.
instance uniform float inst_bare = 0.0;
// Where the blow landed, in the space of the mesh, and how far the flaking goes.
instance uniform vec4 inst_blow = vec4(0.0, 0.0, 0.0, 1.0);
instance uniform float inst_dim = 0.0;
// The old crew number under the paint: its middle in the space of the mesh and half its
// height, then the number itself and which axes of the mesh are sideways and up (1 to 6).
instance uniform vec4 inst_stencil : instance_index(9) = vec4(0.0);
instance uniform vec3 inst_number : instance_index(10) = vec3(0.0);
uniform sampler2D digits : filter_linear_mipmap_anisotropic, repeat_disable;

varying vec3 v_local_pos;
varying vec3 v_local_nrm;

vec3 mesh_axis(float code) {
	vec3 axis = vec3(0.0);
	int i = int(code + 0.5) - 1;
	axis[i < 3 ? i : i - 3] = i < 3 ? 1.0 : -1.0;
	return axis;
}

void vertex() {
	v_local_pos = VERTEX;
	v_local_nrm = NORMAL;
	%s
}

void fragment() {
	%s
	vec3 col = base_albedo.rgb;
	if (use_vertex_color) {
		col *= COLOR.rgb;
	}
	vec2 finish = vec2(1.0);
	if (use_uv_atlas) {
		ivec2 size = textureSize(painted_tex, 0);
		ivec2 at = clamp(ivec2(UV * vec2(size)), ivec2(0), size - ivec2(1));
		col *= texelFetch(painted_tex, at, 0).rgb;
		finish = texture(finish_rows, UV).gb;
	} else {
		if (use_finish_rows) {
			finish = texture(finish_rows, UV).gb;
		}
		if (use_own_uv) {
			col *= texture(painted_tex, UV * own_uv.xy + own_uv.zw).rgb;
		} else if (use_painted_tex) {
			vec3 w = abs(v_local_nrm);
			w = w / max(w.x + w.y + w.z, 0.0001);
			vec3 p = v_local_pos * tex_scale;
			vec3 sx = texture(painted_tex, p.yz).rgb;
			vec3 sy = texture(painted_tex, p.xz).rgb;
			vec3 sz = texture(painted_tex, p.xy).rgb;
			col *= (sx * w.x + sy * w.y + sz * w.z);
		}
	}
	float gone = 0.0;
	if (inst_bare > 0.0) {
		vec3 q = v_local_pos * 4.4;
		q += 0.6 * sin(q.yzx * 2.7);
		float flake = 0.5 + 0.2 * (sin(q.x * 1.7 + 2.0 * sin(q.y * 1.3)) + sin(q.z * 2.1 + 2.0 * sin(q.x * 1.1 + q.y)))
			+ 0.1 * sin(q.x * 7.3 + q.z * 5.1) * sin(q.y * 6.7 - q.z * 4.3);
		float away = min(1.0, distance(v_local_pos, inst_blow.xyz) / inst_blow.w);
		float loose = mix(0.68, 0.30, away) * smoothstep(0.0, 0.5, inst_bare * 2.0 - away * 1.5);
		gone = smoothstep(-0.015, 0.015, loose - flake);
		// Always darker than the paint around it. What is nearly black keeps its paint.
		float light = dot(col, vec3(0.30, 0.59, 0.11));
		gone *= smoothstep(0.03, 0.045, light);
		col = mix(col, clamp(light * 0.5, 0.024, 0.15) * vec3(1.32, 0.93, 0.68), gone);
		if (inst_stencil.w > 0.0) {
			vec3 side = mesh_axis(inst_number.y);
			vec3 up = mesh_axis(inst_number.z);
			float facing = dot(normalize(v_local_nrm), side);
			vec3 off = (v_local_pos - inst_stencil.xyz) / inst_stencil.w;
			vec2 spot = vec2(dot(off, cross(up, side * sign(facing))), dot(off, up));
			// The paint over it lets go in a ragged patch, and the patch is bare metal.
			float edge = max(abs(spot.x) - 1.45, abs(spot.y) - 1.15) + 0.22 * sin(spot.x * 5.1 + 2.0 * sin(spot.y * 3.7)) * sin(spot.y * 6.3 + spot.x);
			float bared = (1.0 - smoothstep(-0.03, 0.03, edge)) * step(0.5, abs(facing)) * smoothstep(0.35, 0.75, inst_bare);
			vec2 plate = vec2(spot.x / 2.4 + 0.5, spot.y * 0.5 + 0.5);
			float ink = 0.0;
			if (plate.x > 0.0 && plate.x < 1.0 && plate.y > 0.0 && plate.y < 1.0) {
				float place = floor(plate.x * 2.0);
				float digit = mod(floor(inst_number.x / (place < 1.0 ? 10.0 : 1.0)), 10.0);
				ink = smoothstep(0.35, 0.65, texture(digits, vec2((digit + fract(plate.x * 2.0)) / 10.0, 1.0 - plate.y)).r);
				ink *= 0.45 + 0.35 * flake;
			}
			gone = max(gone, bared);
			col = mix(col, mix(vec3(0.062, 0.044, 0.032), vec3(0.50, 0.44, 0.33), ink), bared);
		}
	}
	if (inst_dim > 0.0) {
		// Eyes and marks painted to look lit go out with the lamps: red and orange turn to cold slag.
		float hot = smoothstep(0.45, 0.8, (col.r - col.b) / max(col.r, 0.001)) * smoothstep(0.10, 0.28, col.r);
		col = mix(col, vec3(0.035, 0.033, 0.034) + 0.10 * dot(col, vec3(0.30, 0.59, 0.11)), hot * inst_dim * 0.94);
		// And nothing on it is bright any more: a white eye that is not lit is a grey one.
		col *= mix(1.0, min(1.0, 0.16 / max(dot(col, vec3(0.30, 0.59, 0.11)), 0.001)), inst_dim);
	}
	float reaction = mask_reaction ? COLOR.a : 1.0;
	float struck = 1.0;
	if (inst_flash_spot.w > 0.0) {
		vec3 at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		struck = 1.0 - smoothstep(inst_flash_spot.w * 0.7, inst_flash_spot.w, distance(at, inst_flash_spot.xyz));
	}
	col = mix(col, inst_flash_albedo.rgb, clamp(inst_flash_albedo.a, 0.0, 1.0) * reaction * struck);
	if (single_pass_outline) {
		float dist_fade = 1.0 - smoothstep(ink_fade_from, ink_fade_to, view_dist);
		float ndv = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
		float contour = smoothstep(0.45, 0.78, pow(1.0 - ndv, ink_rim_power)) * dist_fade * (1.0 - 0.8 * gone);
		col = mix(col, ink_color.rgb, contour * 0.92);
	}
	ALBEDO = col;
	// Only the visor warns. A strike also catches the dimly reflective armour.
	float light_mask = inst_flash_albedo.a > 0.0 ? reaction : step(0.5, reaction);
	vec3 glow = surface_glow;
	if (use_glow_mask) {
		vec3 lit = texture(glow_mask, UV).rgb;
		glow = glow_mask_adds > 0.0 ? glow + lit * glow_mask_adds : glow * lit;
	}
	EMISSION = (glow + inst_emit_color.rgb * (inst_emit_energy * light_mask * struck)) * (1.0 - inst_dim);
	ROUGHNESS = mat_roughness * finish.x;
	// Old dull metal takes light from the sky, so a wreck never turns into a black lump.
	METALLIC = mat_metallic * finish.y * (1.0 - 0.85 * gone);
	SPECULAR = mat_specular;
}
"""


static func reset_for_tests() -> void:
	_sight_ball = Vector4.ZERO
	_sight_held = false
	_clear_effects = false
	RenderingServer.global_shader_parameter_set(CLEAR_EFFECTS, false)
	RenderingServer.global_shader_parameter_set(SIGHT_BALL, _sight_ball)
	_parts.clear()
	_named.clear()
	_slots.clear()
	_rigs.clear()
	_sockets.clear()
	_warned.clear()
	_meshes.clear()
	_opened.clear()
	_opened_shaders.clear()
	_archetype_mats.clear()
	_shared_painted.clear()
	_shared_charcoal = null
	_archetype_shader_base = null
	single_pass_outline_enabled = true


static func cached_mesh(key: String, builder: Callable) -> ArrayMesh:
	if _meshes.has(key):
		return _meshes[key] as ArrayMesh
	var mesh: ArrayMesh = builder.call()
	if mesh != null:
		_meshes[key] = mesh
	return mesh


static func dress_painted(mat: StandardMaterial3D, tile := 1.6, triplanar := true) -> StandardMaterial3D:
	mat.albedo_texture = Palette.painted_texture()
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if triplanar:
		_coat(mat, maxf(0.1, tile))
	return mat


static func _coat(mat: StandardMaterial3D, metres: float) -> void:
	# A lamp or a warning mark never wears: it would be read late. Smooth paint stays smooth.
	if mat.normal_enabled and not mat.emission_enabled and mat.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED:
		Palette.machine_grain(mat, metres)
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE / metres


# A finer grain of plate than dress_painted, for the small machines.
static func dress_plate(mat: StandardMaterial3D) -> StandardMaterial3D:
	mat.albedo_texture = Palette.painted_texture()
	_coat(mat, 1.4)
	return mat


static func enamel_trim(paint: StandardMaterial3D, tint: Color) -> void:
	paint.emission_enabled = true
	paint.emission = tint
	paint.emission_energy_multiplier = 0.32
	edge_light(paint)


# A light along its edges, and none of its own: a hit's flash ends with every glow on this paint switched off.
static func edge_light(paint: StandardMaterial3D) -> void:
	paint.rim_enabled = true
	paint.rim = 0.7


static func dress_enamel(kind: String, paint: StandardMaterial3D) -> void:
	if paint == null or not FLEET_ENAMEL.has(kind):
		return
	paint.roughness = FLEET_ENAMEL[kind]
	paint.metallic = 0.28
	paint.metallic_specular = 0.72
	paint.rim_enabled = true
	paint.rim = 0.64
	paint.rim_tint = 0.54


static func painted_material(metallic := 0.0, roughness := -1.0) -> StandardMaterial3D:
	var painted := Palette.solid(Color.WHITE)
	Palette.machine_grain(painted)
	painted.vertex_color_use_as_albedo = true
	if metallic != 0.0:
		painted.metallic = metallic
	if roughness >= 0.0:
		painted.roughness = roughness
	return painted


static func shared_painted_material(metallic := 0.0, roughness := -1.0) -> Material:
	var key := "%.3f:%.3f" % [metallic, roughness]
	if _shared_painted.has(key) and is_instance_valid(_shared_painted[key]):
		return _shared_painted[key] as StandardMaterial3D
	var mat := painted_material(metallic, roughness)
	_shared_painted[key] = mat
	return mat


static func _archetype_shader() -> Shader:
	if _archetype_shader_base == null:
		_archetype_shader_base = Shader.new()
		_archetype_shader_base.code = _ARCHETYPE_SHADER_CODE % [SIGHT_UNIFORMS, SIGHT_VERTEX, SIGHT_FRAGMENT]
	return _archetype_shader_base


static func uses_sightline(shader: Shader) -> bool:
	return shader != null and (shader == _archetype_shader_base or shader == WornPaint.SHADER or shader.code.contains("elite_attachment_sightline"))


# A second pass, such as an ink line or a worn edge, for a body that is open round the ball.
# It draws the same everywhere but in the hole.
static func opened_pass(own: Material) -> Material:
	var pass_paint := own as ShaderMaterial
	if pass_paint == null or pass_paint.shader == null:
		return null
	var key := pass_paint.get_instance_id()
	if _opened.has(key) and _opened[key][0] == pass_paint:
		return _opened[key][1]
	var cut := PaintCopy.of(pass_paint) as ShaderMaterial
	cut.shader = _opened_shader(pass_paint.shader)
	cut.set_shader_parameter("lens_fade", LENS_FADE)
	cut.next_pass = opened_pass(pass_paint.next_pass)
	_opened[key] = [pass_paint, cut]
	return cut


static func _opened_shader(own: Shader) -> Shader:
	if own.code.contains("horde_sight_ball"):
		return own
	if not _opened_shaders.has(own):
		var shader := Shader.new()
		shader.code = own.code.replace("void vertex() {", SIGHT_UNIFORMS + "\nvoid vertex() {\n" + SIGHT_VERTEX) \
			.replace("void fragment() {", "void fragment() {\n{\n" + SIGHT_FRAGMENT + "\n}")
		_opened_shaders[own] = shader
	return _opened_shaders[own]


static func ball_silhouette() -> Vector4:
	return _sight_ball


# The see-through is one global, so a view of its own scene (the ending's pictures) would be opened
# round a ball that is not in it. Held, nothing opens until it is released.
static func hold_silhouette(held: bool) -> void:
	_sight_held = held
	if held:
		set_ball_silhouette(Vector3.ZERO, 0.0)


static func set_ball_silhouette(at: Vector3, radius: float, crowded := false) -> void:
	if crowded != _clear_effects:
		_clear_effects = crowded
		RenderingServer.global_shader_parameter_set(CLEAR_EFFECTS, crowded)
	var ball := Vector4.ZERO if _sight_held else Vector4(at.x, at.y, at.z, radius)
	if ball == _sight_ball:
		return
	# Every hull and ink pass reads the same buffer, including ones created later this frame.
	_sight_ball = ball
	RenderingServer.global_shader_parameter_set(SIGHT_BALL, ball)


static func fade_at_lens(paint: BaseMaterial3D, clearance := 0.0) -> void:
	paint.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
	paint.distance_fade_min_distance = LENS_FADE.x + clearance
	paint.distance_fade_max_distance = LENS_FADE.y + clearance


static func shared_archetype_material(key: String, opts := {}) -> ShaderMaterial:
	var single_pass := bool(opts.get("single_pass_outline", single_pass_outline_enabled))
	var full_key := "%s|sp=%s" % [key, str(single_pass)]
	if _archetype_mats.has(full_key) and is_instance_valid(_archetype_mats[full_key]):
		return _archetype_mats[full_key] as ShaderMaterial
	var mat := ShaderMaterial.new()
	mat.shader = _archetype_shader()
	mat.resource_name = "arch_" + key
	mat.set_shader_parameter("lens_fade", LENS_FADE)
	mat.set_shader_parameter("base_albedo", opts.get("albedo", Color.WHITE))
	mat.set_shader_parameter("use_vertex_color", bool(opts.get("use_vertex_color", false)))
	mat.set_shader_parameter("mask_reaction", bool(opts.get("mask_reaction", false)))
	mat.set_shader_parameter("loose_scrap", bool(opts.get("loose_scrap", false)))
	mat.set_shader_parameter("use_painted_tex", bool(opts.get("use_painted_tex", true)))
	var has_finish_rows := bool(opts.get("use_finish_rows", false))
	mat.set_shader_parameter("use_finish_rows", has_finish_rows)
	if has_finish_rows and opts.has("finish_rows"):
		mat.set_shader_parameter("finish_rows", opts["finish_rows"])
	mat.set_shader_parameter("use_uv_atlas", opts.has("atlas"))
	mat.set_shader_parameter("digits", DIGITS)
	mat.set_shader_parameter("painted_tex", opts.get("atlas", Palette.painted_texture()))
	mat.set_shader_parameter("tex_scale", float(opts.get("tex_scale", 0.5)))
	mat.set_shader_parameter("mat_roughness", float(opts.get("roughness", 0.8)))
	mat.set_shader_parameter("mat_metallic", float(opts.get("metallic", 0.0)))
	mat.set_shader_parameter("mat_specular", float(opts.get("specular", 0.5)))
	mat.set_shader_parameter("single_pass_outline", single_pass)
	mat.set_shader_parameter("ink_fade_from", float(opts.get("ink_fade_from", 48.0)))
	mat.set_shader_parameter("ink_fade_to", float(opts.get("ink_fade_to", 70.0)))
	if single_pass or bool(opts.get("no_ink", false)):
		mat.set_meta("no_ink", true)
	_archetype_mats[full_key] = mat
	return mat


# What glows while the machine does nothing. It is kept with the part, because to read it back waits for the drawing.
const REST_GLOW := &"rest_glow"
static func glow_at_rest(view: GeometryInstance3D, color: Color, energy: float) -> void:
	view.set_meta(REST_GLOW, {"color": color, "energy": energy})
	view.set_instance_shader_parameter(&"inst_emit_color", color)
	view.set_instance_shader_parameter(&"inst_emit_energy", energy)


# The same finish in the shared shader, where paint can flake, eyes can fade and
# whatever hides the ball is cut away. What has a shader already keeps its own.
static func wear(view: GeometryInstance3D) -> void:
	if view.material_override != null:
		view.material_override = _wearable(view.material_override)
	elif view is MeshInstance3D and view.mesh != null:
		for surface in view.mesh.get_surface_count():
			view.set_surface_override_material(surface, _wearable(view.get_active_material(surface)))
	elif view is MultiMeshInstance3D and view.multimesh != null and view.multimesh.mesh != null:
		view.material_override = _wearable(view.multimesh.mesh.surface_get_material(0))


# Two digits on the bared metal of a mesh, on both of its sides. Shows as the paint goes.
static func stencil(view: GeometryInstance3D, middle: Vector3, half_height: float, side: Vector3, up: Vector3, number: int) -> void:
	view.set_instance_shader_parameter(&"inst_stencil", Vector4(middle.x, middle.y, middle.z, half_height))
	view.set_instance_shader_parameter(&"inst_number", Vector3(number, _axis_code(side), _axis_code(up)))


static func _axis_code(way: Vector3) -> int:
	var axis := way.abs().max_axis_index()
	return axis + (1 if way[axis] > 0.0 else 4)


static func _wearable(mat: Material) -> Material:
	var plain := mat as StandardMaterial3D
	if plain == null or plain.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		return mat
	# What shone by itself is only its dark glass now.
	if plain.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
		return shared_archetype_material("worn|glass", {"albedo": Palette.CHARCOAL, "roughness": 0.3})
	var opts := {"albedo": plain.albedo_color, "use_vertex_color": plain.vertex_color_use_as_albedo, "metallic": plain.metallic, "roughness": plain.roughness}
	# Armour with pictures of its own keeps them: without them bare metal turns black.
	var own := ""
	if plain.albedo_texture != null and plain.albedo_texture != Palette.painted_texture() and not plain.uv1_triplanar:
		opts.atlas = plain.albedo_texture
		own = str(plain.albedo_texture.get_rid().get_id())
		if plain.metallic_texture != null:
			opts.use_finish_rows = true
			opts.finish_rows = plain.metallic_texture
	return shared_archetype_material("worn|%s|%s|%.2f|%.2f|%s" % [plain.albedo_color.to_html(false), plain.vertex_color_use_as_albedo, plain.metallic, plain.roughness, own], opts)


static func local_transform(node: Node, root_node: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var walk: Node = node
	while walk != null and walk != root_node:
		if walk is Node3D:
			xf = (walk as Node3D).transform * xf
		walk = walk.get_parent()
	return xf


static func _warn_once(key: String, message: String) -> void:
	if key in _warned:
		return
	_warned[key] = true
	push_warning(message)


static func _paint_mesh(source_mesh: Mesh, tag: String, default_flash := -1, finish := Callable(), shared_painted: Material = null) -> Dictionary:
	var mesh: Mesh = source_mesh.duplicate()
	var flash := default_flash
	var flashes: Array = []
	var painted := shared_painted if shared_painted != null else (shared_painted_material() if not finish.is_valid() else null)
	for i in mesh.get_surface_count():
		var surface_material := mesh.surface_get_material(i)
		if surface_material == null:
			_warn_once("mat:" + tag, "%s: surface has no material; using default finish" % tag)
		var slot := surface_material.resource_name if surface_material != null else ""
		if slot == "fleet_paint":
			flash = i
			flashes.append(i)
		var mat: Material = finish.call(slot) if finish.is_valid() else painted
		if single_pass_outline_enabled and mat != null and not mat.has_meta("no_ink"):
			mat.set_meta("no_ink", true)
		mesh.surface_set_material(i, mat)
	return {"mesh": mesh, "flash": flash, "flashes": flashes}


static func parts(path: String, tag: String, opts := {}) -> Array:
	var bake_parents := bool(opts.get("bake_parents", false))
	var default_flash := int(opts.get("default_flash", -1))
	var finish: Callable = opts.get("finish", Callable())
	var cache_key := "%s|%s|%d|%s" % [path, str(bake_parents), default_flash, String(opts.get("cache_tag", ""))]
	if bool(opts.get("cache", true)) and _parts.has(cache_key):
		return _parts[cache_key]
	if not ResourceLoader.exists(path):
		return []
	var packed := load(path) as PackedScene
	if packed == null:
		return []
	var out: Array = []
	var scene := packed.instantiate()
	var shared_painted := shared_painted_material() if not finish.is_valid() else null
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var painted := _paint_mesh(mi.mesh, tag, default_flash, finish, shared_painted)
		var xform := local_transform(mi, scene) if bake_parents else mi.transform
		out.append({"name": mi.name, "mesh": painted["mesh"], "xform": xform,
			"flash": painted["flash"], "flashes": painted["flashes"], "skin": mi.skin})
	scene.free()
	if bool(opts.get("cache", true)) and not out.is_empty():
		_parts[cache_key] = out
	return out


static func named_parts(path: String, tag: String, spec: Dictionary) -> Dictionary:
	var cache_key := "named|" + path
	if _named.has(cache_key):
		return _named[cache_key]
	if not ResourceLoader.exists(path):
		return {}
	var packed := load(path) as PackedScene
	if packed == null:
		return {}
	var scene := packed.instantiate()
	var painted := shared_painted_material()
	var body_name := String(spec.get("body", ""))
	var default_flash := int(spec.get("default_flash", 0))
	var out := {}
	var body_node := scene.find_child(body_name, true, false) as MeshInstance3D
	var body_painted := _paint_mesh(body_node.mesh, tag, default_flash, Callable(), painted)
	var flash := int(body_painted["flash"])
	if bool(spec.get("require_flash", false)) and flash < 0:
		scene.free()
		_warn_once("flash:" + tag, String(spec.get("missing_flash_warn", "%s: fleet_paint missing" % tag)))
		return {}
	out["body"] = body_painted["mesh"]
	out["flash"] = flash
	var extras: Dictionary = spec.get("extras", {})
	for key in extras:
		var node := scene.find_child(String(extras[key]), true, false) as MeshInstance3D
		var mesh: Mesh = node.mesh.duplicate()
		for i in mesh.get_surface_count():
			mesh.surface_set_material(i, painted)
		out[key] = mesh
		if bool(spec.get("transforms", false)):
			out[String(key) + "_transform"] = node.transform
	scene.free()
	_named[cache_key] = out
	return out


static func slot_meshes(path: String, tag: String, spec: Dictionary) -> Dictionary:
	var cache_key := "slots|" + path
	if _slots.has(cache_key):
		return _slots[cache_key]
	if not ResourceLoader.exists(path):
		return {}
	var packed := load(path) as PackedScene
	if packed == null:
		return {}
	var scene := packed.instantiate()
	if _shared_charcoal == null:
		_shared_charcoal = dress_painted(Palette.solid(Palette.CHARCOAL))
	var charcoal := _shared_charcoal
	var painted := shared_painted_material()
	var accent: Material = spec["accent"]
	var flash := 0
	var meshes := {}
	var paint_indices := {}
	var track_paint: Array = spec.get("track_paint", [])
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (node as MeshInstance3D).mesh.duplicate()
		for i in mesh.get_surface_count():
			var surface_material := mesh.surface_get_material(i)
			if surface_material == null:
				_warn_once("mat:" + tag, "%s: surface has no material; using default finish" % tag)
			var slot := surface_material.resource_name if surface_material != null else ""
			if slot == "fleet_paint":
				flash = i
			elif slot == "paint" and node.name in track_paint:
				paint_indices[node.name] = i
			mesh.surface_set_material(i, accent if slot == "class_accent" else (painted if slot == "paint" else charcoal))
		meshes[node.name] = mesh
	var positions := {}
	for node_name in spec.get("positions", []):
		var found := scene.find_child(String(node_name), true, false) as Node3D
		if found != null:
			positions[String(node_name)] = found.position
	scene.free()
	var out := {"meshes": meshes, "flash": flash, "paint_indices": paint_indices, "positions": positions}
	_slots[cache_key] = out
	return out


static func rigged_parts(path: String, tag: String, opts := {}) -> Dictionary:
	var cache_key := "rigs|" + path
	if _rigs.has(cache_key):
		return _rigs[cache_key]
	if not ResourceLoader.exists(path):
		return {}
	var packed := load(path) as PackedScene
	if packed == null:
		return {}
	var scene := packed.instantiate()
	var rig := scene.find_child("Skeleton3D", true, false) as Skeleton3D
	if rig == null:
		scene.free()
		return {}
	var req_mesh := String(opts.get("require_mesh", ""))
	if req_mesh != "":
		var required := scene.find_child(req_mesh, true, false) as MeshInstance3D
		if required == null or required.mesh == null:
			scene.free()
			_warn_once("req:" + tag, String(opts.get("missing_mesh_warn", "%s: %s missing" % [tag, req_mesh])))
			return {}
	var bake_parents := bool(opts.get("bake_parents", false))
	var shared_painted := shared_painted_material()
	var meshes := []
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var painted := _paint_mesh(mi.mesh, tag, -1, Callable(), shared_painted)
		var xform := local_transform(mi, scene) if bake_parents else mi.transform
		meshes.append({"name": mi.name, "mesh": painted["mesh"], "xform": xform,
			"flash": painted["flash"], "flashes": painted["flashes"], "skin": mi.skin})
	if bake_parents:
		rig.transform = local_transform(rig, scene)
	for child in rig.get_children():
		child.free()
	rig.get_parent().remove_child(rig)
	var packed_rig := PackedScene.new()
	packed_rig.pack(rig)
	rig.free()
	scene.free()
	var out := {"rig": packed_rig, "meshes": meshes}
	_rigs[cache_key] = out
	return out


static func parts_with_sockets(path: String, tag: String, socket_names: Array, opts := {}) -> Dictionary:
	var cache_key := "sockets|" + path
	if _sockets.has(cache_key):
		return _sockets[cache_key]
	if not ResourceLoader.exists(path):
		return {}
	var packed := load(path) as PackedScene
	if packed == null:
		return {}
	var scene := packed.instantiate()
	var finish: Callable = opts.get("finish", Callable())
	var shared_painted := shared_painted_material() if not finish.is_valid() else null
	var meshes := []
	var sockets := {}
	for node in scene.find_children("*", "Node3D", true, false):
		var at := local_transform(node, scene)
		if node is MeshInstance3D:
			var painted := _paint_mesh((node as MeshInstance3D).mesh, tag, -1, finish, shared_painted)
			meshes.append({"name": String(node.name), "mesh": painted["mesh"], "xform": at, "flash": painted["flash"]})
		elif String(node.name) in socket_names:
			sockets[String(node.name)] = at.origin
	scene.free()
	var out := {"meshes": meshes, "sockets": sockets}
	_sockets[cache_key] = out
	return out
