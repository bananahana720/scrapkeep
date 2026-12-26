shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

#include "res://assets/materials/highdraft/tick_whip.gdshaderinc"

// Sailcloth sewn from long strips. UV is metres across and along the way a ball rolls over it.
// COLOR.r is how far a point hangs free: 0 on the pulled-tight sheet, 1 at the loose end of a hanging cloth.
uniform sampler2D weave : source_color, repeat_enable, filter_linear_mipmap_anisotropic, hint_default_white;
uniform vec3 canvas : source_color = vec3(0.95, 0.83, 0.64);
uniform vec3 madder : source_color = vec3(0.66, 0.24, 0.15);
uniform vec3 indigo : source_color = vec3(0.22, 0.34, 0.47);
uniform vec3 ochre : source_color = vec3(0.80, 0.55, 0.24);
uniform vec3 thread : source_color = vec3(0.30, 0.20, 0.15);
uniform float strip_m = 5.0;
// 1: lightning has burnt it. The sheet is scorched and keeps whole, the loose ends have holes.
uniform float burnt = 0.0;
// Where thirty years of balls came down: across, along, half width, half length.
uniform vec4 dent = vec4(0.0, 26.0, 7.0, 13.0);
// A lamp behind the cloth: across, along, how far it shines, how bright.
uniform vec4 lamp = vec4(0.0, 0.0, 1.0, 0.0);
uniform vec3 across = vec3(1.0, 0.0, 0.0);
uniform vec3 along = vec3(0.0, 0.0, 1.0);

varying float loose;

#include "res://assets/shaders/chase_clearance.gdshaderinc"

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float soft(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(0.0, 1.0, p - i);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// A line of the given half width, faded where it gets thinner than a pixel.
float line(float d, float half_w, float px) {
	return (1.0 - smoothstep(half_w, half_w + px, abs(d))) * clamp(half_w * 2.0 / px, 0.0, 1.0);
}

void vertex() {
	loose = COLOR.r;
	float sway = sin(TIME * 1.15 + UV.x * 0.37) + 0.5 * sin(TIME * 2.3 + UV.x * 0.9 + UV.y * 0.25);
	VERTEX += NORMAL * loose * loose * sway * 0.7 + tick_whip(NORMAL, loose);
}

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	vec2 px = max(fwidth(UV), vec2(0.0001));
	float strip = floor(UV.x / strip_m);
	float in_strip = UV.x - (strip + 0.5) * strip_m;
	float pick = hash(vec2(strip, 3.0));
	vec3 cloth = canvas * mix(0.86, 1.06, hash(vec2(strip, 9.0)));
	cloth = mix(cloth, ochre, step(0.76, pick) * 0.55);

	// Patches: weathered linen or ochre canvas sewn on with a border of stitches (no bright red/blue patchwork).
	vec2 cell = vec2(strip, floor(UV.y / 6.5));
	vec2 size = vec2(strip_m * mix(0.26, 0.42, hash(cell + 4.0)), mix(1.3, 2.7, hash(cell + 7.0)));
	vec2 from = vec2(in_strip, UV.y - (cell.y + 0.5) * 6.5) - vec2(0.4, 0.5) * (hash(cell + 11.0) - 0.5);
	vec2 inside = size - abs(from);
	float edge = min(inside.x, inside.y);
	float patched = step(0.76, hash(cell + 1.0)) * smoothstep(0.0, max(px.x, px.y), edge);
	float kind = hash(cell + 2.0);
	vec3 piece = kind < 0.50 ? mix(ochre, canvas, 0.35) : (kind < 0.80 ? canvas * 1.08 : canvas * 0.82);
	cloth = mix(cloth, mix(piece, canvas, 0.25), patched);
	float stitch = patched * line(edge - 0.16, 0.035, px.x);

	// Seams between the strips: a folded edge and two rows of thread.
	float to_seam = strip_m * 0.5 - abs(in_strip);
	float seam = line(to_seam, 0.09, px.x);
	stitch = max(stitch, line(to_seam - 0.24, 0.03, px.x));
	cloth = mix(cloth, cloth * 0.52, seam);
	cloth = mix(cloth, thread, stitch * 0.7);

	// Worn where they land, and streaked the way they roll on.
	vec2 worn_at = (UV - dent.xy) / dent.zw;
	float hollow = exp(-dot(worn_at, worn_at) * 1.4) * (1.0 - loose);
	float streaks = smoothstep(0.35, 0.9, soft(vec2(UV.x * 1.7, UV.y * 0.09)));
	// Folds run out from the hollow, where the cloth is stretched over it.
	float ring = smoothstep(0.25, 0.8, length(worn_at)) * (1.0 - smoothstep(1.1, 2.1, length(worn_at))) * (1.0 - loose);
	float fold = soft(vec2(atan(worn_at.y, worn_at.x) * 5.1, 2.0)) - 0.5;
	cloth *= (1.0 - hollow * (0.34 + 0.28 * streaks)) * (1.0 + ring * fold * 0.55);
	float grime = soft(UV * 0.11) * 0.6 + soft(UV * 0.43) * 0.4;
	cloth *= mix(0.80, 1.08, grime);

	if (burnt > 0.0) {
		float heat = soft(UV * vec2(0.23, 0.17) + 13.0) * 0.62 + soft(UV * 0.8 + 5.0) * 0.38;
		// Fire eats a loose cloth from below.
		float holds = mix(0.90, 0.50, loose) + (1.0 - loose) * 0.4;
		if (heat > holds) { discard; }
		cloth = mix(cloth, vec3(0.018, 0.017, 0.018), burnt * smoothstep(min(holds, 0.72) - 0.16, min(holds, 0.72) - 0.03, heat));
	}

	float near = 1.0 - smoothstep(0.25, 1.2, max(px.x, px.y));
	float close_2m = 1.0 - smoothstep(0.02, 0.14, max(px.x, px.y));
	float warp_weft = sin(UV.x * 165.0) * sin(UV.y * 165.0) * 0.08 * close_2m;
	cloth *= mix(vec3(1.0), texture(weave, UV * 0.25).rgb * 1.22, 0.55 * near) * (1.0 + warp_weft);

	// It sags between its seams, creases where it is pulled, and dips where it is worn.
	float rope_fold = sin(6.28318 * (UV.x / strip_m) * 2.0) * 0.14 * (1.0 - smoothstep(0.0, 0.65, to_seam));
	float slope_x = 0.22 * sin(6.28318 * in_strip / strip_m) * (1.0 - 0.5 * loose) + rope_fold;
	float crease = soft(vec2(UV.x * 0.9 + UV.y * 0.22, UV.y * 0.16)) - soft(vec2(UV.x * 0.9 + UV.y * 0.22 + 0.35, UV.y * 0.16));
	slope_x += crease * 0.55 * near;
	vec2 dip = hollow * worn_at * 0.75;
	vec3 bend = across * (slope_x - dip.x) - along * dip.y;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(bend, 0.0)).xyz);

	ALBEDO = cloth;
	ROUGHNESS = mix(0.95, 0.70, hollow);
	SPECULAR = 0.16;
	BACKLIGHT = cloth * mix(0.28, 0.52, loose);
	// Sunlight comes through cloth, so its shaded side glows a little.
	EMISSION = cloth * mix(vec3(0.115, 0.082, 0.050), vec3(0.27, 0.185, 0.11), loose);
	vec2 to_lamp = (UV - lamp.xy) / lamp.z;
	float flicker = 0.88 + 0.12 * sin(TIME * 2.1) * sin(TIME * 3.7 + 1.0);
	EMISSION += cloth * vec3(1.0, 0.62, 0.26) * exp(-dot(to_lamp, to_lamp)) * lamp.w * flicker;
}
