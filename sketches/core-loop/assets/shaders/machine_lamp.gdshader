shader_type spatial;
render_mode unshaded, cull_back;
stencil_mode write, compare_always, 128;

// The burning glass of a machine's lamp: an even light, no halo. Warm while it looks, red for a blow.
#include "res://assets/shaders/ball_sight.gdshaderinc"

uniform vec3 warm : source_color = vec3(1.0, 0.88, 0.62);
uniform vec3 warning : source_color = vec3(1.0, 0.204, 0.125);
// 0 is warm, 1 is red, below 0 it is out. Places 0 to 2 belong to worn_surface.gdshader.
instance uniform float inst_lamp : instance_index(3) = 0.0;

varying flat vec3 ball_view;

void vertex() {
	ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
}

void fragment() {
	// While the outline warns, the whole lamp does.
	if (!IN_SHADOW_PASS && sight_open(VERTEX, VIEW, ball_view, FRAGCOORD.xy, near_kept, 1.0)) {
		discard;
	}
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 light = mix(warm, warning, clamp(inst_lamp, 0.0, 1.0)) * mix(0.72, 1.0, smoothstep(0.1, 0.7, facing));
	ALBEDO = mix(light, vec3(0.012, 0.010, 0.010), clamp(-inst_lamp, 0.0, 1.0));
}
