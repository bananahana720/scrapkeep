shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// A round of thick cast glass in the floor, an iron grate under it and a shaft under that. The glass is one flat skin: what
// lies below is found along the sight line, bent as thick glass bends it. The mesh lies about its own middle in metres.
#include "res://assets/shaders/world_patch.gdshaderinc"

uniform float radius = 15.0;
// How far the grate lies under the glass, and the floor of the shaft under that.
uniform float grate_m = 1.5;
uniform float shaft_m = 7.0;
uniform vec3 green : source_color = vec3(0.36, 0.60, 0.50);
uniform vec3 below : source_color = vec3(1.0, 0.76, 0.46);
uniform vec3 night : source_color = vec3(0.17, 0.33, 0.36);
// 0.12 at rest, up to 3 when a blow lights the shaft.
uniform float light = 0.12;
// How much of a blow is left, 1 to 0, and how much there was. The light runs from the middle to the rim, and leaves the rim first.
uniform float share = 0.0;
uniform float peak = 1.0;
// From one end of a blow to the other, in the time the light takes to the rim.
uniform float runs = 5.0;

varying vec3 at;
varying vec3 eye;

const float BAR_M = 1.9;
const float BAR_HALF_M = 0.21;

void vertex() {
	at = VERTEX;
	eye = (inverse(MODELVIEW_MATRIX) * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
}

// How much iron stands at a place of the grate.
float grate(vec2 p, float soft) {
	float bar = abs(fract(p.x / BAR_M) - 0.5) * BAR_M;
	float iron = 1.0 - smoothstep(BAR_HALF_M - soft, BAR_HALF_M + soft, bar);
	float r = length(p);
	for (int i = 1; i <= 3; i++) {
		iron = max(iron, 1.0 - smoothstep(0.24 - soft, 0.24 + soft, abs(r - radius * (float(i) * 0.31 + 0.02))));
	}
	return iron;
}

void fragment() {
	float pixel = max(length(dFdx(at.xz)), length(dFdy(at.xz)));
	float fine = 1.0 - smoothstep(0.03, 0.2, pixel);
	float r = length(at.xz) / radius;
	vec2 way = at.xz / max(length(at.xz), 0.01);
	// Domed, with the slow rings the melt left as it ran out to the iron, and dull where balls cross it.
	float rings = 0.05 * cos(r * 46.0 + 3.0 * world_patch(at.xz * 0.35)) * fine;
	vec2 dent = (vec2(world_patch(at.xz * 0.8), world_patch(at.xz * 0.8 + 9.0)) - 0.5) * 0.10;
	vec3 up = normalize(vec3(way.x * (0.26 * r * r * r + rings) + dent.x, 1.0, way.y * (0.26 * r * r * r + rings) + dent.y));
	vec3 ray = normalize(at - eye);
	vec3 bent = refract(ray, up, 1.0 / 1.5);
	vec2 run = bent.xz / max(-bent.y, 0.25);
	vec2 p = at.xz + run * grate_m;
	float soft = 0.035 + pixel * 0.8;
	float top = grate(p, soft);
	// The bars are a hand deep: their sides show under their tops.
	float flank = max(grate(p + run * 0.16, soft), grate(p + run * 0.32, soft));
	float wall = smoothstep(radius - 0.9, radius - 0.2, length(p));
	vec2 floor_at = at.xz + run * shaft_m;
	float off = length(floor_at) / radius;
	float fire = exp(-off * off * 1.6) * (0.65 + 0.6 * world_patch(floor_at * 0.45));
	float front = (peak - share) * runs * 1.4;
	float there = 1.0 - smoothstep(front - 0.30, front + 0.10, r);
	float stays = smoothstep(r * 0.45, r * 0.45 + 0.30, share / max(peak, 0.01));
	float lit = 0.12 + max(light - 0.12, 0.0) * there * stays;
	vec3 deep = night * (0.75 + 1.1 * exp(-off * 1.2)) + below * fire * lit * 0.85;
	vec3 iron = vec3(0.028, 0.027, 0.03);
	vec3 seen = mix(deep, iron * 0.9 + below * 0.05 * lit, flank);
	seen = mix(seen, iron * 1.5 + night * 0.10 + below * 0.02 * lit, top);
	seen = mix(seen, iron * 1.2 + below * 0.10 * lit, wall);
	// Glass a foot thick: greener the longer the sight line runs in it, and it carries the light out to its own rim.
	float path = 1.0 / max(-bent.y, 0.3);
	vec3 tint = pow(green, vec3(0.45 * path + 0.9 * smoothstep(0.80, 1.0, r)));
	seen *= tint;
	seen += green * (0.05 + 0.075 * lit) * smoothstep(0.72, 1.0, r);
	// Bubbles hang in it at two depths.
	for (int i = 0; i < 2; i++) {
		vec2 q = (at.xz + run * (0.12 + 0.20 * float(i))) * (1.3 + float(i));
		vec2 cell = floor(q);
		float d = length(fract(q) - 0.3 - 0.4 * vec2(world_grain(cell), world_grain(cell + 3.7)));
		float size = 0.04 + 0.07 * world_grain(cell + 11.0);
		seen += green * step(0.6, world_grain(cell + 23.0)) * smoothstep(size, size * 0.7, d) * smoothstep(size * 0.35, size * 0.75, d) * (0.10 + 0.3 * lit) * fine;
	}
	float worn = smoothstep(0.52, 0.85, 0.65 * world_patch(at.xz * 0.22) + 0.35 * world_patch(at.xz * 1.7));
	float ash = smoothstep(0.90, 1.0, r + 0.10 * (world_patch(at.xz * 1.1) - 0.5));
	ALBEDO = mix(green * 0.05, vec3(0.30, 0.31, 0.30), max(ash * 0.7, worn * 0.12));
	EMISSION = seen * (1.0 - 0.75 * ash) * (1.0 - 0.15 * worn);
	NORMAL = normalize(mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX) * up);
	ROUGHNESS = mix(0.07 + 0.22 * worn, 0.85, ash);
	SPECULAR = 0.6;
}
