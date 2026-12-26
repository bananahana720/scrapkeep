shader_type canvas_item;
render_mode blend_add;
// A magic eye: the lit fan closes over the shadow as the charge comes in.
// Red is the charge, green how hot it burns, blue one while the tool works.
varying vec4 ink;
uniform vec3 phosphor = vec3(0.16, 0.95, 0.72);

void vertex() {
	ink = COLOR;
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float turn = abs(atan(p.x, -p.y)) / PI;
	float edge = fwidth(turn) * 1.5 + 0.004;
	float open = smoothstep(ink.r + edge, ink.r - edge, turn) * step(0.002, ink.r);
	open = max(open, step(0.999, ink.r));
	float ring = smoothstep(0.47, 0.51, r) * smoothstep(1.0, 0.95, r);
	float streak = 0.86 + 0.14 * sin(turn * 190.0 + sin(turn * 61.0) * 2.0);
	float deep = mix(1.25, 0.62, smoothstep(0.5, 1.0, r));
	float sweep = 1.0 + ink.b * 0.35 * sin(r * 26.0 - TIME * 14.0);
	float glow = ring * mix(0.05, 1.0, open) * streak * deep * sweep;
	COLOR = vec4(phosphor * glow * ink.g + vec3(0.25) * open * ring * ink.g * ink.g, ink.a);
}
