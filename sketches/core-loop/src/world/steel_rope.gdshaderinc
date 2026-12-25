// A twisted rope for cable rides. UV.x runs along it in metres, UV.y once round it with 0.25 on top.
// World 3 hemp uses the mountain's real mooring-rope textures (greyer, fibrous, dark arm-wear on top).
// Far away it grows only with distance (least_wide), darkens its silhouette edge against sky/cloud/rock,
// and fades out fine detail via fwidth so it never shimmers.
#ifdef ROPE_NEAR_LENS
global uniform vec4 horde_sight_ball;
// steel_rope.gd says the same: farther from the lens than this no rope is ever thinned.
const float ROPE_WHOLE_M = 9.0;
#endif

uniform vec3 steel : source_color = vec3(0.28, 0.30, 0.32);
uniform vec3 groove : source_color = vec3(0.07, 0.08, 0.10);
uniform vec3 top_wear_col : source_color = vec3(0.72, 0.68, 0.58);
uniform vec3 far_edge_col : source_color = vec3(0.07, 0.08, 0.10);
uniform float radius_m = 0.085;
uniform float lay_m = 0.58;
uniform float strands = 6.0;
uniform float least_wide = 0.0032;
uniform float rope_rough = 0.46;
uniform float rope_metal = 0.42;
uniform float rope_spec = 0.50;
uniform float wear_rough = 0.66;
uniform float wear_strength = 0.62;
uniform float strand_relief = 0.62;

uniform bool use_hemp_tex = false;
uniform sampler2D hemp_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D hemp_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D hemp_rough : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float hemp_tile_m = 1.15;
uniform vec3 hemp_tint : source_color = vec3(0.56, 0.56, 0.53);
uniform float hemp_desat = 0.62;

varying float along;
varying float view_dist;

float worn(float x) {
	return 0.5 + 0.28 * sin(x * 1.7) + 0.22 * sin(x * 4.3 + 1.1);
}

void vertex() {
	vec3 seen = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	view_dist = length(seen);
	// Slim near the camera; grows strictly with distance past radius_m / least_wide (~26.5 m) so it reads from 100 m.
	VERTEX += NORMAL * max(0.0, view_dist * least_wide - radius_m);
	along = UV.x;
}

void fragment() {
	float turn = (along / lay_m + UV.y) * strands;
	float fine = 1.0 - smoothstep(0.25, 0.9, fwidth(turn));
	float far = smoothstep(22.0, 65.0, view_dist);
	float ph = fract(turn);
	float seam = abs(ph - 0.5) * 2.0;
	float groove_k = smoothstep(0.38, 0.96, seam);

	vec3 body;
	float rough_base = rope_rough;
	float metal_base = rope_metal;
	float spec_base = rope_spec;

	if (use_hemp_tex) {
		vec2 rope_uv = vec2(along / hemp_tile_m, UV.y * 2.0);
		vec3 h_raw = texture(hemp_albedo, rope_uv).rgb;
		float h_luma = dot(h_raw, vec3(0.299, 0.587, 0.114));
		vec3 h_grey = mix(h_raw, vec3(h_luma), hemp_desat) * hemp_tint;
		// Subtle twisted groove shading alongside the real scanned hemp fibres.
		body = mix(h_grey, h_grey * mix(1.06, 0.48, groove_k), fine * 0.55);
		rough_base = mix(texture(hemp_rough, rope_uv).r, 0.92, 0.30);
		metal_base = 0.0;
		spec_base = 0.20;
		NORMAL_MAP = texture(hemp_normal, rope_uv).rgb;
		NORMAL_MAP_DEPTH = mix(1.35, 0.0, far);
	} else {
		vec3 strand_col = mix(steel * 1.06, groove, groove_k);
		float grain = 0.91 + 0.09 * sin(along * 19.0 + UV.y * TAU * 3.0);
		body = mix(steel, strand_col * grain, fine);
		rough_base = mix(rope_rough, min(rope_rough + 0.26, 0.98), groove_k * fine);
		if (fine > 0.01 && strand_relief > 0.0) {
			float slope = (0.5 - ph) * 2.0 * fine * strand_relief;
			vec2 grad_uv = normalize(vec2(1.0 / lay_m, 1.0 / max(TAU * radius_m, 0.05)));
			vec3 across_raw = TANGENT * grad_uv.x - BINORMAL * grad_uv.y;
			if (dot(across_raw, across_raw) > 1e-6) {
				vec3 n_raw = NORMAL + normalize(across_raw) * slope;
				if (dot(n_raw, n_raw) > 1e-6) {
					NORMAL = normalize(n_raw);
				}
			}
		}
	}

	// Distance contrast edge: cool dark silhouette rim past ~22 m so the way stands out against both cloud and pale rock.
	// Guarded against negative pow() / NaN that triggers Forward+ HDR bloom explosions on grazing thin meshes.
	float ndv = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	float one_m = max(1.0 - ndv, 0.0);
	float edge = one_m * one_m;
	body = mix(body, far_edge_col, far * (0.34 + 0.56 * edge));

	// Arm-wear band on top (UV.y ≈ 0.25): dark rubbed grease/iron on World 3 hemp; burnished highlight on steel cables.
	float top = 1.0 - smoothstep(0.08, 0.17, abs(UV.y - 0.25));
	float top_w = top * mix(0.55, 1.0, worn(along)) * wear_strength * mix(1.0, 0.65, far);
	ALBEDO = clamp(mix(body, top_wear_col, top_w), vec3(0.0), vec3(1.0));
	ROUGHNESS = clamp(mix(rough_base, wear_rough, top_w), 0.05, 1.0);
	METALLIC = clamp(metal_base * (1.0 - 0.85 * top_w), 0.0, 1.0);
	SPECULAR = clamp(mix(spec_base, 0.28, top_w), 0.0, 1.0);
#ifdef ROPE_NEAR_LENS
	// Between the lens and the ball it goes, evenly and without grain. Just before the ball it is whole again, so the way stays seen.
	float ball_m = horde_sight_ball.w > 0.0 ? length((VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz) : 7.5;
	ball_m = clamp(ball_m, 5.0, ROPE_WHOLE_M);
	ALPHA = smoothstep(0.4 * ball_m, 0.75 * ball_m, length(VERTEX));
#endif
}
