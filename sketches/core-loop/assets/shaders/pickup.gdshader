shader_type spatial;
stencil_mode write, compare_always, 128;
render_mode diffuse_burley;

#include "res://assets/shaders/scrap_paint.gdshaderinc"

uniform vec4 glow_color : source_color;
uniform float face_energy = 0.06;
uniform float rim_energy = 1.25;
uniform float emission_ceiling = 1.35;
uniform float metal_boost = 0.32;
uniform float ink_strength = 0.86;
uniform float glint_strength = 0.28;
uniform float body_tone = 1.0;
uniform float flash_scale = 1.0;
#include "res://assets/shaders/loose_fade.gdshaderinc"
// A dropped piece's fall: INSTANCE_CUSTOM is where it burst, seen from where it lies along its own
// axes, and when. It tumbles on the way down and comes to lie flat.
// The same path as ScrapField._flight. A negative time marks a piece jumping to the ball.
uniform float fall_clock = 0.0;
// Bare metal while a piece lies about, the glow only on its way to the ball. No alpha, no change.
uniform vec4 worn_color : source_color = vec4(0.0);
// The metal on the darkest and the palest paint, and how much of the dark outline stays on it: a
// piece lying flat is seen nearly edge on, and without the glow the outline turns it black.
uniform float worn_dark = 0.6;
uniform float worn_pale = 1.7;
uniform float worn_ink = 0.2;
// The same metal in the air, before it has taken any dirt: its own colour on the pale paint, a dark
// but not black one in the joints. It fades into the worn look as the piece comes to rest.
uniform vec4 clean_color : source_color = vec4(0.0);
uniform float clean_dark = 0.28;
varying float worn;
varying float clean;

void vertex() {
	edges = CUSTOM0;
	height = UV2.x;
	worn = worn_color.a > 0.0 && INSTANCE_CUSTOM.w >= 0.0 ? 1.0 : 0.0;
	clean = 0.0;
	if (INSTANCE_CUSTOM.w > 0.0) {
		float u = clamp((fall_clock - INSTANCE_CUSTOM.w) / 0.5, 0.0, 1.0);
		clean = worn * (1.0 - smoothstep(0.8, 1.0, u));
		float left = (1.0 - u) * (1.0 - u);
		float v = u / 0.72;
		float w = (u - 0.72) / 0.28;
		float up = u < 0.72 ? INSTANCE_CUSTOM.y * (1.0 - v * v) + 4.0 * v * (1.0 - v) : 1.2 * w * (1.0 - w);
		float a = left * 9.0;
		mat2 tumble = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
		VERTEX.yz = tumble * VERTEX.yz;
		NORMAL.yz = tumble * NORMAL.yz;
		VERTEX += vec3(INSTANCE_CUSTOM.x * left, up, INSTANCE_CUSTOM.z * left);
	}
}

void fragment() {
	if (!IN_SHADOW_PASS && lens_cut(VERTEX, FRAGCOORD.xy)) { discard; }
	ALBEDO = COLOR.rgb;
	bool painted = enamel.a > 0.0;
	// Under its enamel a painted piece is the lying metal, laid or fallen.
	float bare = painted ? 1.0 : worn;
	// The pale paint takes the metal; the dark joints stay dark.
	ALBEDO = mix(ALBEDO, worn_color.rgb * mix(worn_dark, worn_pale, min(dot(COLOR.rgb, vec3(0.3, 0.6, 0.1)) * 1.5, 1.0)), bare);
	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	vec3 world_n = normalize((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float hemi = smoothstep(-0.6, 0.45, world_n.y);
	// Bold charcoal silhouette ink, cool machined-steel body depth, and underside grounding
	// separate steel cogs and mint scrap decisively against sunlit sandstone.
	float edge_ink = 1.0 - smoothstep(0.24, 0.56, facing);
	float inked = mix(1.0, worn_ink, bare);
	float direct_ink = clamp(edge_ink * ink_strength * 0.94, 0.0, 0.94) * inked;
	vec3 cool_tint = mix(vec3(1.0), vec3(0.84, 0.90, 0.96), clamp(metal_boost, 0.0, 1.0));
	// The body tone is for the glow look; bare metal has no glow to make up for it.
	vec3 base_col = ALBEDO * mix(body_tone, 1.0, worn) * cool_tint * mix(0.40, 1.04, hemi);
	float pale = min(dot(COLOR.rgb, vec3(0.3, 0.6, 0.1)) * 1.5, 1.0);
	if (painted) {
		base_col = scrap_steel(pale, UV) * mix(0.55, 1.04, hemi);
	}
	base_col = mix(base_col, clean_color.rgb * mix(clean_dark, 1.0, pale) * mix(0.75, 1.0, hemi), clean);
	float coat = 0.0;
	if (painted) {
		vec2 left = scrap_enamel(COLOR.rgb, UV);
		coat = left.x;
		base_col = mix(base_col, vec3(0.055, 0.027, 0.017), 0.75 * left.y);
		base_col = mix(base_col, enamel.rgb * mix(0.85, 1.08, scrap_grain(UV * 2.0 + 3.1)) * mix(0.5, 1.0, hemi) * (1.0 + 0.3 * clean), coat);
		// Lying only: the top keeps its metal, whatever the angle it is seen from.
		float lying = worn * (1.0 - clean);
		base_col *= 1.0 - foot_dark * lying * (1.0 - smoothstep(foot_high * 0.3, foot_high, height));
		direct_ink = max(direct_ink, edge_ink * flank_ink * lying * (1.0 - smoothstep(0.2, 0.7, world_n.y)));
	}
	ALBEDO = mix(base_col, vec3(0.045, 0.055, 0.052), direct_ink);
	AO = mix(mix(0.10, 0.6, bare), 1.0, hemi) * (1.0 - edge_ink * ink_strength * inked);
	AO_LIGHT_AFFECT = 0.96;
	vec3 glint_dir = normalize(vec3(0.36, 0.82, 0.44));
	vec3 half_vec = normalize(v + glint_dir);
	float spec_glint = pow(max(0.0, dot(n, half_vec)), 12.0) * glint_strength;
	ROUGHNESS = mix(0.36, 0.14, clamp(spec_glint * 3.0, 0.0, 1.0));
	METALLIC = mix(clamp(0.32 + metal_boost * (1.0 - facing * 0.30), 0.0, 0.86), 0.3, bare);
	if (painted) {
		// Glazed, where the enamel holds.
		ROUGHNESS = mix(0.5, 0.28, coat);
		METALLIC *= 1.0 - coat;
	}
	SPECULAR = 0.82;
	float rim = pow(1.0 - facing, 1.55) + smoothstep(0.36, 0.84, 1.0 - facing) * 0.72;
	float pulse = 0.9 + 0.1 * sin(TIME * 2.0);
	float flare = (rim_energy * rim + spec_glint) * mix(0.55, 1.0, clamp(flash_scale, 0.0, 1.0));
	EMISSION = glow_color.rgb * min(face_energy + flare * pulse, emission_ceiling) * (1.0 - bare);
	EMISSION += worn_color.rgb * spec_glint * 0.25 * bare;
	if (painted) {
		EMISSION += base_col * painted_lift;
		// The shine of a laid piece sits on its paint, never on the steel.
		float shine = painted_shine * (0.6 + 0.4 * min(rim, 1.0)) * pulse * mix(0.55, 1.0, clamp(flash_scale, 0.0, 1.0));
		EMISSION += glow_color.rgb * coat * (1.0 - worn) * shine;
	}
}
