shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never;

// Coals on the ground. The bed ends where it stops burning a ball, in an edge that breathes and is never a ruled line.
#include "res://assets/shaders/world_surface.gdshaderinc"

// Half of what burns, across and along, in the bed's own metres.
uniform vec2 half_m = vec2(8.0);
uniform vec3 hot = vec3(1.6, 0.5, 0.07);
uniform vec3 cool = vec3(0.22, 0.025, 0.006);
uniform float motion = 1.0;

varying vec3 own;
varying vec3 at;

void vertex() {
	own = VERTEX;
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// How near a place is to the crack between two coals (x, 0 in it), and which coal it is on (y, 0 to 1).
vec2 coal(vec2 p) {
	vec2 cell = floor(p);
	float near = 8.0;
	float next = 8.0;
	float which = 0.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 o = cell + vec2(float(i), float(j));
			float d = distance(p, o + vec2(world_grain(o), world_grain(o + 17.3)));
			if (d < near) {
				next = near;
				near = d;
				which = world_grain(o + 41.7);
			} else if (d < next) {
				next = d;
			}
		}
	}
	return vec2(next - near, which);
}

void fragment() {
	float t = TIME * motion;
	vec2 in_m = half_m - abs(own.xz);
	float d = min(in_m.x, in_m.y);
	float soft = 0.5 + 1.6 * world_patch(at.xz * 0.5 + vec2(t * 0.3, -t * 0.2)) + 0.5 * world_patch(at.xz * 1.9 - t * 0.6);
	soft = min(soft, 0.45 * min(half_m.x, half_m.y));
	vec2 p = at.xz * 2.6;
	p += 1.3 * vec2(world_patch(p * 0.5), world_patch(p * 0.5 + 7.0)) + 0.5 * vec2(world_patch(p * 2.3), world_patch(p * 2.3 + 3.0));
	vec2 lump = coal(p);
	// Embers shine out between the coals where the fire is awake, and it wanders.
	float breath = 0.6 * world_patch(at.xz * 0.3 + vec2(-t * 0.25, t * 0.33)) + 0.4 * world_patch(at.xz * 0.9 - t * 0.35);
	float awake = smoothstep(0.25, 0.75, breath);
	float glow = 1.0 - smoothstep(0.0, mix(0.1, 0.4, awake), lump.x);
	// Every coal glows through by itself, some of them never do.
	float through = smoothstep(0.35, 0.95, lump.y * (0.7 + 0.3 * sin(t * (0.6 + lump.y) + lump.y * 40.0)) * (0.6 + 0.7 * awake));
	float heat = clamp(glow * mix(0.12, 0.7, awake * world_patch(p * 0.9 + 5.0) * 1.6) + through * (0.45 + 0.5 * world_patch(p * 1.7)), 0.0, 1.0);
	// So far off that the coals are finer than the picture, they are one glow.
	heat = mix(heat, 0.2 + 0.45 * awake, smoothstep(0.25, 0.9, length(fwidth(at.xz))));
	heat *= mix(0.4, 1.0, smoothstep(0.0, 2.2, d));
	ALBEDO = mix(cool, hot, heat);
	ALPHA = smoothstep(0.0, soft, d);
}
