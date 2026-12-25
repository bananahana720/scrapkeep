shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

// The edge line of a park event: flat ground only, so it keeps one width where the ground steps, with a dark
// rim along its outer border.

uniform vec4 tone : source_color;
uniform vec4 rim_tone : source_color;
uniform vec2 centre;
uniform vec2 axis;
uniform vec2 half;

varying vec2 site;
varying float level;

void vertex() {
	vec2 offset = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz - centre;
	site = vec2(dot(offset, axis), dot(offset, vec2(-axis.y, axis.x)));
	level = abs(NORMAL.y);
}

void fragment() {
	// The face of a step would draw the line as a bar as tall as the step.
	if (level < 0.6) {
		discard;
	}
	vec2 inside = half - abs(site);
	float d = min(inside.x, inside.y);
	// The rim takes a third of the line at most: on dark ground the red has to carry it.
	ALBEDO = d < clamp(1.5 * fwidth(d), 0.07, 0.1) ? rim_tone.rgb : tone.rgb;
}
