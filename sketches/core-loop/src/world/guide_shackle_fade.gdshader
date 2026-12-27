shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;

// The same shackle, thinned as one piece.
#include "res://src/world/guide_shackle.gdshaderinc"

instance uniform float hoop_alpha = 1.0;

void fragment() {
	vec3 albedo;
	vec3 glow;
	float rough;
	float metal;
	shackle(v_is_enamel, v_local, focus, albedo, glow, rough, metal);
	ALBEDO = albedo;
	EMISSION = glow;
	ROUGHNESS = rough;
	METALLIC = metal;
	ALPHA = clamp(hoop_alpha, 0.0, 1.0);
}
