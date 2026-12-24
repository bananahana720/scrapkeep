shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back;

// A slow warm pulse on the ring of a cable that runs. From the far side of a bowl the whole ring lights up; close by
// only its painted bars do, and the ring shows what it is made of.
#include "res://assets/shaders/hoop_mark.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"

uniform vec4 light : source_color = vec4(1.0, 0.86, 0.56, 1.0);
uniform float strength = 1.6;
uniform float seconds = 2.4;
// Reduced motion: the ring just stays lit.
uniform float beat : hint_range(0.0, 1.0) = 1.0;

varying vec3 at;

void vertex() {
	at = VERTEX;
}

void fragment() {
	if (chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
	float swell = 0.5 - 0.5 * cos(TAU * TIME / seconds);
	float far = smoothstep(45.0, 130.0, length(VERTEX));
	ALBEDO = light.rgb * strength * mix(0.6, 0.12 + 0.88 * swell, beat) * max(far, 0.45 * hoop_mark(at));
}
