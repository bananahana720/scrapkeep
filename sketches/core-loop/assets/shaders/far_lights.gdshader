shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

#include "res://assets/shaders/bank_within.gdshaderinc"

// Small lights a long way off. Each turns to the lens, never gets smaller than a few pixels, and goes out before a ball
// comes near enough to look for what burns there. A lens in a bank sees stone that way, so there they are out.
// INSTANCE_CUSTOM.x is each one's own beat.

uniform vec3 tint : source_color = vec3(1.0, 0.72, 0.42);
uniform float size_m = 1.1;
uniform float least = 0.0032;
uniform vec2 near_m = vec2(90.0, 170.0);
uniform float motion = 1.0;

varying float strength;

void vertex() {
	vec3 middle = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float away = length(middle);
	float size = max(size_m, away * least);
	float beat = INSTANCE_CUSTOM.x * 6.2831;
	strength = smoothstep(near_m.x, near_m.y, away) * mix(1.0, 0.82 + 0.18 * sin(TIME * (0.7 + INSTANCE_CUSTOM.x) + beat * 3.0), motion);
	strength *= 1.0 - bank_within(normalize((INV_VIEW_MATRIX * vec4(middle, 0.0)).xyz));
	POSITION = PROJECTION_MATRIX * vec4(middle + vec3(VERTEX.xy * size, 0.0), 1.0);
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float core = 1.0 - smoothstep(0.12, 0.34, r);
	float halo = pow(max(0.0, 1.0 - r), 2.4) * 0.35;
	ALBEDO = tint * (core * 1.3 + halo) * strength;
}
