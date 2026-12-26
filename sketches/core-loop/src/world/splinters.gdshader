shader_type spatial;
render_mode world_vertex_coords, cull_disabled, shadows_disabled;

// A trunk that breaks: at age 0 its splinters lie as the trunk did. They let go from the foot up, fly on the way of what
// broke them, fall to the ground, lie there and shrink away. CUSTOM0 is the middle of a splinter and its lot.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float age = 0.0;
uniform vec3 carry = vec3(0.0);
uniform vec2 slope = vec2(0.0);		// metres the ground rises for a metre to x and to z
uniform float high = 8.0;
uniform float tile = 0.48;		// how long a splinter is while it is a tile of the trunk

const float FALL = 24.0;
const float TEAR_SPEED = 55.0;
const float LIES_S = 0.35;
const float SHRINK_S = 0.45;

vec3 turned(vec3 v, vec3 axis, float angle) {
	return v * cos(angle) + cross(axis, v) * sin(angle) + axis * dot(axis, v) * (1.0 - cos(angle));
}

void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	vec3 middle = (MODEL_MATRIX * vec4(CUSTOM0.xyz, 1.0)).xyz;
	float a = CUSTOM0.w;
	float b = fract(a * 17.31);
	float c = fract(a * 53.77);
	float up = max(middle.y - foot.y, 0.0);
	float t = max(age - up / TEAR_SPEED, 0.0);
	float low = 1.0 - clamp(up / high, 0.0, 1.0);
	float fast = length(carry);
	float round_it = a * TAU;
	vec3 way = carry * mix(0.55, 1.2, c) + vec3(cos(round_it), 0.0, sin(round_it)) * (1.2 + 0.13 * fast) * mix(0.4, 1.0, b);
	// The slow ones, which the ball overtakes, go off to the sides: they do not cover it.
	vec3 aside = normalize(cross(carry + vec3(0.0, 0.0, 0.001), vec3(0.0, 1.0, 0.0)));
	way += aside * (b > 0.5 ? 1.0 : -1.0) * (1.0 - c) * (2.0 + 0.2 * fast);
	way.y += (2.0 + 0.2 * fast) * mix(0.0, 1.0, low * low) * mix(0.2, 1.0, fract(a * 91.7));
	float climb = way.y - dot(slope, way.xz);
	float lands = (climb + sqrt(climb * climb + 2.0 * FALL * up)) / FALL;
	float flying = min(t, lands);
	float lying = t - flying;
	vec3 at = middle + way * flying - vec3(0.0, 0.5 * FALL * flying * flying, 0.0);
	// It slides on a little.
	vec2 slide = way.xz * 0.05 * (1.0 - exp(-lying * 6.0));
	at += vec3(slide.x, dot(slope, slide), slide.y);
	at.y += 0.05 * step(0.0001, t);
	vec3 axis = normalize(vec3(b - 0.5, c - 0.5, a - 0.5) + vec3(0.01));
	float angle = flying * mix(5.0, 15.0, b) * (c > 0.5 ? 1.0 : -1.0);
	float size = 1.0 - smoothstep(LIES_S * a, LIES_S * a + SHRINK_S, lying);
	// Nothing flies into the lens.
	size *= mix(1.0, smoothstep(3.0, 7.0, distance(at, CAMERA_POSITION_WORLD)), step(0.0001, t));
	vec3 grip = VERTEX - middle;
	// Torn loose it is a splinter or a plate of bark, no longer a tile of the trunk. The longest is a third of the ball.
	float torn = smoothstep(0.0, 0.06, t);
	// One in six is a lump out of the trunk.
	float lump = step(0.83, fract(a * 31.3));
	float long_m = mix(mix(0.25, 0.65, fract(a * 7.77)), 0.5, lump);
	grip.xz *= mix(1.0, mix(mix(0.3, 1.1, b * b * b), 1.5, lump) * clamp(1.0 / length(MODEL_MATRIX[1].xyz), 0.8, 1.25), torn);
	grip.y *= mix(1.0, long_m / (tile * length(MODEL_MATRIX[1].xyz)), torn);
	// Its widest place sits near one end, so that the other runs out into a long point.
	float lean = (c > 0.5 ? 0.7 : -0.7) * torn * (1.0 - lump) * sign(grip.y);
	grip.y *= 1.0 + lean;
	VERTEX = at + turned(grip, axis, angle) * size;
	NORMAL = turned(NORMAL, axis, angle);
}

void fragment() {
	ALBEDO = texture(albedo_tex, UV).rgb * COLOR.rgb * 1.25;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	ROUGHNESS = 0.93;
	SPECULAR = 0.15;
}
