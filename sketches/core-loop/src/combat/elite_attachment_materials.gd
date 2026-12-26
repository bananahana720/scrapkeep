extends RefCounted

# Shared PBR material cache for bolted elite attachments (max 3 surfaces per mesh).
# Every material reuses textures already shipped under assets/textures/pbr/ and shares
# EnemyModelKit's sightline cutaway so the ball stays visible when rolling behind an elite.
# Tuned middle-ground values so each material reads unmistakably up close, stays lighter
# than dark machine hulls (~0.1) at 25 m, never clips white, and carries zero glow,
# zero ink outlines, zero signal red (#ff3420) and zero player orange.
# Target finished surface values: stone ~0.50, iron ~0.35, brass ~0.40, wood ~0.40.

const Palette := preload("res://src/core/palette.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")

const SLOTS := {
	# Bare scraped iron: cooler and darker than stone (~0.35), light only on worn edges.
	"ea_iron": {
		"albedo": "res://assets/textures/riveted-gyro-metal.webp",
		"normal": "res://assets/textures/pbr/nb3_riveted_gyro_metal_normal.png",
		"roughness_tex": "res://assets/textures/pbr/nb3_riveted_gyro_metal_roughness.png",
		"tint": Color("7d8893"),
		"metallic": 0.56,
		"roughness": 0.48,
		"normal_scale": 0.78,
		"desat": 0.90,
		"edge_lift": 0.14,
	},
	# Dark iron straps on Shell (contrasts sharply against mid grey-beige limestone).
	"ea_iron_dark": {
		"albedo": "res://assets/textures/pbr/nb3_w2_quarry_iron_albedo.png",
		"normal": "res://assets/textures/pbr/nb3_w2_quarry_iron_normal.png",
		"roughness_tex": "res://assets/textures/pbr/nb3_w2_quarry_iron_roughness.png",
		"tint": Color("3c4147"),
		"metallic": 0.50,
		"roughness": 0.66,
		"normal_scale": 0.75,
		"desat": 0.92,
		"edge_lift": 0.05,
	},
	# Plain worn dull yellow-ochre brass (~0.40, neutral steel grain + bronze normals, zero orange).
	"ea_brass": {
		"albedo": "res://assets/textures/riveted-gyro-metal.webp",
		"normal": "res://assets/textures/pbr/w3_cast_bronze_normal.png",
		"roughness_tex": "res://assets/textures/pbr/w3_cast_bronze_roughness.png",
		"tint": Color("a29256"),
		"metallic": 0.54,
		"roughness": 0.44,
		"normal_scale": 0.68,
		"desat": 0.95,
		"edge_lift": 0.08,
	},
	# Mid grey-beige limestone (~0.50) with visible joints & crevice grime.
	"ea_stone": {
		"albedo": "res://assets/textures/pbr/w1_concrete_albedo.png",
		"normal": "res://assets/textures/pbr/w1_concrete_normal.png",
		"roughness_tex": "res://assets/textures/pbr/w1_concrete_roughness.png",
		"tint": Color("d6d1c4"),
		"metallic": 0.02,
		"roughness": 0.90,
		"normal_scale": 0.90,
		"desat": 0.65,
		"edge_lift": 0.02,
	},
	# Weathered mid-brown timber (~0.40, dull neutral wood grain, zero orange-red).
	"ea_wood": {
		"albedo": "res://assets/textures/pbr/w3_ash_beam_albedo.png",
		"normal": "res://assets/textures/pbr/w3_ash_beam_normal.png",
		"roughness_tex": "res://assets/textures/pbr/w3_ash_beam_roughness.png",
		"tint": Color("947c5d"),
		"metallic": 0.0,
		"roughness": 0.86,
		"normal_scale": 0.78,
		"desat": 0.42,
		"edge_lift": 0.0,
	},
	# Weathered tan-cream sailcloth (never clips white).
	"ea_canvas": {
		"albedo": "res://assets/textures/pbr/nb3_w3_sailcloth_canopy_albedo.png",
		"normal": "res://assets/textures/pbr/nb3_w3_sailcloth_canopy_normal.png",
		"roughness_tex": "res://assets/textures/pbr/nb3_w3_sailcloth_canopy_roughness.png",
		"tint": Color("b8b09c"),
		"metallic": 0.0,
		"roughness": 0.92,
		"normal_scale": 0.60,
		"desat": 0.45,
		"edge_lift": 0.0,
	},
	# Dull hemp mooring rope (zero orange, never white).
	"ea_rope": {
		"albedo": "res://assets/textures/pbr/w1_mooring_rope_albedo.png",
		"normal": "res://assets/textures/pbr/w1_mooring_rope_normal.png",
		"roughness_tex": "res://assets/textures/pbr/w1_mooring_rope_roughness.png",
		"tint": Color("ab9c78"),
		"metallic": 0.0,
		"roughness": 0.95,
		"normal_scale": 0.85,
		"desat": 0.58,
		"edge_lift": 0.0,
	},
	# Porcelain on Arc Fence — the only nearly white surface.
	"ea_ceramic": {
		"albedo": "res://assets/textures/ancient-enamel-ceramic.webp",
		"normal": "res://assets/textures/pbr/nb3_ancient_enamel_ceramic_normal.png",
		"roughness_tex": "res://assets/textures/pbr/nb3_ancient_enamel_ceramic_roughness.png",
		"tint": Color("dee0d9"),
		"metallic": 0.04,
		"roughness": 0.36,
		"normal_scale": 0.42,
		"desat": 0.45,
		"edge_lift": 0.04,
	},
	# Dull chipped workshop teal accent (never red or orange).
	"ea_paint_teal": {
		"albedo": "res://assets/textures/pbr/w1_teal_paint_albedo.png",
		"normal": "res://assets/textures/pbr/w1_teal_paint_normal.png",
		"roughness_tex": "res://assets/textures/pbr/w1_teal_paint_roughness.png",
		"tint": Color("7da5a1"),
		"metallic": 0.10,
		"roughness": 0.70,
		"normal_scale": 0.58,
		"desat": 0.25,
		"edge_lift": 0.03,
	},
	# Enamel blue of the mark every elite wears: neither danger, goal, usable nor the player's own teal.
	"ea_paint_blue": {
		"albedo": "res://assets/textures/ancient-enamel-ceramic.webp",
		"normal": "res://assets/textures/pbr/nb3_ancient_enamel_ceramic_normal.png",
		"roughness_tex": "res://assets/textures/pbr/nb3_ancient_enamel_ceramic_roughness.png",
		"tint": Palette.COBALT,
		"metallic": 0.04,
		"roughness": 0.55,
		"normal_scale": 0.42,
		"desat": 1.0,
		"edge_lift": 0.04,
	},
	# Worn steel of the same mark's edges: paint rubbed off, light enough to draw the points on dark rock and in the evening.
	"ea_steel_worn": {
		"albedo": "res://assets/textures/ancient-enamel-ceramic.webp",
		"normal": "res://assets/textures/pbr/nb3_riveted_gyro_metal_normal.png",
		"roughness_tex": "res://assets/textures/pbr/nb3_riveted_gyro_metal_roughness.png",
		"tint": Color("c3ccd4"),
		"metallic": 0.15,
		"roughness": 0.60,
		"normal_scale": 0.60,
		"desat": 1.0,
		"edge_lift": 0.10,
	},
	# Dull weathered grey-brown salvage plate (zero rust orange-red).
	"ea_paint_plate": {
		"albedo": "res://assets/textures/rusted-salvaged-plate-worn.webp",
		"normal": "res://assets/textures/pbr/nb3_rusted_salvaged_plate_worn_normal.png",
		"roughness_tex": "res://assets/textures/pbr/nb3_rusted_salvaged_plate_worn_roughness.png",
		"tint": Color("82786c"),
		"metallic": 0.26,
		"roughness": 0.74,
		"normal_scale": 0.68,
		"desat": 0.85,
		"edge_lift": 0.05,
	},
}

const _SHADER_CODE := """shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// elite_attachment_sightline
uniform vec4 tint_color : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D rough_tex : hint_roughness_r, filter_linear_mipmap_anisotropic;
uniform float mat_roughness = 0.7;
uniform float mat_metallic = 0.0;
uniform float mat_normal_scale = 0.7;
uniform float mat_desat = 0.0;
uniform float mat_edge_lift = 0.0;
uniform float uv_scale = 1.0;
%s

void vertex() {
	%s
}

void fragment() {
	%s
	vec2 uv = UV * uv_scale;
	vec3 tex = texture(albedo_tex, uv).rgb;
	float tex_l = dot(tex, vec3(0.2126, 0.7152, 0.0722));
	tex = mix(tex, vec3(tex_l), mat_desat);
	// Dirt and shadow inside mortar joints & bolt recesses keep materials tactile up close.
	float ao = mix(0.62, 1.0, clamp(dot(COLOR.rgb, vec3(0.30, 0.59, 0.11)), 0.0, 1.0));
	// Tight Fresnel highlight on worn metal edges only (non-emissive, zero outline).
	float ndv = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	float edge = pow(1.0 - ndv, 3.6) * mat_edge_lift;
	ALBEDO = clamp(tint_color.rgb * tex * ao + vec3(edge), 0.0, 1.0);
	NORMAL_MAP = texture(normal_tex, uv).rgb;
	NORMAL_MAP_DEPTH = mat_normal_scale;
	ROUGHNESS = clamp(texture(rough_tex, uv).r * mat_roughness, 0.30, 0.96);
	METALLIC = mat_metallic;
	SPECULAR = 0.45;
}
"""

static var _shader: Shader
static var _materials: Dictionary = {}


static func reset_for_tests() -> void:
	_materials.clear()
	_shader = null


static func shader() -> Shader:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = _SHADER_CODE % [
			EnemyModelKit.SIGHT_UNIFORMS,
			EnemyModelKit.SIGHT_VERTEX,
			EnemyModelKit.SIGHT_FRAGMENT,
		]
	return _shader


static func material_for(slot: String) -> Material:
	if _materials.has(slot) and is_instance_valid(_materials[slot]):
		return _materials[slot] as ShaderMaterial
	var key := slot if SLOTS.has(slot) else "ea_iron"
	var spec: Dictionary = SLOTS[key]
	var mat := ShaderMaterial.new()
	mat.shader = shader()
	mat.resource_name = key
	mat.set_shader_parameter("lens_fade", EnemyModelKit.LENS_FADE)
	mat.set_shader_parameter("tint_color", spec.tint)
	mat.set_shader_parameter("mat_metallic", float(spec.metallic))
	mat.set_shader_parameter("mat_roughness", float(spec.roughness))
	mat.set_shader_parameter("mat_normal_scale", float(spec.normal_scale))
	mat.set_shader_parameter("mat_desat", float(spec.get("desat", 0.0)))
	mat.set_shader_parameter("mat_edge_lift", float(spec.get("edge_lift", 0.0)))
	var alb := load(String(spec.albedo)) as Texture2D
	if alb != null:
		mat.set_shader_parameter("albedo_tex", alb)
	var nrm := load(String(spec.normal)) as Texture2D
	if nrm != null:
		mat.set_shader_parameter("normal_tex", nrm)
	var rgh := load(String(spec.roughness_tex)) as Texture2D
	if rgh != null:
		mat.set_shader_parameter("rough_tex", rgh)
	mat.set_meta("no_ink", true)
	_materials[key] = mat
	return mat


static func all_materials() -> Array[Material]:
	var out: Array[Material] = []
	for slot: String in SLOTS:
		out.append(material_for(slot))
	return out
