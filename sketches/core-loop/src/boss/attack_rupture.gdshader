shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform int kind;
uniform vec4 timing; // warning fraction, live fraction, live, reduced motion
uniform float energy;
varying float heat;
varying float seed;
varying float crest_v;

void vertex() {
	float lane = INSTANCE_CUSTOM.r;
	seed = INSTANCE_CUSTOM.g;
	float side = INSTANCE_CUSTOM.b * 2.0 - 1.0;
	float calm = timing.w;
	float warn = timing.x;
	float live = timing.y;
	float armed = timing.z;
	float crest = 1.0 - smoothstep(0.0, 0.24, abs(lane - live));
	crest_v = crest * armed;
	float lift = mix(0.025, 0.14, smoothstep(lane - 0.22, lane + 0.08, warn));
	// Vary spike heights strongly by seed so clusters read as jagged tectonic eruptions, not uniform cones.
	float size_var = mix(0.38, 1.42, fract(seed * 2.37));
	float extension = (0.28 + 0.98 * crest) * size_var;
	float height = VERTEX.y;
	if (kind == 1) {
		// Stalactites hang over the actual landing, tip down.
		VERTEX.y = 1.0 - height;
		lift = 0.32 + 0.34 * warn;
		VERTEX.y += (1.0 - armed) * (1.0 - pow(warn, 5.0)) * 1.35 * (1.0 - calm);
		extension = (0.68 + 0.32 * size_var) * (1.0 - 0.68 * smoothstep(0.0, 0.48, live));
		VERTEX.xz *= mix(0.58, 1.0, smoothstep(0.0, 0.48, height));
	} else if (kind == 2) {
		VERTEX.x += height * (0.22 + 0.65 * warn);
		extension = 0.92;
		lift = 0.06 + 0.14 * warn;
	} else if (kind >= 3) {
		VERTEX.x *= 0.30;
		VERTEX.z *= 0.43;
		extension = 0.45 + 0.62 * crest;
	}
	// Taper spikes sharply upward so eruptions read as violent blasts, never boxy pavers.
	float taper = mix(1.0, 0.42, smoothstep(0.25, 1.0, height));
	if (kind != 1) {
		VERTEX.x *= taper;
		VERTEX.z *= taper;
	}
	VERTEX.x += side * height * (0.10 + 0.48 * seed);
	VERTEX.y *= mix(lift, mix(extension * (1.0 - smoothstep(0.76, 1.0, live) * 0.72), 0.50, calm), armed);
	if (UV2.x > 0.5) {
		float t = clamp(live * 1.35 - seed * 0.22, 0.0, 1.0);
		VERTEX.y *= 0.42;
		VERTEX += vec3(side * (0.28 + t * 1.65), 4.2 * t * (1.0 - t), t * (seed - 0.5) * 2.2);
		VERTEX *= armed * (1.0 - calm) * (1.0 - step(0.999, t));
	}
	heat = mix(0.08 + 0.24 * warn, 1.0, armed);
}

#include "res://assets/shaders/chase_clearance.gdshaderinc"

void fragment() {
	// Only clear the 3D debris. The committed ground warning is a separate draw.
	if (chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	float cut = min(UV.x, 1.0 - UV.x);
	float crust = 1.0 - smoothstep(0.0, 0.15, cut);
	float fault = 1.0 - smoothstep(0.015, 0.06, abs(UV.y + 0.18 * UV.x - 0.50 - 0.21 * seed));
	float base = 1.0 - smoothstep(0.04, 0.52, UV.y);
	if (kind == 1) {
		base = 0.15 + 0.85 * smoothstep(0.44, 0.96, UV.y);
	}
	float tip = smoothstep(0.68, 1.0, UV.y) * crest_v;
	float edge = max(max(crust, fault) * 0.88, base);
	vec3 molten = mix(vec3(1.0, 0.11, 0.018), vec3(1.0, 0.58, 0.11), max(base, crest_v * 0.75));
	molten = mix(molten, vec3(2.8, 2.2, 1.15), tip * 0.85);
	if (kind >= 3) {
		edge = max(edge, 0.55);
		molten = mix(vec3(0.95, 0.05, 0.07), vec3(1.0, 0.76, 0.55), UV.y);
	}
	float face = 0.40 + 0.60 * abs(dot(NORMAL, vec3(0.38, 0.86, 0.34)));
	vec3 rock = vec3(0.09, 0.075, 0.072) * (0.48 + seed) * face;
	ALBEDO = rock + molten * energy * heat * max(edge, max(UV2.x, tip * 0.9));
}
