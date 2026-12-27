shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_test_disabled;
// Five bulbs in the sockets of the rail on the ball's frame: how much hull is left. A dead one is dark glass, the last
// one is larger and burns red. Drawn over water and shell alike: the hull is always to be seen.
#include "res://assets/shaders/instrument_light.gdshaderinc"
uniform sampler2D body : filter_linear_mipmap;
uniform vec3 burning : source_color = vec3(1.0, 0.94, 0.78);
uniform vec3 alarm : source_color = vec3(1.0, 0.16, 0.07);
uniform float lit_lamps = 5.0;
uniform float low = 0.0;
// 0 while the last lamp gives out for a moment.
uniform float steady = 1.0;

// Shared with lamp_rail in tools/blender/instruments/parts.py.
const vec2 PLATE = vec2(1.0, 1.9);
const vec2 MIDDLE = vec2(-1.02, -0.29);
const float FROM = 3.94444;
const float STEP = 0.270526;
const float OUT = 1.24;
const float BULB = 0.098;
const float LAST = 1.36;

void fragment() {
	vec4 c = lit(body, UV * 0.5, 0.0);
	vec3 col = to_light(to_screen(c.rgb));
	float a = c.a;
	vec2 p = vec2(UV.x - 0.5, 0.5 - UV.y) * PLATE + MIDDLE;
	vec3 halo = vec3(0.0);
	for (int i = 0; i < 5; i++) {
		float turn = FROM - STEP * float(i);
		float wide = BULB * (i == 0 ? LAST : 1.0);
		vec2 d = (p - vec2(cos(turn), sin(turn)) * OUT) / wide;
		float r2 = dot(d, d);
		float on = step(float(i) + 0.5, lit_lamps) * mix(1.0, steady, low);
		vec3 ink = mix(burning, alarm, low);
		float edge = fwidth(d.x) + fwidth(d.y);
		float inside = 1.0 - smoothstep(1.0 - edge, 1.0, sqrt(r2));
		if (inside > 0.0) {
			vec3 n = vec3(d, sqrt(max(0.02, 1.0 - r2)));
			vec3 day = sun_left * 0.4 + sun_right * 0.4 + open_sky * 0.5;
			// Dark glass with the wire of the dead filament in it.
			vec3 bulb = vec3(0.020, 0.018, 0.016) * day + mirror(n) * 0.9;
			float wire = smoothstep(0.10, 0.04, abs(d.y + 0.18 * cos(d.x * 9.0))) * step(abs(d.x), 0.42);
			bulb += vec3(0.10, 0.085, 0.07) * day * wire * (1.0 - on);
			bulb += ink * on * mix(0.75, 2.4, n.z * n.z * n.z);
			col = mix(col, bulb, inside);
			a = max(a, inside);
		}
		halo += ink * on * exp(-r2 * 0.75) * mix(0.42, 0.62, low);
	}
	// The glow lies on the brass round a bulb and thinly on the air beside it.
	float air = clamp(max(halo.r, max(halo.g, halo.b)), 0.0, 1.0) * 0.55 * (1.0 - a);
	ALBEDO = (col * a + halo * (a * 0.45 + air)) / max(a + air, 0.001);
	ALPHA = clamp(a + air, 0.0, 1.0);
}
