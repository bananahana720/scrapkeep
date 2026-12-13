shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 tone : source_color;
uniform vec2 centre;
uniform vec2 axis;
uniform bool burst;
uniform float spacing_m;
uniform sampler2D foam : repeat_enable, filter_linear_mipmap;

varying vec2 site;
varying float slope;

void vertex() {
	vec2 offset = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz - centre;
	site = vec2(dot(offset, axis), dot(offset, vec2(-axis.y, axis.x)));
	slope = abs(NORMAL.y);
}

void fragment() {
	float ink = texture(foam, site * vec2(0.034, 0.071)).g;
	float grain = smoothstep(0.04, 0.79, ink);
	float front = burst ? length(site) : site.y + 0.74 * sin(site.x * 0.42);
	float phase = front / spacing_m + 0.04 * ink;
	float aa = clamp(fwidth(phase) * 0.64, 0.002, 0.15);
	float d = fract(phase + 0.5) - 0.5;
	float crest = 1.0 - smoothstep(0.026 - aa, 0.026 + aa, abs(d));
	float curl = 1.0 - smoothstep(0.012 - aa, 0.012 + aa, abs(d + 0.079));
	float wash = smoothstep(-0.26, -0.03, d) * (1.0 - smoothstep(-aa, aa, d));
	ALBEDO = mix(tone.rgb, vec3(1.0, 0.81, 0.49), crest * grain * 0.63);
	ALPHA = smoothstep(0.21, 0.65, slope) * (0.009 + 0.14 * wash * grain
		+ 0.65 * crest * (0.43 + 0.57 * grain) + 0.55 * curl * grain);
}
