shader_type spatial;
render_mode specular_disabled;

// The top of the clouds under a net: round heads in the sun with deep blue gaps between them.
uniform sampler2D billows : repeat_enable, filter_linear_mipmap;
uniform vec3 crest : source_color = vec3(0.98, 0.94, 0.88);
uniform vec3 hollow : source_color = vec3(0.55, 0.65, 0.80);
// Metres from the deepest gap to the highest head.
uniform float relief = 9.0;
uniform float drift = 1.6;

varying vec3 at;

float puff(vec2 p, float lod) {
	return abs(2.0 * textureLod(billows, p, lod).r - 1.0);
}

float height(vec2 p, float lod) {
	p += vec2(0.92, 0.38) * TIME * drift;
	float broad = puff(p / 760.0, lod);
	float heads = puff(p.yx / 330.0 + broad * 0.06, lod);
	float curls = puff(p / 118.0 + heads * 0.05, lod);
	return clamp(0.62 * sqrt(broad) + 0.32 * heads + 0.13 * curls, 0.0, 1.0);
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float rise = height(at.xz, 1.0) * relief;
	VERTEX.y += rise;
	at.y += rise;
}

// The small curls a ball sees when it hangs in the net, too fine for the mesh.
float curled(vec2 p, float lod) {
	vec2 q = p + vec2(0.92, 0.38) * TIME * drift * 1.3;
	return height(p, lod) + 0.16 * puff(q / 61.0, lod) + 0.075 * puff(q.yx / 23.0, lod);
}

void fragment() {
	float blur = log2(1.0 + length(fwidth(at.xz)) * 0.8);
	float here = curled(at.xz, blur);
	const float STEP_M = 2.5;
	vec2 slope = vec2(curled(at.xz + vec2(STEP_M, 0.0), blur), curled(at.xz + vec2(0.0, STEP_M), blur)) - here;
	// Shaded taller than they stand: the heads must stay under a net that is stretched all the way.
	vec3 up = normalize(vec3(-slope.x, STEP_M / (relief * 1.8), -slope.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(up, 0.0)).xyz);
	ALBEDO = mix(hollow, crest, smoothstep(0.30, 0.86, here));
	ROUGHNESS = 1.0;
	// Light passes through a thin head, so a cloud in a deck's shadow stays a cloud.
	EMISSION = ALBEDO * (0.34 + 0.26 * here);
}
