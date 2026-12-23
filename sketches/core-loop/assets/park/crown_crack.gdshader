shader_type spatial;
render_mode cull_disabled;
// The crack in the Crown's spire: black glass, and a short light that can stand anywhere in it.
#include "res://assets/park/crown_glass.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"

// Where the light stands, 0 at the foot and 1 at the tip, and how bright it is. Nothing else lights the crack.
uniform vec2 light = vec2(0.0);

const float TALL_M = 330.0;
// About as wide as the crack is in its lower half.
const float WIDE_M = 1.6;
const float ENERGY = 2.3;

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	ALBEDO = GLASS;
	METALLIC = 0.18;
	ROUGHNESS = 0.09;
	// The texture counts the height down.
	float up = (1.0 - UV.y) * TALL_M;
	float off = up - light.x * TALL_M;
	// A round head and a tail that dies away below it.
	float glow = off > 0.0 ? exp(-off * off / 12.0) : exp(off / 16.0);
	float middle = smoothstep(0.0, 0.9, 1.0 - abs(UV.x * 2.0 - 1.0));
	GlassScan scan = glass_scan(vec2(UV.x * WIDE_M, up), WORLD_X);
	EMISSION = glass_light(up, middle, scan) * glow * light.y * ENERGY;
}
