shader_type spatial;
render_mode unshaded, cull_front, blend_mix, depth_draw_never, depth_test_disabled, fog_disabled;

uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D skylight : repeat_disable, filter_linear_mipmap;
// Metres of horizontal throw per metre of height, then the atlas cell.
instance uniform vec4 projection;
instance uniform float strength;
varying flat vec3 centre;
varying flat vec3 inverse_size;
varying flat float fade;

void vertex() {
	centre = MODELVIEW_MATRIX[3].xyz;
	inverse_size = 1.0 / vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	float range_m = length(centre) - 0.5 * length(1.0 / inverse_size.xz);
	fade = strength * (1.0 - smoothstep(130.0, 215.0, range_m));
}

void fragment() {
	// The pool, the bank and the rider share a single light cut. Reconstruct
	// the nearest opaque point even with the camera inside the projected hull.
	float z = texture(scene_depth, SCREEN_UV).r;
	if (z <= 0.0 || fade <= 0.0) {
		discard;
	}
	vec4 hit = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	vec3 p = mat3(INV_VIEW_MATRIX) * (hit.xyz / max(0.00001, hit.w) - centre);
	vec3 box = abs(p * inverse_size);
	vec2 uv = (p.xz + projection.xy * p.y) * inverse_size.xz + 0.5;
	float edge = max(max(box.x, box.z), max(abs(uv.x - 0.5), abs(uv.y - 0.5)));
	if (box.y >= 0.5 || edge >= 0.497) {
		discard;
	}
	// Red stores the highest casting surface in metres relative to the
	// crossing. Green is its silhouette, blue the wider penumbra.
	vec3 mask = textureLod(skylight, (projection.zw + uv) * 0.5, 0.0).rgb;
	float drop = 128.0 * mask.r - 16.0 - p.y;
	if (drop <= 0.8 || mask.g + mask.b <= 0.0) {
		discard;
	}
	float below = smoothstep(0.8, 3.6, drop) * (1.0 - smoothstep(0.36, 0.5, box.y));
	float shade = mix(mask.g, mask.b, 0.14 + 0.24 * smoothstep(12.0, 62.0, drop));
	// Luminous cool canyon shelter tone so shadows read deep while keeping water and pilot legible.
	ALBEDO = vec3(0.014, 0.044, 0.086);
	ALPHA = clamp(fade * below * shade * (1.0 - smoothstep(0.45, 0.497, edge)), 0.0, 0.72);
}
