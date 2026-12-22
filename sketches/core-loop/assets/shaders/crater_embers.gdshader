shader_type spatial;
render_mode unshaded, shadows_disabled;

// Cooling rock at the foot of the vent: black crust with fire in the cracks between its plates.
#include "res://assets/shaders/world_surface.gdshaderinc"

uniform float motion = 1.0;
varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = at.xz * 0.55;
	p += 0.7 * vec2(world_patch(p * 0.9), world_patch(p * 0.9 + 7.0));
	vec2 cell = floor(p);
	float near = 8.0;
	float next = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 o = cell + vec2(float(i), float(j));
			float d = distance(p, o + vec2(world_grain(o), world_grain(o + 17.3)));
			if (d < near) { next = near; near = d; } else if (d < next) { next = d; }
		}
	}
	float crack = 1.0 - smoothstep(0.02, 0.2, next - near);
	float breathe = 0.82 + 0.18 * motion * sin(TIME * 0.9 + world_patch(at.xz * 0.4) * 9.0);
	float heat = crack * (0.45 + 0.55 * world_patch(at.xz * 0.35 + 3.0)) * breathe;
	ALBEDO = mix(vec3(0.015, 0.01, 0.008), vec3(2.6, 0.75, 0.12), heat);
}
