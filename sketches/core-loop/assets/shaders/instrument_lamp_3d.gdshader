shader_type spatial;
render_mode unshaded, shadows_disabled, depth_test_disabled;
// Drawn over water and shell alike: the hull is always to be seen. A small bulb in a brass ring: dark glass when out, a bright heart when it burns.
#include "res://assets/shaders/instrument_light.gdshaderinc"
uniform vec3 ink = vec3(1.0, 0.86, 0.55);
uniform float burn = 0.0;

void fragment() {
	float face = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 day = sun_left * 0.5 + sun_right * 0.5 + open_sky * 0.6;
	vec3 glass = vec3(0.035, 0.030, 0.026) * day + day * 0.25 * pow(1.0 - face, 3.0);
	vec3 brass = vec3(0.42, 0.26, 0.09) * day * (0.4 + face);
	vec3 bulb = glass + ink * burn * mix(0.7, 2.2, face * face);
	// A black edge round the brass keeps a lit lamp apart from bright sand.
	ALBEDO = mix(vec3(0.012), mix(brass, bulb, smoothstep(0.58, 0.68, face)), smoothstep(0.34, 0.44, face));
	ALPHA = smoothstep(0.0, 0.12, face);
}
