shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// The fine dust that hangs over the road in the evening, in low banks that always face the lens.
#include "res://assets/shaders/world_surface.gdshaderinc"
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 home = vec3(0.0);
uniform vec3 shade : source_color = vec3(0.40, 0.36, 0.46);
uniform vec3 lamplight : source_color = vec3(1.0, 0.66, 0.36);
// Where the gate's lamps fall, and how far their light carries in the dust.
uniform vec3 lamp = vec3(0.0, 3.0, -62.0);
uniform float lamp_m = 17.0;
uniform float thick = 0.17;

varying vec3 place;
varying float bank;

void vertex() {
	vec3 middle = MODEL_MATRIX[3].xyz;
	vec2 to = CAMERA_POSITION_WORLD.xz - middle.xz;
	vec2 side = normalize(vec2(to.y, -to.x) + vec2(1e-4, 0.0));
	float drift = sin(TIME * 0.07 + INSTANCE_CUSTOM.x * TAU) * 1.6;
	vec3 at = middle + vec3(side.x, 0.0, side.y) * (VERTEX.x * length(MODEL_MATRIX[0].xyz) + drift) + vec3(0.0, VERTEX.y * length(MODEL_MATRIX[1].xyz), 0.0);
	place = at - home;
	bank = INSTANCE_CUSTOM.x;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(at, 1.0)).xyz;
}

void fragment() {
	vec2 u = UV * 2.0 - 1.0;
	vec4 seen = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_texture, SCREEN_UV).r, 1.0);
	float behind = -seen.z / seen.w + VERTEX.z;
	vec2 flow = vec2(place.x + place.z, place.y * 2.4) * 0.19 + bank * 17.0 - TIME * vec2(0.035, 0.008);
	float puff = 0.6 * world_patch(flow) + 0.4 * world_patch(flow * 2.7 + 3.0);
	float body = smoothstep(1.0, 0.1, length(u * vec2(1.0, 0.9))) * smoothstep(0.22, 0.72, puff);
	float lit = exp(-dot(place - lamp, place - lamp) / (lamp_m * lamp_m));
	ALBEDO = mix(shade * 0.55, lamplight * 0.9, lit);
	ALPHA = thick * (1.0 + 0.9 * lit) * body * smoothstep(0.0, 2.2, behind) * smoothstep(5.0, 14.0, -VERTEX.z);
}
