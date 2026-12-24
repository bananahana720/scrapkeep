// The sea of cloud under the high parks. The sheet draws its top, and far land fades
// into the same top, so no edge shows where a table stands in it.
uniform float sea_level = -10000.0;
uniform vec2 sea_wind = vec2(5.0, 2.2);
// tools/far_sea.py: slope to the east, slope to the south, height, open sky.
uniform sampler2DArray sea_shape : filter_linear_mipmap, repeat_enable;

const float SEA_TILE = 4096.0;
const float SEA_HIGH = 340.0;
const float SEA_PIXELS = 1024.0;

// Near the parks the sea lies calm: the same heads at under half their size, from 22 m under its level to 22 m over it.
const vec2 SEA_CALM = vec2(950.0, 3400.0);
const float SEA_CALM_M = 22.0;
const float SEA_SOFT = 13.0;
// Cloud drifts against the pillars and climbs their windward side. far_land.gd draws where, over this many metres.
uniform sampler2D sea_banks : filter_linear, repeat_disable, hint_default_black;
const float SEA_BANKS_M = 5200.0;
const float SEA_BANK_HIGH = 26.0;

// How wide a cell of the sheet is out there. far_land.gd cuts it so.
float sea_cell(vec2 at) {
	return clamp(0.16 * (max(abs(at.x), abs(at.y)) - 900.0), 24.0, 420.0);
}

// Two copies of the tile, one larger and turned, drift at their own pace and the higher one
// shows. So heads rise and sink and the tile never lines up. x and y slope, z height, w open sky.
vec4 sea_rolling(vec2 at, float t, float metres) {
	float lod = log2(max(metres * SEA_PIXELS / SEA_TILE, 1.0));
	vec2 a = (at - sea_wind * t) / SEA_TILE;
	const mat2 TURN = mat2(vec2(0.5299, 0.8480), vec2(-0.8480, 0.5299));
	vec2 b = TURN * (at - sea_wind * 0.7 * t) / (SEA_TILE * 1.47) + 0.37;
	float low = max(lod - 0.55, 0.0);
	vec4 one = vec4(textureLod(sea_shape, vec3(a, 0.0), lod).r - 0.5, textureLod(sea_shape, vec3(a, 1.0), lod).r - 0.5,
			textureLod(sea_shape, vec3(a, 2.0), lod).r * SEA_HIGH, textureLod(sea_shape, vec3(a, 3.0), lod).r);
	vec4 two = vec4(textureLod(sea_shape, vec3(b, 0.0), low).r - 0.5, textureLod(sea_shape, vec3(b, 1.0), low).r - 0.5,
			textureLod(sea_shape, vec3(b, 2.0), low).r * SEA_HIGH * 1.2 - 30.0, textureLod(sea_shape, vec3(b, 3.0), low).r);
	two.xy = two.xy * TURN;
	return mix(one, two, smoothstep(-12.0, 12.0, two.z - one.z)) - vec4(0.0, 0.0, 190.0, 0.0);
}

vec4 sea_at(vec2 at, float t, float metres) {
	float wild = smoothstep(SEA_CALM.x, SEA_CALM.y, length(at));
	vec4 c = vec4(0.0);
	if (wild < 1.0) {
		// Seen from close above, sharp seams between the heads would look like paving, so here they are soft and wide.
		vec4 calm = sea_rolling(at * 2.6, t, max(metres, SEA_SOFT) * 2.6);
		float over = clamp((calm.z + 20.0) / 150.0, -1.0, 1.0);
		c += vec4(calm.xy * 0.62, SEA_CALM_M * over * (1.5 - 0.5 * over * over), calm.w) * (1.0 - wild);
	}
	if (wild > 0.0) {
		c += sea_rolling(at, t, metres) * wild;
	}
	vec2 spot = at / SEA_BANKS_M + 0.5;
	float bank = SEA_BANK_HIGH * textureLod(sea_banks, spot, 0.0).r;
	if (bank > 0.0) {
		const float STEP = 24.0;
		vec2 rise = SEA_BANK_HIGH / STEP * vec2(textureLod(sea_banks, spot + vec2(STEP, 0.0) / SEA_BANKS_M, 0.0).r,
				textureLod(sea_banks, spot + vec2(0.0, STEP) / SEA_BANKS_M, 0.0).r) - bank / STEP;
		c.xy -= 0.5 * rise / sqrt(1.0 + dot(rise, rise));
		c.xy *= min(1.0, 0.49 / max(length(c.xy), 0.001));
		// By the parks it never climbs over the calm's own top.
		c.z = mix(min(c.z + bank, max(c.z, SEA_CALM_M)), c.z + bank, smoothstep(900.0, 1200.0, length(at)));
	}
	return c;
}

// The sheet has no finer shape than its cells, so whatever meets it asks for the same.
float sea_top(vec2 at, float t) {
	return sea_at(at, t, sea_cell(at)).z;
}

// White with a breath of the sun's colour: light has bounced many times inside.
vec3 cloud_light(vec3 sun, vec3 sky, float bright) {
	float level = dot(sun, vec3(0.2126, 0.7152, 0.0722));
	return mix(vec3(level), sun, 0.55) * bright + mix(vec3(dot(sky, vec3(0.33))), sky, 0.9) * 0.9;
}
