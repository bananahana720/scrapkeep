// Light for stone that is dear to work out. With contact shadows on, the engine runs fragment() twice for each pixel: first
// only for NORMAL and ROUGHNESS, then for the picture. A shader that includes this gives NORMAL the plain face and ROUGHNESS a
// plain number, and hands the true ones to light() here. Then the first run has no use for the stone, and the card skips it.
#ifndef SCRAPKEEP_STONE_LIGHT
#define SCRAPKEEP_STONE_LIGHT

// The true surface, in the view: set both in fragment().
varying vec3 stone_normal;
varying float stone_rough;

const float STONE_PLAIN_ROUGH = 0.95;
// How much stone shines when seen head-on: 0.16 * SPECULAR * SPECULAR. A shader with another SPECULAR than 0.3 says so.
#ifndef STONE_SPECULAR
#define STONE_SPECULAR 0.3
#endif
const float STONE_SHINE = 0.16 * STONE_SPECULAR * STONE_SPECULAR;

float stone_edge(float u) {
	float m = 1.0 - u;
	return m * m * m * m * m;
}

// The engine's own sums for specular_schlick_ggx, and for diffuse_burley where a shader defines STONE_BURLEY. Without a word
// in render_mode the engine takes diffuse_lambert.
void light() {
	vec3 n = normalize(stone_normal);
	float lit = clamp(dot(n, LIGHT), 0.0, 1.0);
	float seen = max(dot(n, VIEW), 1e-4);
	vec3 middle = normalize(VIEW + LIGHT);
	float along = clamp(dot(LIGHT, middle), 0.0, 1.0);
	vec3 power = LIGHT_COLOR * ATTENUATION * lit;
#ifdef STONE_BURLEY
	float bend = 2.0 * along * along * stone_rough - 0.5;
	DIFFUSE_LIGHT += power * (1.0 + bend * stone_edge(seen)) * (1.0 + bend * stone_edge(lit)) / PI;
#else
	DIFFUSE_LIGHT += power / PI;
#endif
	float wide = stone_rough * stone_rough;
	float peak = clamp(dot(n, middle), 0.0, 1.0);
	float a = peak * wide;
	float k = wide / (1.0 - peak * peak + a * a);
	float hidden = 0.5 / mix(2.0 * lit * seen, lit + seen, wide);
	float mirror = STONE_SHINE + (clamp(50.0 * STONE_SHINE, 0.0, 1.0) - STONE_SHINE) * stone_edge(along);
	SPECULAR_LIGHT += power * k * k / PI * hidden * mirror * SPECULAR_AMOUNT;
}

#endif
