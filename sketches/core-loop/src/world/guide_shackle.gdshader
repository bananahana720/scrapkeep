shader_type spatial;
render_mode cull_back, depth_draw_opaque;

#include "res://assets/shaders/chase_clearance.gdshaderinc"
#include "res://src/world/guide_shackle.gdshaderinc"

// Off where the shackle has a twin that thins (hoop_fade.gd).
uniform bool cuts = true;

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
	if (cuts && chase_cut(v_eye, VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
}
