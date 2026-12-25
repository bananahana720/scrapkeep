shader_type spatial;
#include "res://assets/shaders/chase_clearance.gdshaderinc"

// The glass of the Warden's eye and the dark iron round it, one turned shape. UV.x is the way out from its middle in metres,
// UV.y the way round it. The glass is lit from behind: warm cream, fullest a little off the middle, dimmer at its edge. The
// iron stays dark, so that the eye stands out before a bright sky, and only its inner edge catches a soft shine.
uniform float lit : hint_range(0.0, 1.0);
uniform vec3 cream : source_color;
uniform float energy;
uniform float glass_m;
const vec3 IRON = vec3(0.035, 0.032, 0.03);

void fragment() {
	if (chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	float out_m = UV.x;
	float glass = 1.0 - smoothstep(glass_m - 0.04, glass_m, out_m);
	float share = clamp(out_m / glass_m, 0.0, 1.0);
	// Six leaves of a shutter that stands open behind the glass.
	float leaf = abs(fract(UV.y * 6.0 + 0.35 * share) - 0.5) * 2.0;
	float shutter = smoothstep(0.62, 0.74, share + 0.05 * leaf);
	float glow = mix(1.0, 0.7, shutter) * mix(0.92, 1.0, smoothstep(0.0, 0.4, share));
	float shine = exp(-max(out_m - glass_m, 0.0) * 5.0) * 0.28;
	ALBEDO = mix(IRON, cream, glass * lit);
	ROUGHNESS = mix(0.85, 0.35, glass);
	METALLIC = 0.0;
	SPECULAR = 0.3;
	EMISSION = cream * lit * energy * mix(shine, glow, glass);
}
