shader_type spatial;
render_mode depth_draw_never;

// Water that quenches the ball. It ends where it stops doing that, with a pale line lapping along the inside of its edge,
// which no fire has. UV.x is how far it is over the ground: where the bank comes up out of it there is a shore as well.
#include "res://assets/shaders/world_surface.gdshaderinc"

uniform vec2 half_m = vec2(8.0);
uniform vec3 bath_colour : source_color = vec3(0.35, 0.55, 0.8);
uniform vec3 foam : source_color = vec3(0.86, 0.93, 1.0);
uniform float motion = 1.0;
// 1 for a pan of brine that nothing stirs. It mirrors the night and shows its white bed along the shore.
uniform float still = 0.0;
uniform vec3 brine : source_color = vec3(0.06, 0.13, 0.19);
uniform vec3 white_bed : source_color = vec3(0.34, 0.44, 0.45);
uniform vec3 zenith : source_color = vec3(0.05, 0.08, 0.17);
uniform vec3 horizon : source_color = vec3(0.15, 0.22, 0.36);

varying vec3 own;
varying vec3 at;

// So many metres of shore for one metre of depth.
const float SHORE = 9.0;

void vertex() {
	own = VERTEX;
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float swell(vec2 p, float t) {
	return world_patch(p * 0.7 + vec2(t * 0.4, t * 0.25)) + 0.5 * world_patch(p * 1.9 - vec2(t * 0.5, -t * 0.7));
}

void fragment() {
	float t = TIME * motion;
	vec2 in_m = half_m - abs(own.xz);
	float least = min(half_m.x, half_m.y);
	// The bank is never a ruled line: it stands in by up to 2.4 m, always in the same places.
	float bank = min(mix(2.4, 0.7, still), 0.4 * least) * smoothstep(0.2, 0.8, 0.75 * world_patch(at.xz * 0.3) + 0.25 * world_patch(at.xz * 1.1));
	float d = min(min(in_m.x, in_m.y) - bank, UV.x * SHORE);
	float lap = 0.35 + 1.0 * world_patch(at.xz * 0.45 + vec2(t * 0.35, -t * 0.2)) + 0.3 * world_patch(at.xz * 1.7 + t * 0.4);
	lap = min(lap, 0.3 * least);
	float line = (1.0 - smoothstep(0.1, 0.5, abs(d - lap - 0.15))) * (0.45 + 0.55 * world_patch(at.xz * 1.6 - t * 0.5));
	// Thin pale rings that wander over it.
	float here = swell(at.xz, t);
	float ring = 1.0 - smoothstep(0.0, 0.07, abs(here - 0.78));
	line = max(line, 0.22 * ring * (1.0 - smoothstep(0.15, 0.6, length(fwidth(at.xz)))));
	line *= 1.0 - 0.75 * still;
	vec3 up = normalize(vec3(here - swell(at.xz + vec2(0.3, 0.0), t), mix(1.6, 60.0, still), here - swell(at.xz + vec2(0.0, 0.3), t)));
	NORMAL = normalize((VIEW_MATRIX * vec4(up, 0.0)).xyz);
	ALBEDO = mix(bath_colour * (0.45 + 0.4 * here), foam, line);
	EMISSION = ALBEDO * mix(0.16, 0.4, line);
	ROUGHNESS = 0.12;
	ALPHA = mix(0.8, 0.95, line) * smoothstep(0.0, lap, d);
	if (still > 0.5) {
		// Shallow, one sees the salt on the bed. Farther in it is only a dark mirror, with the paler sky low over the far bank.
		float deep = smoothstep(0.1, 1.1, d + 0.5 * (world_patch(at.xz * 0.9) - 0.5));
		vec3 sky = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, NORMAL);
		vec3 mirrored = mix(horizon, zenith, smoothstep(0.02, 0.75, sky.y));
		float shine = 0.06 + 0.94 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
		ALBEDO = mix(mix(white_bed, brine, deep) * (1.0 - 0.7 * shine), foam, line);
		EMISSION = mirrored * shine * 0.55 + mix(white_bed * 0.07, brine * 0.05, deep) + foam * 0.12 * line;
		ROUGHNESS = 0.04;
		ALPHA = mix(0.55, 0.96, max(deep, shine)) * smoothstep(0.0, 0.5, d);
	}
}
