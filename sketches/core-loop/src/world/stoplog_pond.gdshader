shader_type spatial;

#include "res://assets/shaders/chase_clearance.gdshaderinc"
#include "res://assets/shaders/planar_mirror.gdshaderinc"

// The standing water behind the timbers of stoplogs.gd: brown silt water, wind ripples running to the wall.
uniform vec3 silt : source_color = vec3(0.50, 0.31, 0.18);
uniform vec3 glint : source_color = vec3(0.82, 0.68, 0.52);

varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float ripple(vec2 p) {
	return sin(p.y * 2.1 - TIME * 1.7 + sin(p.x * 0.55 + TIME * 0.3) * 1.6) * 0.5 + sin(p.y * 3.7 - TIME * 2.3 + sin(p.x * 0.9 - p.y * 0.2) * 1.3) * 0.5;
}

void fragment() {
	if (chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
	float near = 1.0 - smoothstep(12.0, 70.0, length(VERTEX));
	float here = ripple(at.xz);
	vec2 slope = vec2(ripple(at.xz + vec2(0.1, 0.0)) - here, ripple(at.xz + vec2(0.0, 0.1)) - here) * 0.5 * near;
	vec3 world_norm = normalize(vec3(-slope.x, 1.0, -slope.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_norm, 0.0)).xyz);
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float grazing = pow(1.0 - facing, 3.0);
	float fresnel = 0.04 + 0.96 * pow(1.0 - facing, 5.0);
	float crest = smoothstep(0.62, 0.95, here) * near;
	vec3 fallback_col = mix(silt, glint, clamp(grazing * 0.55 + crest * 0.45, 0.0, 1.0));
	vec3 mirror_emit = vec3(0.0);
	float live_blend = 0.0;
	if (planar_mirror_active > 0.001) {
		vec3 from_eye = normalize(at - CAMERA_POSITION_WORLD);
		vec3 refl_ray = reflect(from_eye, world_norm);
		vec4 live = planar_mirror_sample(at, refl_ray, 20.0);
		live_blend = planar_mirror_active * live.a * fresnel;
		mirror_emit = live.rgb * live_blend;
	}
	ALBEDO = mix(fallback_col, silt * 0.65, live_blend);
	EMISSION = mirror_emit;
	ROUGHNESS = mix(0.3, 0.08, planar_mirror_active);
	SPECULAR = mix(0.25, 0.55, planar_mirror_active);
	ALPHA = mix(0.86, 0.94, live_blend);
}
