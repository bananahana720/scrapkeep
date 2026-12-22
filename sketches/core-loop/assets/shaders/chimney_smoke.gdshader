shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled, diffuse_lambert_wrap;

// Steam and smoke from a chimney: puffs that leave the mouth as wide as it is, grow, and lean with the wind. Each puff is
// a flat card with the light of a ball. The mesh is SmokeColumn's: its height along the plume in VERTEX.y.

#include "res://assets/shaders/chase_clearance.gdshaderinc"

global uniform float water_flow_scale;

uniform sampler2D erosion : filter_linear_mipmap, repeat_enable;
uniform vec4 fresh : source_color;
uniform vec4 old : source_color;
uniform vec3 rise;
uniform vec3 wind;
uniform float mouth;
uniform float spread;
uniform float pace;

varying vec2 offset;
varying float along;
varying float opacity;

void vertex() {
	float h = fract(VERTEX.y + TIME * pace * water_flow_scale);
	float seed = UV2.x;
	along = h;
	float wide = mix(mouth, spread, pow(h, 0.7));
	// The heat carries it straight up first. Then the wind has it.
	vec3 centre = rise * (1.0 - pow(1.0 - h, 1.6)) + wind * h * h;
	centre.xz += vec2(sin(h * 13.0 + seed), cos(h * 10.0 - seed)) * wide * 0.3 * smoothstep(0.0, 0.2, h);
	VERTEX = centre + inverse(mat3(MODELVIEW_MATRIX)) * vec3(VERTEX.xz * 2.0 * wide * (0.95 + 0.4 * UV2.y * h), 0.0);
	offset = vec2(seed + h * 0.15, UV2.y - h * 0.5);
	opacity = smoothstep(0.0, 0.03, h) * (1.0 - smoothstep(0.35, 1.0, h));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec2 uv = UV * 0.38 + offset;
	float mass = texture(erosion, uv).r;
	float curl = texture(erosion, uv * 2.6 - offset * 1.7).r;
	float edge = length(p) + (mass - 0.5) * 0.5 + (curl - 0.5) * 0.26;
	float body = 1.0 - smoothstep(0.3, 0.95, edge);
	vec2 lean = p * 0.9 + vec2(mass - 0.5, curl - 0.5) * 0.9;
	NORMAL = normalize(vec3(lean.x, lean.y, max(0.25, 1.0 - dot(p, p))));
	ALBEDO = mix(fresh.rgb, old.rgb, smoothstep(0.0, 0.7, along)) * (0.82 + 0.3 * mass);
	// Light goes round inside a cloud, so its shaded side is never dark.
	EMISSION = ALBEDO * 0.22;
	ROUGHNESS = 1.0;
	ALPHA = body * opacity * 0.95 * chase_coverage(VERTEX, VIEW_MATRIX);
}
