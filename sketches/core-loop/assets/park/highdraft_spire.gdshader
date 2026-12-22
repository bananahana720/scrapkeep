shader_type spatial;
render_mode cull_disabled;
#include "res://assets/park/highdraft_surface.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"

varying vec3 at;
varying vec3 face;
varying vec3 tint;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = MODEL_NORMAL_MATRIX * NORMAL;
	tint = COLOR.rgb;
}

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	vec3 n = normalize(face) * (FRONT_FACING ? 1.0 : -1.0);
	Surface rock = high_rock(at, n, 0.0, 0.0, at);
	// Vertex colour carries natural darkening (lightning scars, scorched tip, iron bands on _foot)
	// while keeping pale granite faces at ~1.0 so the spire shares World 3's exact granite wall surface.
	float lum = dot(tint, vec3(0.33, 0.45, 0.22));
	float is_rock = smoothstep(0.06, 0.28, lum);
	// Slight chroma check lets iron/timber/copper vertex-coloured hardware on _foot keep its hue without extra draws.
	float max_c = max(tint.r, max(tint.g, tint.b));
	float min_c = min(tint.r, min(tint.g, tint.b));
	float hw = smoothstep(0.10, 0.26, max_c - min_c);
	vec3 granite = rock.albedo * clamp(tint * 1.08, vec3(0.04), vec3(1.15));
	ALBEDO = mix(tint, granite, is_rock * (1.0 - hw * 0.65));
	NORMAL = normalize(mat3(VIEW_MATRIX) * rock.normal);
	AO = rock.occlusion;
	AO_LIGHT_AFFECT = 0.4;
	ROUGHNESS = mix(0.62, rock.roughness, is_rock * (1.0 - hw * 0.65));
	SPECULAR = mix(0.45, 0.30, is_rock * (1.0 - hw * 0.65));
}
