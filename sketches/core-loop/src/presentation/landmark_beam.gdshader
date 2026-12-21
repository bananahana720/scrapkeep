shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, fog_disabled, shadows_disabled, depth_draw_never;

uniform vec4 tint : source_color;
uniform float layer_alpha;
uniform float distance_fade = 1.0;

void fragment() {
	float facing = clamp(abs(dot(normalize(NORMAL), VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - facing, 3.0);
	float column = facing * facing * (1.0 - fresnel);
	float plume = smoothstep(0.0, 0.55, UV.y) * (1.0 - smoothstep(0.95, 1.0, UV.y));
	ALBEDO = mix(tint.rgb, vec3(1.0), 0.24 * column);
	ALPHA = 0.46 * layer_alpha * column * plume * distance_fade;
}
