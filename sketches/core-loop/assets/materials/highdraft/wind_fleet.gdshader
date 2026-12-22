shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

// A salvager follows the tangent of its own circuit. Both sides of the canvas
// are visible from the valleys. A wind collector is one mesh: the wheel's vertices
// (colour alpha 0) turn slowly around the hub, the tower's stand still, using
// INSTANCE_CUSTOM (x: speed rad/s, y: phase, z: direction sign).
uniform bool flying;
uniform bool spinning;
uniform float hub_y;
uniform float wind_seconds;
uniform vec3 sunlight : source_color;
uniform vec3 shadow : source_color;
varying vec3 paint;

void vertex() {
	vec3 normal = NORMAL;
	if (flying) {
		vec2 radii = INSTANCE_CUSTOM.xy;
		float angle = INSTANCE_CUSTOM.z + wind_seconds * INSTANCE_CUSTOM.w;
		vec2 phase = vec2(cos(angle), sin(angle));
		vec2 tangent = normalize(radii * vec2(-phase.y, phase.x));
		vec3 fore = vec3(tangent.x, 0.0, tangent.y);
		vec3 starboard = vec3(fore.z, 0.0, -fore.x);
		float bank = 0.10 + 0.16 * sin(2.0 * angle);
		vec3 wing = starboard * cos(bank) + vec3(0.0, sin(bank), 0.0);
		mat3 attitude = mat3(wing, cross(fore, wing), fore);
		vec2 offset = radii * phase;
		vec3 path = vec3(offset.x, 3.0 * sin(angle * 3.0), offset.y);
		VERTEX = attitude * VERTEX + path / length(MODEL_MATRIX[0].xyz);
		normal = attitude * normal;
	} else if (spinning && COLOR.a < 0.5) {
		float angle = INSTANCE_CUSTOM.y + wind_seconds * INSTANCE_CUSTOM.x * INSTANCE_CUSTOM.z;
		float cs = cos(angle);
		float sn = sin(angle);
		vec2 rel = VERTEX.xy - vec2(0.0, hub_y);
		VERTEX.xy = vec2(rel.x * cs - rel.y * sn, rel.x * sn + rel.y * cs) + vec2(0.0, hub_y);
		vec2 rn = normal.xy;
		normal.xy = vec2(rn.x * cs - rn.y * sn, rn.x * sn + rn.y * cs);
	}
	normal = normalize(MODEL_NORMAL_MATRIX * normal);
	float light = smoothstep(-0.26, 0.84, dot(normal, vec3(-0.81, 0.46, -0.36)));
	float dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	if (flying) {
		float haze = 0.85 * smoothstep(185.0, 1280.0, dist);
		vec3 fabric = COLOR.rgb * (shadow * 0.87 + sunlight * (0.40 + 1.55 * light));
		paint = mix(fabric, mix(shadow, sunlight, 0.28), haze);
	} else {
		// Collectors stay rich weathered timber/ochre/iron against sky (no pastel washout).
		float is_lamp = step(0.85, COLOR.r) * step(0.28, COLOR.g) * step(COLOR.b, 0.08);
		float haze = 0.30 * smoothstep(420.0, 1480.0, dist);
		vec3 lit = COLOR.rgb * (mix(vec3(0.46), shadow, 0.38) + sunlight * (0.34 + 0.96 * light));
		vec3 haze_col = mix(shadow * 0.78, sunlight * 0.70, 0.35);
		paint = mix(mix(lit, haze_col, haze), vec3(1.55, 0.72, 0.16), is_lamp);
	}
}

#include "res://assets/shaders/chase_clearance.gdshaderinc"

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	ALBEDO = paint;
}
