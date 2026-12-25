shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
#include "res://assets/shaders/chase_clearance.gdshaderinc"

// A gap between two plates, seen from before: its edges are dark, cream light stands in it and falls softly on the plates.
uniform vec2 size;
uniform float lit : hint_range(0.0, 1.0);
const vec3 CREAM = vec3(1.0, 0.86, 0.62);
const vec3 HOLLOW = vec3(0.05, 0.045, 0.04);
const float HALF_LONG_M = 2.2;
const float HALF_WIDE_M = 0.34;

void fragment() {
	if (chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	vec2 at = (UV - 0.5) * size;
	// It bows a little, like the fold of a palm.
	at.y += 0.07 * at.x * at.x - 0.12;
	float along = clamp(abs(at.x) / HALF_LONG_M, 0.0, 1.0);
	float wide = HALF_WIDE_M * sqrt(1.0 - along * along);
	float off = length(vec2(max(abs(at.x) - HALF_LONG_M, 0.0), max(abs(at.y) - wide, 0.0)));
	float inside = 1.0 - smoothstep(0.0, 0.05, off);
	float rim = (1.0 - smoothstep(0.05, 0.16, off)) * (1.0 - inside);
	float deep = clamp(abs(at.y) / max(wide, 0.01), 0.0, 1.0);
	float falls = exp(-off * off / 0.55) * 0.5;
	vec3 light = CREAM * mix(1.0, 0.72, deep * deep);
	ALBEDO = mix(mix(CREAM, HOLLOW, rim), light, inside);
	ALPHA = lit * max(max(inside, rim * 0.9), falls);
}
