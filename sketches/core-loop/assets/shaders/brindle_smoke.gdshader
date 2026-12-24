shader_type spatial;
render_mode skip_vertex_transform, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled, diffuse_lambert_wrap;

// What the admiral's ship leaves in the air. Every puff stays where it was let go: it climbs, grows, leans with the wind
// and thins out. The instance's place is where it began. Custom data: birth, seconds it lasts, metres it climbs, width.

#include "res://assets/shaders/chase_clearance.gdshaderinc"

uniform sampler2D erosion : filter_linear_mipmap, repeat_enable;
uniform vec3 wind;
uniform float clock;

// A puff is a flat picture. Between these heights over the ground it fades, so that it never meets the floor in a line.
const vec2 LIFTS = vec2(0.15, 1.6);
// And it opens before the lens, in metres.
const vec2 LENS = vec2(3.0, 9.0);

varying vec2 offset;
varying flat vec3 tint;
varying float opacity;
varying vec3 at;
varying flat float floor_y;

void vertex() {
	float age = (clock - INSTANCE_CUSTOM.x) / INSTANCE_CUSTOM.y;
	float seed = float(INSTANCE_ID) * 2.4;
	float alive = step(0.0, age) * step(age, 1.0);
	float h = clamp(age, 0.0, 1.0);
	float wide = INSTANCE_CUSTOM.w * mix(0.5, 1.0, pow(h, 0.45)) * alive;
	vec3 centre = MODEL_MATRIX[3].xyz + vec3(0.0, INSTANCE_CUSTOM.z * (1.0 - pow(1.0 - h, 2.0)), 0.0) + wind * h * h;
	centre.xz += vec2(sin(seed + h * 2.0), cos(seed * 1.7 - h * 2.0)) * INSTANCE_CUSTOM.w * 0.16 * h;
	VERTEX = (VIEW_MATRIX * vec4(centre, 1.0)).xyz + vec3(VERTEX.xy * 2.0 * wide, 0.0);
	at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	floor_y = MODEL_MATRIX[3].y;
	offset = vec2(seed * 0.37 + h * 0.12, fract(seed * 0.618) - h * 0.4);
	tint = COLOR.rgb;
	opacity = COLOR.a * smoothstep(0.0, 0.03, h) * (1.0 - smoothstep(0.5, 1.0, h));
}

// Metres over the ground, on the floor of the bowl and up its bank alike. With no bowl it is the place it began at.
float over_ground(vec3 point, float began) {
	if (bowl_ground.w <= 0.0) {
		return point.y - began;
	}
	float run = max(length(point.xz - bowl_ground.xz) - bowl_ground.w, 0.0);
	return point.y - bowl_ground.y - bowl_rise * run * run;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec2 uv = UV * 0.38 + offset;
	float mass = texture(erosion, uv).r;
	float curl = texture(erosion, uv * 2.6 - offset * 1.7).r;
	float edge = length(p) + (mass - 0.5) * 0.5 + (curl - 0.5) * 0.26;
	vec2 lean = p * 0.9 + vec2(mass - 0.5, curl - 0.5) * 0.9;
	NORMAL = normalize(vec3(lean.x, -lean.y, max(0.25, 1.0 - dot(p, p))));
	ALBEDO = tint * (0.8 + 0.4 * mass);
	ROUGHNESS = 1.0;
	ALPHA = (1.0 - smoothstep(0.55, 1.0, edge)) * opacity * chase_coverage(VERTEX, VIEW_MATRIX)
			* smoothstep(LIFTS.x, LIFTS.y, over_ground(at, floor_y)) * smoothstep(LENS.x, LENS.y, -VERTEX.z);
}
