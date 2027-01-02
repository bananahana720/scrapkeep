shader_type spatial;
render_mode unshaded, blend_mix, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled;

// The mark on a rammed machine that can be thrown. An outer ring closes in on the inner one and meets it on the beat.
// Both are edged in ink, so they stand off any paint. `closes` runs from 0 to 1 on the beat; `met` is the hit itself.
uniform vec4 tone : source_color = vec4(1.0);
uniform vec4 ink : source_color = vec4(0.0, 0.0, 0.0, 1.0);
// The ball's own moves: one solid arrow head over the mark for each machine that a throw on the beat sends on.
uniform vec4 own : source_color = vec4(0.0, 1.0, 1.0, 1.0);
uniform float sends = 0.0;
uniform float closes = 0.0;
uniform float met = 0.0;
uniform float shows = 1.0;
uniform float size = 1.5;
// 1 where it marks a place: it lies on the ground there.
uniform float lies = 0.0;

void vertex() {
	vec3 at = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	MODELVIEW_MATRIX = mat4(1.0);
	vec2 to = vec2(UV.x - 0.5, 0.5 - UV.y) * 2.0 * size;
	VERTEX = at + mix(vec3(to, 0.0), (VIEW_MATRIX * vec4(to.x, 0.0, -to.y, 0.0)).xyz, lies);
}

float band(float r, float at, float wide) {
	return step(abs(r - at), wide);
}

void fragment() {
	vec2 p = vec2(UV.x - 0.5, 0.5 - UV.y) * 2.0;
	float r = length(p);
	// Four gaps in the inner ring let the machine be seen, and tell it from a danger's full ring.
	float cut = step(0.22, min(abs(p.x), abs(p.y)));
	float outer = mix(0.96, 0.5, closes);
	float on = max(band(r, 0.5, 0.025 + 0.05 * met) * max(cut, met), band(r, outer, 0.018));
	float rim = max(band(r, 0.5, 0.055 + 0.05 * met) * max(cut, met), band(r, outer, 0.04));
	// Arrow heads in a row over the rings, as wide as they are many.
	float n = floor(sends + 0.5);
	float cell = p.x / 0.3 + n * 0.5;
	vec2 h = vec2((fract(cell) - 0.5) * 0.3, p.y - 0.74);
	float in_row = step(0.0, cell) * step(cell, n);
	float head = in_row * step(-0.07, h.y) * step(abs(h.x), (0.11 - h.y) * 0.62);
	float head_rim = in_row * step(-0.1, h.y) * step(abs(h.x), (0.17 - h.y) * 0.62);
	ALBEDO = mix(mix(ink.rgb, tone.rgb, on), mix(ink.rgb, own.rgb, head), head_rim);
	ALPHA = max(rim, head_rim) * shows;
}
