shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;
#include "res://assets/shaders/chase_clearance.gdshaderinc"

// Shows where the middle of a wheel's ring is: thin cream circles draw together from the rim to a dot. Each has a dark
// hem, so it is told by its shape against sky, snow and pale ash. Only the side a ball comes from shows it.
uniform vec3 light : source_color;
uniform vec3 hem : source_color;
uniform float strength : hint_range(0.0, 1.0) = 1.0;
uniform float seconds = 2.4;
// Reduced motion: the circles stand still.
uniform float beat : hint_range(0.0, 1.0) = 1.0;
const float CIRCLES = 3.0;
const float LINE = 0.05;
const float HEM = 0.035;
const float DOT = 0.09;

void fragment() {
	// Whoever is about to go through sees what lies beyond.
	float near = smoothstep(14.0, 30.0, length(VERTEX));
	if (near <= 0.0 || chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
	float r = length(UV - 0.5) * 2.0;
	float step_in = fract(r * CIRCLES + beat * TIME * CIRCLES / seconds) / CIRCLES;
	// How far this place is from the middle of a line, in shares of the ring.
	float off = min(abs(step_in - 0.5 / CIRCLES), abs(r - DOT * 0.5) - (DOT * 0.5 - LINE * 0.5));
	float line = 1.0 - step(LINE * 0.5, off);
	float rim = (1.0 - step(LINE * 0.5 + HEM, off)) * (1.0 - line);
	ALBEDO = mix(hem, light, line);
	ALPHA = near * strength * max(line, 0.8 * rim) * (1.0 - step(0.98, r));
}
