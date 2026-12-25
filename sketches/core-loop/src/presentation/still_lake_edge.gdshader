shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;
#include "res://assets/shaders/world_surface.gdshaderinc"

// The strip of shore where the still lake ends: stone that has drunk water, dark, and one thin line where the water
// touches it. UV.x is how many metres the place lies up the bank, UV.y how many the wet ground runs on there.
uniform sampler2D lamp_map : repeat_disable, filter_linear_mipmap;
uniform vec4 lamp_place;
// Metres inside the drawn edge of the water, see still_lake_edge.gd.
uniform sampler2D shore_map : repeat_disable, filter_linear, hint_default_white;
uniform vec4 shore_place;
varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// A hair nearer to the eye, so the coarse ground far away does not swallow it.
	POSITION = PROJECTION_MATRIX * vec4((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz * 0.996, 1.0);
}

void fragment() {
	float up = UV.x;
	float pixel = fwidth(up);
	float dry = 0.5 + UV.y;
	float soaked = 1.0 - smoothstep(dry, dry + 2.1, up + 1.7 * (world_patch(place.xz / 2.6) - 0.5) + 0.6 * (world_patch(place.xz / 0.7) - 0.5));
	soaked *= 1.0 - smoothstep(dry + 1.7, dry + 2.3, up);
	float wide = max(0.05 + 0.05 * world_patch(place.xz / 0.6), pixel * 1.1);
	float line = smoothstep(-pixel - 0.02, 0.0, up) * (1.0 - smoothstep(wide * 0.5, wide, up)) * (0.45 + 0.55 * world_patch(place.xz / 2.3));
	// Where the drawn water stays back from the bank, no line may stand at the foot of the bank.
	// It comes and goes along the shore, or it would read as one ruled rim.
	line *= smoothstep(0.38, 0.62, world_patch(place.xz / 11.0));
	line *= smoothstep(-0.6, 0.2, textureLod(shore_map, (place.xz - shore_place.xy) * shore_place.zw, 0.0).r);
	float lamplight = textureLod(lamp_map, (place.xz - lamp_place.xy) * lamp_place.zw, 4.0).r;
	ALBEDO = mix(vec3(0.0035, 0.0032, 0.0026), vec3(0.115, 0.098, 0.076) * (0.45 + 2.0 * lamplight), line);
	ALPHA = max(soaked * smoothstep(-0.2, 0.0, up) * 0.62, line * 0.85);
}
