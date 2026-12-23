shader_type spatial;

// A card of stiff paper that stands in the clock's slot, with a round hole for every time it was punched.
#include "res://assets/shaders/world_surface.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"
uniform sampler2D paper : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform int holes = 0;
// The part of its height that the slot hides.
uniform float sunk = 0.0;
// Width and height in metres.
uniform vec2 card_m = vec2(0.11, 0.13);

const ivec2 GRID = ivec2(4, 5);
const float HOLE_M = 0.0068;

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
	if (1.0 - UV.y < sunk) {
		discard;
	}
	// The holes lie on the ruled lines below the card's head.
	vec2 field = (UV - vec2(0.06, 0.24)) / vec2(0.88, 0.70);
	ivec2 cell = ivec2(floor(field * vec2(GRID)));
	float from_hole = 1.0;
	if (all(greaterThanEqual(cell, ivec2(0))) && all(lessThan(cell, GRID)) && cell.y * GRID.x + cell.x < holes) {
		vec2 off = (fract(field * vec2(GRID)) - 0.5) / vec2(GRID) * vec2(0.88, 0.70) * card_m;
		float n = float(cell.y * GRID.x + cell.x);
		// Nobody hits the same place twice.
		off += 0.0016 * vec2(sin(n * 5.1), cos(n * 7.7));
		from_hole = length(off) - HOLE_M;
	}
	float soft = fwidth(UV.x) * card_m.x;
	float open = 1.0 - smoothstep(-soft, soft, from_hole);
	float pressed = 1.0 - smoothstep(0.0, 0.0022, from_hole);
	vec3 look = texture(paper, UV).rgb * mix(0.92, 1.04, world_grain(floor(UV * 90.0)));
	look *= 1.0 - 0.35 * pressed - 0.18 * smoothstep(0.35, 0.0, 1.0 - UV.y);
	ALBEDO = mix(look, vec3(0.012, 0.009, 0.008), open);
	ROUGHNESS = 0.92;
	SPECULAR = 0.2 * (1.0 - open);
}
