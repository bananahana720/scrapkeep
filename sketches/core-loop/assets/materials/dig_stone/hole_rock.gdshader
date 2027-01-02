shader_type spatial;
// The Sinkhole's hole: broken lava rock. The beds and blocks are in the mesh, so the paint adds no
// layers of its own, only cracked grain and mottling.
render_mode cull_disabled;
#include "res://assets/shaders/chase_clearance.gdshaderinc"
#include "res://assets/shaders/wall_carries.gdshaderinc"

uniform sampler2D grain : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grain_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float tile_m = 9.0;
uniform float lift = 1.0;
// Metres across and up of the broken faces, high on the wall. At the foot they are 1.8 m tall.
uniform vec2 broken_m = vec2(2.6, 5.2);
uniform float floor_y = -100.0;

varying vec3 at;
varying vec3 face;
// Metres to the two edges of the face that are torn, see sink_face() in landmarks.py.
varying vec2 edge;

vec3 hash32(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yxz + 33.33);
	return fract((q.xxy + q.yzz) * q.zyx);
}

// The broken face a point lies on: how near its crack, and three numbers of its own.
vec4 broken(vec2 p) {
	vec2 n = floor(p);
	vec2 f = fract(p);
	float first = 8.0;
	float second = 8.0;
	vec3 own = vec3(0.0);
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec3 h = hash32(n + g);
			float d = length(g + 0.1 + 0.8 * h.xy - f);
			if (d < first) {
				second = first;
				first = d;
				own = hash32(n + g + 71.0);
			} else if (d < second) {
				second = d;
			}
		}
	}
	return vec4(second - first, own);
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = MODEL_NORMAL_MATRIX * NORMAL;
	edge = vec2(UV.x, 1.0 - UV.y);
}

float noise1(float x) {
	float a = fract(sin(floor(x) * 127.1) * 43758.5453);
	float b = fract(sin((floor(x) + 1.0) * 127.1) * 43758.5453);
	return mix(a, b, fract(x));
}

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	// The beds lie on the wall's face. A lens in the wall's rock would have them right before it.
	if (!IN_SHADOW_PASS && lies_in_rock(at)) { discard; }
	// Ragged bites out of a block's edges, the same seen from its face and from under it.
	float run = abs(at.x) > 121.0 ? at.z : at.x;
	float bite = 0.65 * noise1(run / 1.9) + 0.35 * noise1(run / 0.55 + 17.0);
	// A thin block loses less, so it is never eaten into beads.
	if (min(edge.x, edge.y) < min(bite * bite * 1.25, 0.16 * (edge.x + edge.y))) { discard; }
	vec3 n = normalize(face) * (FRONT_FACING ? 1.0 : -1.0);
	vec3 w = abs(n);
	// The plane the face stands nearest to.
	vec2 uv = w.y > max(w.x, w.z) ? at.xz : (w.x > w.z ? at.zy : at.xy);
	vec3 mean = max(textureLod(grain, vec2(0.5), 10.0).rgb, vec3(0.15));
	float crack = dot(texture(grain, uv / tile_m).rgb / mean, vec3(0.3, 0.59, 0.11));
	float mottle = dot(textureLod(grain, uv / (tile_m * 3.7) + vec2(0.31, 0.57), 4.0).rgb / mean, vec3(0.3, 0.59, 0.11));
	vec3 bump = texture(grain_normal, uv / tile_m).xyz * 2.0 - 1.0;
	// The faces grow taller with height, where a view from below shortens them.
	float high = max(at.y - floor_y, 0.0);
	float rows = high < 34.0 ? log(1.0 + high / 18.0) * 10.0 : 10.61 + (high - 34.0) / broken_m.y;
	vec2 cell = w.y > max(w.x, w.z) ? uv / broken_m : vec2(uv.x / broken_m.x, rows);
	// Each block's colour shifts its cells, so no crack runs on into the next block.
	// Crooked edges: the grain's own slope pushes the cracks about.
	vec2 at_face = cell + COLOR.rg * 71.0 + bump.xy * 0.12;
	vec4 piece = broken(at_face);
	float footprint = max(fwidth(at_face.x), fwidth(at_face.y));
	float crevice = (1.0 - smoothstep(0.03, 0.1 + footprint, piece.x)) * (1.0 - smoothstep(0.3, 0.9, footprint));
	ALBEDO = COLOR.rgb * lift * mix(1.0, crack, 0.24) * mix(1.0, mottle, 0.3) * (0.82 + 0.36 * piece.y) * (1.0 - 0.2 * crevice);
	vec3 side = normalize(vec3(-n.z, 0.0, n.x) + vec3(1e-4, 0.0, 0.0));
	vec3 up = cross(n, side);
	up *= sign(up.y + 1e-4);
	vec2 tilt = (piece.zw - 0.5) * vec2(1.1, 0.9) + bump.xy * 0.6;
	NORMAL = normalize(mat3(VIEW_MATRIX) * normalize(n + side * tilt.x + up * tilt.y));
	ROUGHNESS = 0.94;
	SPECULAR = 0.2;
}
