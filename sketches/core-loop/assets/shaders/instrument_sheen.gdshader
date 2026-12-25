shader_type canvas_item;
render_mode blend_add;
// What the glass throws back, laid over whatever is behind it.
#include "res://assets/shaders/instrument_light.gdshaderinc"
varying vec4 ink;

void vertex() {
	ink = COLOR;
}

void fragment() {
	vec4 c = lit_by(texture(TEXTURE, UV), texture(TEXTURE, UV + vec2(0.5, 0.0)).rgb, texture(TEXTURE, UV + vec2(0.0, 0.5)).rgb,
		texture(TEXTURE, UV + vec2(0.5, 0.5)).rgb, 0.0);
	if (ink.b > 0.2 && c.a > 0.02) {
		vec2 p = (UV * 2.0 - 0.5) * vec2(2.0, -2.0);
		vec2 q = ink.b > 0.8 ? vec2(p.x / 0.65, p.y * 0.12) : p / 0.63;
		c.rgb += mirror(vec3(q, sqrt(max(0.02, 1.0 - dot(q, q))))) * c.a;
	}
	COLOR = vec4(pow(c.rgb * ink.g, vec3(1.0 / 2.2)), c.a * ink.a);
}
