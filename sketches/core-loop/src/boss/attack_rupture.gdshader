shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform int kind;
uniform vec4 timing; // warning fraction, live fraction, live, reduced motion
uniform float energy;
varying float heat;
varying float seed;

void vertex() {
	float lane = INSTANCE_CUSTOM.r;
	seed = INSTANCE_CUSTOM.g;
	float side = INSTANCE_CUSTOM.b * 2.0 - 1.0;
	float calm = timing.w;
	float warn = timing.x;
	float live = timing.y;
	float armed = timing.z;
	float crest = 1.0 - smoothstep(0.0, 0.23, abs(lane - live));
	float lift = mix(0.04, 0.23, smoothstep(lane - 0.2, lane + 0.1, warn));
	float extension = 0.45 + 0.55 * crest;
	float height = VERTEX.y;
	if (kind == 1) {
		// Stalactites hang over the actual landing, tip down.
		VERTEX.y = 1.0 - height;
		lift = 0.32 + 0.34 * warn;
		VERTEX.y += (1.0 - armed) * (1.0 - pow(warn, 5.0)) * 1.35 * (1.0 - calm);
		extension = 1.0 - 0.68 * smoothstep(0.0, 0.48, live);
	} else if (kind == 2) {
		VERTEX.x += height * (0.22 + 0.65 * warn);
		extension = 0.85;
		lift = 0.08 + 0.18 * warn;
	} else if (kind >= 3) {
		VERTEX.x *= 0.30;
		VERTEX.z *= 0.43;
		extension = 0.45 + 0.54 * crest;
	}
	VERTEX.x += side * height * (0.08 + 0.45 * seed);
	VERTEX.y *= mix(lift, mix(extension * (1.0 - smoothstep(0.8, 1.0, live) * 0.68), 0.50, calm), armed);
	if (UV2.x > 0.5) {
		float t = clamp(live * 1.3 - seed * 0.25, 0.0, 1.0);
		VERTEX.y *= 0.45;
		VERTEX += vec3(side * (0.2 + t * 1.1), 3.4 * t * (1.0 - t), t * (seed - 0.5) * 1.85);
		VERTEX *= armed * (1.0 - calm) * (1.0 - step(0.999, t));
	}
	heat = mix(0.10 + 0.36 * warn, 1.0, armed);
}

void fragment() {
	float cut = min(UV.x, 1.0 - UV.x);
	float crust = 1.0 - smoothstep(0.0, 0.13, cut);
	float fault = 1.0 - smoothstep(0.012, 0.052, abs(UV.y + 0.18 * UV.x - 0.50 - 0.21 * seed));
	float base = 1.0 - smoothstep(0.04, 0.47, UV.y);
	float edge = max(max(crust, fault) * 0.83, base);
	vec3 molten = mix(vec3(1.0, 0.058, 0.014), vec3(1.0, 0.45, 0.072), base);
	if (kind >= 3) {
		edge = max(edge, 0.51);
		molten = mix(vec3(0.95, 0.035, 0.05), vec3(1.0, 0.7, 0.5), UV.y);
	}
	float face = 0.42 + 0.58 * abs(dot(NORMAL, vec3(0.38, 0.86, 0.34)));
	vec3 rock = vec3(0.12, 0.087, 0.078) * (0.52 + seed) * face;
	ALBEDO = rock + molten * energy * heat * max(edge, UV2.x);
}
