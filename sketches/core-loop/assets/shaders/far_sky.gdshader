shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, fog_disabled, shadows_disabled, cull_disabled;

// A scanned sky on a box around the lens (tools/far_sky.py). A small HDR picture has the
// colour, a large one the fine shape of the clouds. Each patch of cloud slides along the
// wind over its own height for a while, then fades into the next one that starts afresh.
uniform sampler2D sky_fine : filter_linear, repeat_enable;
uniform vec2 wind = vec2(9.0, 4.0);
uniform float cloud_m = 1700.0;
#include "res://assets/shaders/bank_within.gdshaderinc"
// Where a cut or a hole opens the ground, the eye looks down into shaded earth. Over the cloud sea it is cloud.
uniform float earth = 0.0;
uniform vec3 sky_colour : source_color = vec3(0.6, 0.7, 0.85);
uniform float sky_energy = 0.4;
#include "res://assets/shaders/far_air.gdshaderinc"

const float STOPS = 2.5;
const float CYCLE_S = 64.0;

varying vec3 toward;

void vertex() {
	toward = VERTEX;
	vec4 seen = PROJECTION_MATRIX * vec4(mat3(VIEW_MATRIX) * VERTEX * 100.0, 1.0);
	// As deep as the lens can draw. It goes first of the see-through things, so smoke stands before it.
	POSITION = vec4(seen.xy, 0.0, seen.w);
}

vec3 scan(vec3 ray) {
	vec2 at = sky_uv(ray);
	vec3 c = textureLod(sky_light, at, 0.0).rgb;
	return c * exp2((textureLod(sky_fine, at, 0.0).r - 0.5) * 2.0 * STOPS);
}

vec3 drifted(vec3 ray, float age_s) {
	vec3 at = ray * (cloud_m / max(ray.y, 0.05));
	at.xz -= wind * age_s;
	return normalize(at);
}

void fragment() {
	vec3 ray = normalize(toward);
	float t = TIME / CYCLE_S;
	float a = fract(t);
	float b = fract(t + 0.5);
	float mix_b = abs(a * 2.0 - 1.0);
	float low = smoothstep(0.02, 0.09, ray.y);
	vec3 one = scan(mix(ray, drifted(ray, (a - 0.5) * CYCLE_S), low));
	vec3 two = scan(mix(ray, drifted(ray, (b - 0.5) * CYCLE_S), low));
	vec3 c = mix(one, two, smoothstep(0.0, 1.0, mix_b)) * sky_level;
	float haze = 1.0 - smoothstep(0.0, 0.085, ray.y);
	vec3 ground = vec3(0.17, 0.095, 0.062) * (0.25 + sky_colour * sky_energy);
	c = mix(mix(c, air_light(ray), haze), ground, earth * smoothstep(-0.012, -0.10, ray.y));
	ALBEDO = under_park_fog(c, ray, 1.0e5);
	// With the lens in the rock the sky behind (time_sky.gdshader) shows stone below the horizon and through a bank.
	ALPHA = 1.0 - max(cliff_cut.w * smoothstep(0.0, 0.03, -ray.y), bank_within(ray));
}
