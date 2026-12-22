shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley, specular_schlick_ggx;

// 2010 custom-vinyl Fleet finish (SIGHT-PERSONA.md sections 5-6, BakeLook.edge_lift):
// - Convex bevels (UV2.y < 0.5, above `from`) wear cleanly to warm brushed worn bone with subtle
//   satin bare-metal gleam right along the ridge and localized hand-brushed paint breakup (zero
//   chalky airbrush bleed on flat faces).
// - Grazing silhouettes just inside the InkOutline stroke carry a crisp cool desert-dawn sky
//   Fresnel rim compensated for blend_mix alpha attenuation so iron-oxide Fleet hulls pop off
//   dark dawn floors without washing out flat head-on faces.
// - Neutral faces (UV2.y == 0.5, as on Old Works edge=0 castings) draw nothing head-on.
uniform vec4 bone : source_color;
uniform vec4 sky : source_color;
uniform float lift = 0.64;
uniform float from = 0.68;
uniform float rim = 0.44;
uniform float rim_power = 4.2;
uniform float glow = 0.58;
uniform float bevel_crisp = 0.72;
uniform float rim_shadow_boost = 0.22;
// Shared 2x1 RGBAF LUT updated in place by BakeLook.apply_world_rim() so InkOutline shallow duplicates
// follow Spillway/Dig/Highdraft rim tuning automatically; unbound black texture falls back to uniforms.
uniform sampler2D world_rim_lut : filter_nearest, repeat_disable, hint_default_black;

varying vec3 local_pos;
varying vec3 world_pos;
varying vec3 world_normal;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float brush_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash31(floor(i + vec3(0.5, 0.5, 0.5)));
	float n100 = hash31(floor(i + vec3(1.5, 0.5, 0.5)));
	float n010 = hash31(floor(i + vec3(0.5, 1.5, 0.5)));
	float n110 = hash31(floor(i + vec3(1.5, 1.5, 0.5)));
	float n001 = hash31(floor(i + vec3(0.5, 0.5, 1.5)));
	float n101 = hash31(floor(i + vec3(1.5, 0.5, 1.5)));
	float n011 = hash31(floor(i + vec3(0.5, 1.5, 1.5)));
	float n111 = hash31(floor(i + 1.5));
	float nx00 = mix(n000, n100, f.x);
	float nx10 = mix(n010, n110, f.x);
	float nx01 = mix(n001, n101, f.x);
	float nx11 = mix(n011, n111, f.x);
	float nxy0 = mix(nx00, nx10, f.y);
	float nxy1 = mix(nx01, nx11, f.y);
	return mix(nxy0, nxy1, f.z);
}

void vertex() {
	local_pos = VERTEX;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	// UV2.y is the bake's wear with glTF's flipped V: 0.5 neutral, 0 the most worn convex edge, 1 the deepest crease.
	float worn = clamp((0.5 - UV2.y) * 2.0, 0.0, 1.0);
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	// Early discard on neutral head-on faces before any noise or world-LUT fetch.
	if (worn <= 0.40 && ndv >= 0.92) {
		discard;
	}
	// Resolve live world-aware rim parameters from shared 2x1 LUT when bound, else fall back to uniforms.
	vec4 lut0 = textureLod(world_rim_lut, vec2(0.25, 0.5), 0.0);
	vec4 lut1 = textureLod(world_rim_lut, vec2(0.75, 0.5), 0.0);
	bool has_lut = (lut0.r + lut0.g + lut0.b) > 0.001 && lut0.a > 0.001;
	vec3 eff_sky = has_lut ? lut0.rgb : sky.rgb;
	float eff_glow = has_lut ? lut0.a : glow;
	float eff_bevel_crisp = clamp(has_lut ? lut1.r : bevel_crisp, 0.0, 1.0);
	float eff_shadow_boost = clamp(has_lut ? lut1.g : rim_shadow_boost, 0.0, 1.0);
	float eff_rim_scale = has_lut ? max(lut1.b, 0.25) : 1.0;
	float eff_edge_scale = has_lut ? max(lut1.a, 0.25) : 1.0;

	float worn_brushed = worn;
	if (worn > 0.45) {
		float broad = brush_noise(local_pos * vec3(9.0, 16.0, 9.0));
		float stroke = brush_noise(local_pos * vec3(26.0, 38.0, 26.0));
		float chip = (broad * 0.55 + stroke * 0.45) - 0.5;
		float chip_band = smoothstep(0.54, 0.80, worn) * (1.0 - smoothstep(0.92, 1.0, worn));
		worn_brushed = clamp(worn + chip * 0.15 * chip_band, 0.0, 1.0);
	}
	// Distance-adaptive silhouette readability: tight custom-vinyl detail up close (<8 m), controlled
	// cool-sky rim & bevel lift at gameplay camera distance (>14 m) without washing out flat vertical flanks.
	float view_dist = length(CAMERA_POSITION_WORLD - world_pos);
	float far_read = smoothstep(8.5, 18.0, view_dist);
	float eff_from = mix(from, max(from - 0.10, 0.52), far_read);
	float bevel_lo = mix(eff_from, min(eff_from + 0.09, 0.88), eff_bevel_crisp * (1.0 - far_read * 0.55));
	float eff_power = mix(rim_power, max(rim_power - 0.55, 3.4), far_read);
	float eff_rim = min(rim * eff_rim_scale * mix(1.0, 1.08, far_read), 0.52);
	float edge_raw = smoothstep(bevel_lo, 0.96, worn_brushed);
	float edge_graphic = mix(edge_raw, smoothstep(0.18, 0.78, edge_raw), eff_bevel_crisp * 0.55);
	float edge = min(lift * eff_edge_scale * edge_graphic, 0.92);
	float crest = smoothstep(0.80, 0.98, worn_brushed);
	// Damp grazing Fresnel across upward-facing decks and domed caps (foreman/lobber/miniboss roofs viewed from
	// elevated cameras) and keep vertical-wall Fresnel tightly hugged to the grazing silhouette edge.
	float flat_deck = smoothstep(0.60, 0.84, world_normal.y) * smoothstep(0.02, 0.14, ndv);
	float grazing = pow(1.0 - ndv, eff_power);
	float side = eff_rim * grazing * mix(1.0, 0.12, flat_deck);
	float a = max(edge, side);
	if (a < 0.004) {
		discard;
	}
	float rim_weight = clamp(side / max(a, 0.001), 0.0, 1.0) * (1.0 - crest * 0.85);
	// Sky glow arrives from the sky/horizon, not from below the hull, and stays tightly on the grazing rim.
	float sky_hemisphere = smoothstep(-0.30, 0.12, world_normal.y);
	float side_wall = 1.0 - flat_deck;
	float rim_band = smoothstep(0.32, 0.72, grazing) * side_wall;
	float rim_boost = 1.0 + eff_shadow_boost * side_wall * (1.0 - smoothstep(0.15, 0.65, world_normal.y));
	// Warm parchment-bone bevel wear vs crisp cool sky rim (never clipped stark white).
	vec3 warm_bone = bone.rgb * vec3(1.05, 0.99, 0.90);
	vec3 worn_albedo = warm_bone * (1.0 + crest * 0.08);
	vec3 rim_albedo = mix(bone.rgb, eff_sky, 0.88) * 0.78;
	ALBEDO = mix(worn_albedo, rim_albedo, rim_weight);
	ROUGHNESS = mix(0.64, 0.40, crest * (1.0 - rim_weight));
	METALLIC = 0.22 * crest * (1.0 - rim_weight);
	SPECULAR = 0.48;
	// Warm bevel self-lift keeps worn ridges legible in shadow; bounded cool sky glow kisses only the outer contour.
	vec3 edge_emit = warm_bone * (mix(0.22, 0.36, far_read) * smoothstep(0.10, 0.52, edge) * (1.0 - rim_weight));
	float rim_emit_gain = min(eff_glow * mix(0.55, 0.85, far_read) * rim_boost, 0.85);
	vec3 rim_emit = eff_sky * (rim_emit_gain * rim_band * rim_weight * sky_hemisphere);
	EMISSION = edge_emit + rim_emit;
	ALPHA = a;
}
