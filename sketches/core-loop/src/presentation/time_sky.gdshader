shader_type sky;

// A panorama under the stage's time of day (world_look.gd TIME_ROWS "sky" values). The zenith and
// horizon tints grade it, recolor pulls it toward the tints' own hue, highlight caps the painted
// sun so a noon disc never shows at dusk, and the glow warms the horizon under the day's sun.
// The defaults (white tints, no recolor, no glow, no cap) draw the panorama unchanged, exactly as
// a PanoramaSkyMaterial does. No TIME or POSITION: the radiance map re-renders only on a change.
uniform sampler2D panorama : filter_linear, source_color, hint_default_black;
uniform vec3 top_tint : source_color = vec3(1.0);
uniform vec3 horizon_tint : source_color = vec3(1.0);
uniform float recolor = 0.0;
uniform float highlight = 65504.0;
uniform vec3 glow : source_color = vec3(0.0);
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform float energy = 1.0;
// 1 in a look that brings its own sky. The far land's scan then takes these values too (far_land.gd).
uniform float own_sky = 0.0;
// Lifts the low sky on the side away from the sun (full from 80 degrees off its bearing, fading out by 53; full at the horizon, half at
// about 24 degrees up, none by 53), in the drawn
// background only: the radiance pass skips it, so the ambient and reflections the ground takes from the sky do not rise with it.
uniform float away_lift = 0.0;
// How bright the stars of a night are, in the drawn background only. They do not twinkle: the sky is drawn again only on a change.
uniform float stars = 0.0;

float star_grain(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

// One star at most in each cell of a cube round the eye. Few are bright, most are faint, and they crowd along one broad band.
vec3 star_field(vec3 way, float cells) {
	vec3 a = abs(way);
	float side = max(a.x, max(a.y, a.z));
	vec3 on = way / side;
	vec2 face = a.x == side ? on.yz : (a.y == side ? on.xz : on.xy);
	float which = a.x == side ? 1.0 : (a.y == side ? 2.0 : 3.0);
	which *= sign(a.x == side ? way.x : (a.y == side ? way.y : way.z));
	vec2 p = face * cells;
	vec2 cell = floor(p);
	float odd = star_grain(vec3(cell, which * 17.0 + cells));
	vec2 seat = 0.2 + 0.6 * vec2(star_grain(vec3(cell + 7.7, which)), star_grain(vec3(cell - 3.1, which)));
	float band = exp(-14.0 * pow(dot(way, normalize(vec3(0.55, 0.42, -0.72))), 2.0));
	float bright = pow(odd, 24.0) * (0.45 + 0.75 * band) + 0.8 * step(0.996, odd);
	float pixel = max(length(fwidth(p)), 0.002);
	// As wide as a pixel or two however fine the picture is.
	float r = pixel * (0.6 + 0.6 * step(0.996, odd));
	float spot = 1.0 - smoothstep(r * 0.4, r * 1.25, length(p - cell - seat));
	vec3 tone = mix(vec3(0.72, 0.84, 1.0), vec3(1.0, 0.9, 0.76), star_grain(vec3(cell + 1.9, which)));
	return tone * bright * spot;
}

// World-locked stone sits behind every solid pixel, including the shell.
#include "res://assets/shaders/bank_within.gdshaderinc"

void sky() {
	vec3 c = min(texture(panorama, SKY_COORDS).rgb, vec3(highlight));
	float lum = dot(c, vec3(0.2126, 0.7152, 0.0722));
	vec3 tint = mix(horizon_tint, top_tint, smoothstep(-0.05, 0.6, EYEDIR.y));
	c = mix(c, vec3(lum), recolor) * tint;
	float toward = max(dot(EYEDIR, normalize(sun_dir)), 0.0);
	float low = 1.0 - smoothstep(0.0, 0.45, EYEDIR.y);
	c += glow * (pow(toward, 4.0) * low + pow(toward, 48.0));
	if (!AT_CUBEMAP_PASS && away_lift > 0.0) {
		vec2 eye_h = EYEDIR.xz / max(length(EYEDIR.xz), 1e-4);
		vec2 sun_h = sun_dir.xz / max(length(sun_dir.xz), 1e-4);
		float away = 1.0 - smoothstep(0.17, 0.6, dot(eye_h, sun_h));
		c *= 1.0 + away_lift * away * (1.0 - smoothstep(0.0, 0.8, EYEDIR.y));
	}
	if (!AT_CUBEMAP_PASS && stars > 0.0 && EYEDIR.y > 0.0) {
		vec3 lights = star_field(EYEDIR, 34.0) + 0.6 * star_field(EYEDIR.zxy, 71.0);
		float band = exp(-14.0 * pow(dot(EYEDIR, normalize(vec3(0.55, 0.42, -0.72))), 2.0));
		lights += vec3(0.030, 0.036, 0.052) * band;
		// The haze over the horizon takes the faint ones.
		c += lights * stars * smoothstep(0.02, 0.42, EYEDIR.y) / max(energy, 0.01);
	}
	COLOR = c * energy;
	if (!AT_CUBEMAP_PASS && cliff_cut.w > 0.0) {
		// Custom fog is applied after distance haze. Treat the stone as near.
		FOG = vec4(bank_stone(EYEDIR), max(cliff_cut.w * smoothstep(0.0, 0.03, -EYEDIR.y), bank_within(EYEDIR)));
	}
}
