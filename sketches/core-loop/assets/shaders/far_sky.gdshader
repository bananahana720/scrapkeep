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

// The scans end 64 degrees up. Past HIGH the picture is mirrored over that edge, angles kept, so clouds run on across it,
// and before the pole they thin out into the clear colour of the scan's own top row.
const float HIGH = 60.0;
const float EDGE_HALF = 0.23087; // tan(half of 26 degrees), how far the edge is from the pole
const float EDGE_FAR = 0.43837; // sine of 26 degrees
const float TWIST = 0.07; // or each cloud at the edge would meet its own mirror picture
const vec3 LUMA = vec3(0.2126, 0.7152, 0.0722);

varying vec3 toward;
// The logarithm of the clear colour overhead, how it changes towards +x and +z, and the brightest place of the top row.
varying flat vec3 clear_mid;
varying flat vec3 clear_x;
varying flat vec3 clear_z;
varying flat float brightest;

float blueness(vec3 c) {
	return (c.b - c.r) / max(c.r + c.g + c.b, 1e-5);
}

// A plane fitted through the logarithms of the top row, in which blue counts more than cloud.
void read_top_row(out vec3 middle, out vec3 per_x, out vec3 per_z, out float peak) {
	const int N = 64;
	vec3 row[N];
	float mean = 0.0;
	peak = 0.0;
	for (int i = 0; i < N; i++) {
		row[i] = textureLod(sky_light, vec2((float(i) + 0.5) / float(N), 0.006), 0.0).rgb;
		float l = dot(row[i], LUMA);
		mean += l / float(N);
		peak = max(peak, l);
	}
	float sum = 0.0;
	vec2 at_mid = vec2(0.0);
	vec3 mid = vec3(0.0);
	for (int i = 0; i < N; i++) {
		float turn = (sky_turn - (float(i) + 0.5) / float(N)) * TAU;
		float w = exp(14.0 * blueness(row[i]) - 0.4 * dot(row[i], LUMA) / mean);
		sum += w;
		at_mid += w * vec2(sin(turn), cos(turn));
		mid += w * log(max(row[i], vec3(1e-4)));
	}
	at_mid /= sum;
	mid /= sum;
	vec2 spread = vec2(0.08);
	per_x = vec3(0.0);
	per_z = vec3(0.0);
	for (int i = 0; i < N; i++) {
		float turn = (sky_turn - (float(i) + 0.5) / float(N)) * TAU;
		float w = exp(14.0 * blueness(row[i]) - 0.4 * dot(row[i], LUMA) / mean) / sum;
		vec2 off = vec2(sin(turn), cos(turn)) - at_mid;
		spread += w * off * off;
		per_x += w * off.x * (log(max(row[i], vec3(1e-4))) - mid);
		per_z += w * off.y * (log(max(row[i], vec3(1e-4))) - mid);
	}
	per_x /= spread.x;
	per_z /= spread.y;
	middle = mid - at_mid.x * per_x - at_mid.y * per_z;
}

void vertex() {
	toward = VERTEX;
	vec3 middle;
	vec3 per_x;
	vec3 per_z;
	float peak;
	read_top_row(middle, per_x, per_z, peak);
	clear_mid = middle;
	clear_x = per_x;
	clear_z = per_z;
	brightest = peak;
	vec4 seen = PROJECTION_MATRIX * vec4(mat3(VIEW_MATRIX) * VERTEX * 100.0, 1.0);
	// As deep as the lens can draw. It goes first of the see-through things, so smoke stands before it.
	POSITION = vec4(seen.xy, CLIP_SPACE_FAR * seen.w, seen.w);
}

vec3 scan_at(vec2 at) {
	vec3 c = textureLod(sky_light, at, 0.0).rgb;
	return c * exp2((textureLod(sky_fine, at, 0.0).r - 0.5) * 2.0 * STOPS);
}

// `over`: 0 where the lens looks no higher than HIGH, 1 a little above it.
vec3 scan(vec3 ray, float over) {
	vec2 at = sky_uv(ray);
	if (over <= 0.0) {
		return scan_at(at);
	}
	float up = degrees(asin(clamp(ray.y, -1.0, 1.0)));
	vec2 flat_at = ray.xz / EDGE_FAR;
	vec3 relit = vec3(1.0);
	if (up > SKY_TOP) {
		float half_way = max(length(ray.xz) / (1.0 + ray.y), 0.001);
		float from = 90.0 - degrees(2.0 * atan(EDGE_HALF * EDGE_HALF / half_way));
		at.x += over * TWIST * log(EDGE_HALF / half_way);
		at.y = clamp(mix(at.y, (SKY_TOP - from) / (SKY_TOP - SKY_LOW), over), 0.004, 0.996);
		// The mirrored part comes from nearer the sun or farther from it. It takes the light of its new place, never more.
		vec2 moved = flat_at * (1.0 - cos(radians(from)) / max(length(ray.xz), 0.001));
		relit = mix(vec3(1.0), min(exp(clamp(moved.x * clear_x + moved.y * clear_z, vec3(-3.0), vec3(3.0))), vec3(1.0)), over);
	}
	vec3 c = scan_at(at) * relit;
	vec3 sky = exp(clear_mid + flat_at.x * clear_x + flat_at.y * clear_z);
	sky *= 1.0 - 0.06 * smoothstep(62.0, 86.0, up);
	// Clouds from further down are lit more brightly than any at the edge. They must not outshine it.
	float l = max(dot(c, LUMA), 1e-5);
	float knee = 0.93 * brightest;
	float more = max(l - knee, 0.0);
	float held = min(l, knee) + more * (brightest - knee) / (more + brightest - knee);
	c *= mix(1.0, held / l, over * smoothstep(63.0, 68.0, up));
	float ratio = dot(c, LUMA) / max(dot(sky, LUMA), 1e-5);
	float cloud = clamp(2.0 * ratio - 2.0, 0.0, 1.0) * clamp((blueness(sky) - blueness(c)) * 12.0, 0.0, 1.0);
	// Bright clear sky gives way first, thick cloud last.
	float early = 2.0 * (1.0 - cloud) * clamp(20.0 * ratio - 20.0, 0.0, 1.0) * smoothstep(60.0, 68.0, up);
	float left = 1.0 - smoothstep(61.0, 82.0, up + early);
	return mix(c, sky, over * (1.0 - left * left));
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
	float over = ray.y > sin(radians(HIGH)) ? smoothstep(HIGH, HIGH + 5.0, degrees(asin(min(ray.y, 1.0)))) : 0.0;
	vec3 one = scan(mix(ray, drifted(ray, (a - 0.5) * CYCLE_S), low), over);
	vec3 two = scan(mix(ray, drifted(ray, (b - 0.5) * CYCLE_S), low), over);
	vec3 c = own_look(mix(one, two, smoothstep(0.0, 1.0, mix_b)), ray.y) * sky_level;
	float haze = 1.0 - smoothstep(0.0, 0.085, ray.y);
	vec3 ground = vec3(0.17, 0.095, 0.062) * (0.25 + sky_colour * sky_energy);
	c = mix(mix(c, air_light(ray), haze), ground, earth * smoothstep(-0.012, -0.10, ray.y));
	ALBEDO = under_park_fog(c, ray, 1.0e5);
	// With the lens in the rock the sky behind (time_sky.gdshader) shows stone below the horizon and through a bank.
	ALPHA = 1.0 - max(cliff_cut.w * smoothstep(0.0, 0.03, -ray.y), bank_within(ray));
}
