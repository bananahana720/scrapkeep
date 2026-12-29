shader_type spatial;
render_mode blend_mix, depth_draw_never, shadows_disabled;

// Ground that a leak has kept wet for years: dark mud with a shine in the middle, moss towards its edge. The ground's
// own grain shows through. UV is the place in the patch, 1 long at the edge.
instance uniform float luck = 0.0;

const float NEARER_M = 0.2;

varying vec3 world;

float dice(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float cloud(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(dice(cell), dice(cell + vec2(1.0, 0.0)), f.x), mix(dice(cell + vec2(0.0, 1.0)), dice(cell + vec2(1.0)), f.x), f.y);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// The drawn ground is cut coarser than this patch and would cut it into sharp scraps, so its depth lies nearer.
	vec4 seen = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec4 nearer = PROJECTION_MATRIX * vec4(seen.xy, min(seen.z + NEARER_M, seen.z * 0.9), 1.0);
	POSITION = PROJECTION_MATRIX * seen;
	POSITION.z = nearer.z / nearer.w * POSITION.w;
}

void fragment() {
	vec2 at = world.xz + luck * 40.0;
	float ragged = cloud(at * 0.55) * 0.6 + cloud(at * 1.7) * 0.28 + cloud(at * 5.0) * 0.12;
	float off = length(UV) + (ragged - 0.5) * 0.75;
	float damp = 1.0 - smoothstep(0.62, 0.98, off);
	float pool = 1.0 - smoothstep(0.16, 0.32, off);
	float fine = cloud(at * 14.0) * 0.6 + cloud(at * 31.0) * 0.4;
	float moss = smoothstep(0.34, 0.55, off) * (1.0 - smoothstep(0.78, 0.96, off)) * smoothstep(0.40, 0.62, cloud(at * 2.3 + 9.0) * 0.6 + fine * 0.4);
	ALBEDO = mix(mix(vec3(0.085, 0.043, 0.022), vec3(0.045, 0.030, 0.020), pool), vec3(0.085, 0.120, 0.022) * (0.6 + fine), moss);
	ALPHA = damp * mix(0.88, 0.97, max(pool, moss)) * smoothstep(1.0, 0.92, length(UV));
	ROUGHNESS = mix(0.55, 0.06, pool);
	SPECULAR = 0.5;
}
