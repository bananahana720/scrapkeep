shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix;

// Soft Fresnel-faded rising air column for geyser vents and thermals.
// Replaces hard-edged flat translucent cones so vents read as moving air from every angle.
uniform vec4 tint : source_color = vec4(0.90, 0.96, 0.94, 1.0);
uniform float alpha = 0.42;
uniform float half_height = 5.0;
uniform float speed = 1.6;
uniform float streak_freq = 7.0;
// Where up the column the air starts to fade away, as a share of its height.
uniform float fades_from = 0.58;
// Tiring air (src/world/rising_air.gd): thinner, and this many seconds behind.
uniform float shown = 1.0;
uniform float lag_s = 0.0;

varying float v_up;
varying float v_angle;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	return noise(p) * 0.6 + noise(p * 2.17 + vec2(3.1, 7.4)) * 0.28 + noise(p * 4.23 + vec2(9.2, 1.7)) * 0.12;
}

void vertex() {
	v_up = clamp((VERTEX.y + half_height) / max(half_height * 2.0, 0.001), 0.0, 1.0);
	v_angle = atan(VERTEX.x, VERTEX.z);
}

void fragment() {
	// Soft silhouette fade so cone sides never read as hard polygon edges.
	float facing = pow(clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 1.45);
	// Hide flat top/bottom caps completely.
	float ends = smoothstep(0.03, 0.22, v_up) * smoothstep(1.0, fades_from, v_up);
	float u = (v_angle / 6.2831853 + 0.5) * streak_freq;
	float t = (TIME - lag_s) * speed;
	float swirl = sin(v_up * 5.0 - t * 1.4) * 0.45;
	float wisp = fbm(vec2(u + swirl, v_up * 3.4 - t));
	float fine = fbm(vec2(u * 2.0 - swirl * 0.7, v_up * 6.2 - t * 1.55));
	float streaks = smoothstep(0.24, 0.86, wisp * 0.68 + fine * 0.32);
	float body = (0.28 + 0.92 * streaks) * facing * ends;
	// Brighter cool air core at bottom, fading wispy aloft.
	ALBEDO = mix(tint.rgb * 1.06, tint.rgb * 0.88, v_up);
	ALPHA = clamp(body * alpha * shown, 0.0, 0.72);
}
