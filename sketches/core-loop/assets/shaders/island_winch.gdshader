shader_type spatial;
#include "res://assets/shaders/chase_clearance.gdshaderinc"

// The winches of the mountain's ropes, in pictures the park has already: ash with its grain along each beam, worn iron
// with rust round its bolts, and the hemp of the great ropes on the drum. The model stays as angular as it is; here its
// edges are broken and worn. UV is in metres, U along the grain. UV2 runs from -1 to 1 across a face and is 0 where the
// face has no edge; UV2.x over 2 counts the bolts of a rim, one in the middle of each unit.
uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;
// Pictures per metre, and what of the picture is iron: that keeps its pits, not its colour.
uniform vec2 per_m = vec2(0.3);
uniform float iron : hint_range(0.0, 1.0);
uniform float relief_depth = 1.0;
// Nearer than the first to the lens it is not drawn, and from the second on whole.
uniform vec2 lens = vec2(2.5, 4.5);

const vec3 LUMA = vec3(0.299, 0.587, 0.114);
// How bright the picture of the bronze is on the whole.
const float PIT_MEAN = 0.206;
const vec3 RUST = vec3(0.098, 0.066, 0.047);
// The raft's top and the ground it stands on, from the middle of the model.
const float WET_FROM = -1.0;
const float WET_TO = -2.6;

varying float up_m;

void vertex() {
	up_m = VERTEX.y;
}

// The change of f along the surface, per metre.
vec3 slope(float f, vec3 r1, vec3 r2, float det) {
	return (dFdx(f) * r1 + dFdy(f) * r2) / det;
}

// How far an edge of the face is away, in metres.
float to_edge(float f, vec3 along) {
	float rise = length(along);
	return rise > 0.0001 ? (1.0 - abs(f)) / rise : 100.0;
}

void fragment() {
	if (!IN_SHADOW_PASS) {
		float coverage = smoothstep(lens.x, lens.y, length(VERTEX));
		if (coverage <= fract(dot(FRAGCOORD.xy, vec2(0.75487767, 0.5698403))) || chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
			discard;
		}
	}
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 r1 = cross(dy, NORMAL);
	vec3 r2 = cross(NORMAL, dx);
	float det = dot(dx, r1);
	det = abs(det) < 1e-9 ? 1e-9 : det;
	bool bolted = UV2.x > 2.0;
	vec3 slope_x = slope(UV2.x, r1, r2, det);
	vec3 slope_y = slope(UV2.y, r1, r2, det);
	float edge_x = bolted ? 100.0 : to_edge(UV2.x, slope_x);
	float edge_y = to_edge(UV2.y, slope_y);

	vec2 at = UV * per_m;
	vec3 tex = texture(picture, at).rgb;
	float light = dot(tex, LUMA);
	float broad = dot(texture(picture, UV * per_m * 0.23 + 0.37).rgb, LUMA);
	float rough = texture(grain, at).r;

	// The edges are broken: here more, there less.
	float ragged = mix(light, clamp(light / (PIT_MEAN * 2.0), 0.0, 1.0), iron);
	float wide = mix(0.05, mix(0.2, 0.12, iron), smoothstep(0.25, 0.75, ragged));
	float bevel_x = 1.0 - smoothstep(0.0, wide, edge_x);
	float bevel_y = 1.0 - smoothstep(0.0, wide, edge_y);
	vec3 turned = NORMAL;
	if (bevel_x > 0.0) { turned += normalize(slope_x) * sign(UV2.x) * bevel_x * 0.8; }
	if (bevel_y > 0.0) { turned += normalize(slope_y) * sign(UV2.y) * bevel_y * 0.8; }
	NORMAL = normalize(turned);
	float edge = max(bevel_x, bevel_y);
	float wet = smoothstep(WET_FROM, WET_TO, up_m);

	vec3 wood = tex * COLOR.rgb * mix(0.82, 1.12, smoothstep(0.35, 0.72, broad)) * mix(1.0, 1.28, edge * edge) * mix(1.0, 0.62, wet);

	float pits = mix(1.0, clamp(light / PIT_MEAN, 0.4, 1.7), 0.6);
	float cloud = clamp(broad / PIT_MEAN, 0.5, 1.5);
	vec3 metal = COLOR.rgb * pits * mix(0.75, 1.25, cloud - 0.5);
	metal *= mix(1.0, 1.75, edge * smoothstep(0.7, 1.2, pits));
	float rust = 0.0;
	if (bolted) {
		vec2 off = vec2((fract(UV2.x) - 0.5) / max(length(slope_x), 0.0001), UV2.y / max(length(slope_y), 0.0001));
		rust = 1.0 - smoothstep(0.18, 0.75, length(off) + (cloud - 1.0) * 0.5);
	}
	// In the joints next to an edge, and wherever water stands.
	float joint = 1.0 - smoothstep(0.05, 0.42, min(edge_x, edge_y));
	rust = max(rust, joint * smoothstep(0.95, 1.4, cloud) * 0.5);
	rust = max(rust, wet * smoothstep(0.8, 1.3, cloud) * 0.6) * (1.0 - edge * 0.7) * smoothstep(0.55, 1.0, pits);
	metal = mix(metal, RUST * pits, rust);

	ALBEDO = mix(wood, metal, iron);
	METALLIC = iron * mix(0.45, 0.0, rust);
	ROUGHNESS = mix(mix(0.72, 0.95, rough), mix(mix(0.5, 0.8, rough), 0.92, rust) - edge * 0.12, iron);
	SPECULAR = mix(0.25, 0.5, iron);
	NORMAL_MAP = texture(relief, at).rgb;
	NORMAL_MAP_DEPTH = relief_depth;
	// As much light of its own as the ropes' tie over it.
	EMISSION = ALBEDO * 0.08;
}
