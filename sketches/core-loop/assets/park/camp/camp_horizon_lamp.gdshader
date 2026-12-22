shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, shadows_disabled, blend_add, depth_draw_never;

// A lamp burning on those works: a card that faces the lens, a bright middle in the glow the haze gives it.
// UV is the corner, UV2 the half width in metres and the lamp's own moment.
#include "res://assets/shaders/far_depth.gdshaderinc"

uniform vec3 glow : source_color = vec3(1.0, 0.66, 0.34);
uniform float energy = 3.0;

varying float beat;

void vertex() {
	vec4 seen = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	seen.xy += (UV - 0.5) * 2.0 * UV2.x;
	beat = 0.9 + 0.1 * sin(TIME * 0.7 + UV2.y * 40.0);
	POSITION = far_place(seen, PROJECTION_MATRIX);
}

void fragment() {
	float off = length(UV - 0.5) * 2.0;
	float lit = smoothstep(0.34, 0.10, off) + 0.16 * pow(max(1.0 - off, 0.0), 2.0);
	ALBEDO = glow * energy * lit * beat;
}
