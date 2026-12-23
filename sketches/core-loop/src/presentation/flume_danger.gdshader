shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
#include "res://assets/shaders/chase_clearance.gdshaderinc"

uniform bool round_stamp;
uniform float charge;
uniform float spray;

void vertex() {
	vec2 p = abs(UV * 2.0 - 1.0);
	float edge = round_stamp ? length(p) : max(p.x, p.y);
	float jet = sin(UV.x * 39.0 + spray * 12.0) * cos(UV.y * 41.0 + spray * 8.0);
	VERTEX.y = (2.5 + jet) * sin(spray * 2.8) * (1.0 - smoothstep(0.42, 1.0, edge));
}

void fragment() {
	vec2 p = abs(UV * 2.0 - 1.0);
	float edge = round_stamp ? length(p) : max(p.x, p.y);
	float stripe = smoothstep(-0.2, 0.2, sin((UV.x + UV.y) * 44.0));
	float ink = max(stripe, smoothstep(0.89, 0.92, edge));
	ALBEDO = mix(vec3(0.19, 0.017, 0.009), vec3(0.96, 0.14, 0.024), ink);
	if (spray > 0.0) {
		ALBEDO = mix(vec3(0.16, 0.26, 0.22), vec3(0.68, 0.75, 0.66), fract(stripe * 0.23 + edge * 3.0 - spray));
	}
	// The warning lies on the ground and never fades; only the spray that stands up may.
	ALPHA = (0.59 + charge * 0.28) * (1.0 - smoothstep(0.985, 1.0, edge))
			* (spray > 0.0 ? chase_coverage(VERTEX, VIEW_MATRIX) : 1.0);
}
