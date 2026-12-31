shader_type canvas_item;
render_mode unshaded;

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_nearest;
// ColourHelp.shown() is the same sum on the processor; both take their numbers from there.
uniform vec2 pure;
uniform vec2 vivid;
uniform vec2 cool;
uniform vec2 bright;
uniform vec3 danger;
uniform vec3 mine;

vec3 light_of(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

vec3 screen_of(vec3 c) {
	return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c));
}

void fragment() {
	vec3 c = light_of(texture(screen, SCREEN_UV).rgb);
	float over = c.r - max(c.g, c.b);
	float red = max(smoothstep(pure.x, pure.y, over / max(c.r, 0.001)) * smoothstep(0.04, 0.12, c.r), smoothstep(vivid.x, vivid.y, over));
	float most = max(c.g, c.b);
	float teal = smoothstep(cool.x, cool.y, (min(c.g, c.b) - c.r) / max(most, 0.001)) * smoothstep(bright.x, bright.y, most);
	c = mix(c, c.r * danger, red);
	c = mix(c, c * mine, teal);
	COLOR = vec4(screen_of(clamp(c, 0.0, 1.0)), 1.0);
}
