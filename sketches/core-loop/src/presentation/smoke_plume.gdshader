shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Smoke off a flame: one leaning body that starts thin, widens steadily and goes to pale rags at its end. SmokeColumn drives it like smoke_column.gdshader
// and gives it the same mesh. Its cards share one pattern that lies on the body itself and climbs with them, so
// neighbours have the same edge and no card shows its own outline.

#include "res://assets/shaders/far_depth.gdshaderinc"

uniform sampler2D erosion : filter_linear_mipmap, repeat_enable;
uniform vec4 shade : source_color;
uniform vec4 light_side : source_color;
// What it looks like right over the flame, and how far up the flame reaches it.
uniform vec4 foot : source_color;
uniform float lit = 0.05;
// What it looks like where it is nearly gone.
uniform vec4 pale : source_color = vec4(0.45, 0.45, 0.47, 1.0);
uniform vec3 to_sun;
uniform vec3 wind;
uniform vec3 rise;
uniform vec3 tip = vec3(0.0);
uniform float width;
uniform float neck = 1.6;
uniform float crowd = 1.6;
uniform float shown = 0.012;
// How many cards the mesh has.
uniform float cards = 48.0;
// From this share of the way up the smoke thins, pales and tears.
uniform float tail = 0.3;
uniform float surge;
uniform float travel;
uniform float pressure;
uniform float release;
uniform float strength = 1.0;
uniform float motion = 1.0;

varying vec2 card;
varying vec3 light_dir;
varying vec2 across_dir;
varying float across;
varying float height;
varying float opacity;
varying float steam;
varying float card_height;
// Where the body's axis passes behind this pixel, the pixel's metres beside it, and how much nearer the axis comes there.
varying float seen_height;
varying float seen_across;
varying float nearer;

float wide(float h) {
	return (neck + 51.0 * pow(h, 0.8)) * width * (1.0 + pressure * surge * 0.5);
}

void vertex() {
	// Each card keeps its place in the row, or the order they are drawn in would run up the smoke as a seam. The pattern
	// is the same on every card, so nobody sees one go back.
	float h = pow(VERTEX.y + fract(travel * cards) / cards, crowd);
	float spread = wide(h);
	vec3 centre = rise * h + wind * h * h + tip * (1.0 - h);
	centre += (wind * (0.38 + 0.36 * h) + vec3(0.0, 72.0, 0.0)) * motion * release;
	vec3 way = mat3(VIEW_MATRIX) * (rise + wind * 2.0 * h - tip);
	// Seen along the body there is no across. Any will do.
	across_dir = length(way.xy) > 1.0 ? normalize(vec2(way.y, -way.x)) : vec2(1.0, 0.0);
	card = VERTEX.xz * 2.0;
	vec2 off = card * spread * 1.15;
	across = dot(off, across_dir) / spread;
	height = h + dot(off, normalize(way).xy) / length(way);
	vec4 eye = MODELVIEW_MATRIX * vec4(centre, 1.0);
	float scale = length(MODEL_MATRIX[0].xyz);
	float away = max(-eye.z / scale, 1.0);
	vec2 along = way.xy + eye.xy / scale / away * way.z;
	float metres = max(length(along), 1.0);
	along /= metres;
	card_height = h;
	seen_height = h + dot(off, along) / metres;
	seen_across = dot(off, vec2(along.y, -along.x));
	nearer = way.z / away;
	eye.xy += off * scale;
	POSITION = far_place(eye, PROJECTION_MATRIX);
	light_dir = mat3(VIEW_MATRIX) * to_sun;
	steam = smoothstep(h, h + 0.14, release * 2.7);
	opacity = smoothstep(0.0, shown, h) * (1.0 - smoothstep(0.9, 1.0, h));
	opacity *= smoothstep(release * 0.75 - 0.12, release * 0.75 + 0.08, h);
}

void fragment() {
	// Travel starts again at 0, so the pattern repeats a whole number of times over it.
	float climbed = pow(max(height, 0.0), 1.0 / crowd) - travel;
	float big = texture(erosion, vec2(across * 0.13 + 0.3, climbed * 2.0 + 0.1)).r;
	float mid = texture(erosion, vec2(across * 0.24 + 0.63, climbed * 4.0 + 0.4)).r;
	float small = texture(erosion, vec2(across * 0.55 + 0.1, climbed * 9.0)).r;
	float x = across + (big - 0.55) * 0.55;
	float lump = max((0.58 - mid) * 0.62 + (0.58 - small) * 0.2, -0.2);
	float body = 1.0 - smoothstep(0.32, 0.8, abs(x) - lump);
	// Seen from below the cards lie far behind one another. The rags keep their shape because every card asks for the
	// same place on the axis.
	float h = max(seen_height, 0.0);
	float beside = seen_across * max(1.0 - nearer * (seen_height - card_height), 0.3) / wide(h);
	float old = smoothstep(tail, 1.0, h);
	float risen = pow(h, 1.0 / crowd) - travel;
	float rag = texture(erosion, vec2(beside * 0.16 + 0.4, risen * 2.0 + 0.2)).r * 0.6
			+ texture(erosion, vec2(beside * 0.34 + 0.1, risen * 5.0)).r * 0.4;
	float torn = mix(-0.25, 0.8, old);
	body *= smoothstep(torn - 0.2, torn + 0.2, rag - 0.3 * beside * beside * old);
	body *= 1.0 - 0.8 * smoothstep(tail, tail + 0.35, h);
	vec3 normal = normalize(vec3(across_dir * x * 1.2 + vec2(big - 0.55, 0.58 - small) * 0.4, max(0.15, 1.0 - x * x)));
	float lighting = smoothstep(-0.58, 0.9, dot(normal, light_dir) + lump * 0.5);
	// The light of the flame fades out slowly. Each pixel asks for its own place, or it would end with the outline of a card.
	float root = pow(clamp(1.0 - h / (lit * 2.4), 0.0, 1.0), 2.5);
	vec3 smoke = mix(mix(shade.rgb, light_side.rgb, lighting), foot.rgb, root * mix(0.45, 1.0, lighting));
	smoke = mix(smoke, pale.rgb, old * 0.8);
	ALBEDO = mix(smoke, mix(vec3(0.53, 0.62, 0.7), vec3(1.3, 1.34, 1.4), lighting), steam);
	ALPHA = body * (1.0 - smoothstep(0.3, 1.0, length(card))) * opacity * strength * (0.5 + 0.15 * pressure)
			* (1.0 - smoothstep(0.25, 1.0, release));
}
