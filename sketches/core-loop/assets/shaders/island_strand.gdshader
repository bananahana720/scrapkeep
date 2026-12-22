shader_type spatial;
#include "res://assets/shaders/chase_clearance.gdshaderinc"

// One piece runs 24 m up local Y. Adjacent pieces share a phase at the joint.
// section = start along the braid, fitted length, flip upper torn end, strand angle.
instance uniform vec4 section;
uniform vec3 pluck;
uniform float rope_length;
uniform float cut_m;
uniform float open : hint_range(0.0, 1.0);

vec3 winding(float s, bool upper) {
	float angle = section.w + TAU * s / 72.0;
	vec2 radial = vec2(cos(angle), sin(angle));
	float u = upper ? (rope_length - s) / (rope_length - cut_m) : s / cut_m;
	u = clamp(u, 0.0, 1.0);
	float spread = open * u * u;
	// Both free tips flare away from the centre and curl back to their pins.
	float r = 5.8 + 18.0 * spread;
	float curl = (upper ? 13.0 : -13.0) * spread * u;
	// Both pins hold. The lower third of the string swings farthest.
	float h = clamp(s / rope_length, 0.0, 1.0);
	return vec3(radial.x * r, s + curl, radial.y * r) + pluck * (6.75 * h * (1.0 - h) * (1.0 - h));
}

void vertex() {
	if (section.z > 0.5) {
		VERTEX.yz = vec2(24.0, 0.0) - VERTEX.yz;
		NORMAL.yz = -NORMAL.yz;
	}
	float s = section.x + VERTEX.y * section.y / 24.0;
	bool upper = section.x >= cut_m;
	vec3 tangent = winding(s + 0.05, upper) - winding(s - 0.05, upper);
	NORMAL.y -= dot(NORMAL.xz, tangent.xz) / max(0.02, tangent.y);
	NORMAL = normalize(NORMAL);
	VERTEX = vec3(VERTEX.x, 0.0, VERTEX.z) + winding(s, upper);
}

void fragment() {
	if (!IN_SHADOW_PASS) {
		float coverage = smoothstep(10.0, 15.0 + 12.0 * open, length(VERTEX));
		if (coverage <= fract(dot(FRAGCOORD.xy, vec2(0.75487767, 0.5698403))) ||
				chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
			discard;
		}
	}
	float white = smoothstep(0.0, 0.7, open);
	ALBEDO = mix(COLOR.rgb, vec3(1.0), white * 0.78);
	ROUGHNESS = 0.8;
	EMISSION = ALBEDO * (0.14 + white * 0.5);
}
