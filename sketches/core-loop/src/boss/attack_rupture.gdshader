shader_type spatial;
render_mode cull_disabled;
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
	float lift = mix(0.08, 0.30, smoothstep(lane - 0.2, lane + 0.1, warn));
	float extension = 0.53 + 0.47 * crest;
	if (kind == 1) {
		// Stalactites hang over the actual landing, tip down.
		VERTEX.y = 1.0 - VERTEX.y;
		lift = 0.32 + 0.34 * warn;
		VERTEX.y += (1.0 - armed) * (1.0 - pow(warn, 5.0)) * 1.35 * (1.0 - calm);
		extension = 1.0 - 0.68 * smoothstep(0.0, 0.48, live);
	} else if (kind == 2) {
		VERTEX.x += VERTEX.y * 0.62;
		extension = 0.85;
		lift = 0.08 + 0.18 * warn;
	} else if (kind == 3 || kind == 4) {
		VERTEX.x *= 0.38;
		VERTEX.z *= 0.72;
		extension = 0.45 + 0.54 * crest;
	}
	VERTEX.x += side * VERTEX.y * 0.24;
	VERTEX.y *= mix(lift, mix(extension * (1.0 - smoothstep(0.8, 1.0, live) * 0.68), 0.50, calm), armed);
	heat = mix(0.13 + 0.45 * warn, 1.0, armed);
}

void fragment() {
	float seam = 1.0 - smoothstep(0.02, 0.07, abs(UV.y - 0.59));
	float crust = smoothstep(0.58, 0.84, UV.y);
	float fissure = max(seam, max(1.0 - smoothstep(0.12, 0.5, UV.y), crust * 0.62));
	vec3 molten = mix(vec3(1.0, 0.065, 0.012), vec3(1.0, 0.66, 0.21), crust);
	if (kind >= 3) {
		fissure = max(fissure, 0.58);
		molten = mix(vec3(0.95, 0.035, 0.05), vec3(1.0, 0.7, 0.5), UV.y);
	}
	ALBEDO = vec3(0.12, 0.08, 0.064) * (0.56 + seed);
	EMISSION = molten * energy * heat * fissure;
	ROUGHNESS = 0.72;
}
