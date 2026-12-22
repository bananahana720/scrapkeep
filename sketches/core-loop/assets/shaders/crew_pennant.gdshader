// A crew's pennant and the shape sewn on it: both stir in one wave that grows from the hoist to the tail.
shader_type spatial;
render_mode cull_disabled;
#include "res://assets/shaders/chase_clearance.gdshaderinc"

uniform vec4 paint : source_color;
// Where this mesh's own middle sits, in metres from the hoist.
uniform float along_m = 0.0;
uniform float length_m = 3.4;
uniform float stir = 1.0;

varying vec3 cloth;

void vertex() {
	float x = VERTEX.x + along_m;
	float share = clamp(x / length_m, 0.0, 1.0);
	float swell = x * 2.4 - TIME * 5.5 * stir;
	float ripple = x * 5.3 + VERTEX.y * 2.1 - TIME * 8.7 * stir;
	cloth = vec3(x, VERTEX.y, 0.0);
	VERTEX.z += (sin(swell) * 0.22 + sin(ripple) * 0.05) * share;
	VERTEX.y -= share * share * 0.3;
	NORMAL = normalize(NORMAL - vec3((cos(swell) * 0.53 + cos(ripple) * 0.27) * share * NORMAL.z, 0.0, 0.0));
}

float grain(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = smoothstep(0.0, 1.0, fract(p));
	vec4 h = fract(sin(vec4(dot(cell, vec2(12.9898, 78.233)), dot(floor(cell + vec2(1.5, 0.5)), vec2(12.9898, 78.233)),
			dot(floor(cell + vec2(0.5, 1.5)), vec2(12.9898, 78.233)), dot(floor(cell + 1.5), vec2(12.9898, 78.233)))) * 43758.5453);
	return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y);
}

void fragment() {
	if (chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
	// Weather stains, darker toward the fly where it has flogged.
	float stain = grain(cloth.xy * 2.3) * 0.65 + grain(cloth.xy * 9.0) * 0.35;
	ALBEDO = paint.rgb * (0.68 + 0.42 * stain) * (1.0 - 0.25 * smoothstep(0.5, 1.0, cloth.x / length_m));
	ROUGHNESS = 0.95;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
