shader_type spatial;
render_mode cull_disabled, depth_draw_never;
// Water pressed through the gaps of a shut gate. UV is seconds since it left the gap and metres across the jet, UV2 the
// press it needs to come at all and half its width. It leaves along -Z of the leaf and falls. GateWater.leaks() makes the mesh.
#define WATER_PLAIN
#include "res://assets/shaders/water_body.gdshaderinc"

uniform float motion = 1.0;
// How hard the river stands against the leaf, 0 to 1.
uniform float press : hint_range(0.0, 1.0) = 0.0;

const float SLOW_MPS = 1.5;
const float FAST_MPS = 10.0;
const float FALLS = 9.0;

varying float seconds;
varying float comes;

void vertex() {
	seconds = UV.x;
	comes = smoothstep(UV2.x, UV2.x + 0.18, press);
	float mps = mix(SLOW_MPS, FAST_MPS, comes * press);
	VERTEX.z -= mps * seconds;
	VERTEX.y -= FALLS * seconds * seconds;
	VERTEX.x += UV.y * 0.35 * seconds;
	NORMAL = normalize(vec3(0.0, mps, -2.0 * FALLS * seconds - 1.0));
}

void fragment() {
	float t = TIME * motion;
	float strings = texture(water_foam, vec2(UV.y / 2.6 + UV2.x * 7.0, seconds * 0.55 - t * 0.9)).r;
	float drops = texture(water_foam, vec2(UV.y / 1.1 + UV2.x * 3.0, seconds * 1.4 - t * 1.9)).g;
	float torn = mix(0.12, 0.62, smoothstep(0.1, 1.5, seconds));
	float side = 1.0 - smoothstep(0.55, 1.0, abs(UV.y) / UV2.y);
	ALBEDO = mix(vec3(0.46, 0.62, 0.54), vec3(0.90, 0.92, 0.88), strings);
	BACKLIGHT = ALBEDO * 0.5;
	ROUGHNESS = 0.5;
	SPECULAR = 0.4;
	ALPHA = smoothstep(torn, torn + 0.3, strings * 0.6 + drops * 0.4 + 0.12) * side * comes * water_near(VERTEX);
}
