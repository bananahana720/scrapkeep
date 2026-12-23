shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

// A thin line painted on the ground in a wide ring round the node. Close by it has the width of its mesh. Further off
// it widens on the ground so that it stays `least_px` thick on the screen, up to `most_m`. Beyond that it grows
// thinner than a pixel and would break up into dots, so it pales instead.
// Along its outer side runs a dark edge half as wide as the line, so that it can be told from pale rock and gravel.
// UV.x is the place across the line, -1 at the inner edge and 1 at the outer. UV.y is how much the ground rises for
// each metre an edge moves away from the ring's middle. COLOR.r is how much of the paint is left there.
uniform vec3 colour : source_color = vec3(1.0);
uniform vec3 edge_colour : source_color = vec3(0.1);
uniform float shown = 0.0;
uniform float mesh_m = 0.3;
uniform float least_px = 3.0;
uniform float most_m = 1.5;
// The camera comes this close when the ball stands on the line.
uniform float gone_m = 3.0;
uniform float full_m = 7.0;

// All in half widths of the line, measured from its middle.
const float FULL = 0.6;
const float EDGE_FULL = 1.7;
const float EDGE_ENDS = 2.0;
const float EDGE_STRENGTH = 0.75;

varying float cover;
varying float side;
varying float seen_from;

// Where a step along `way` at `at` moves on the screen, in pixels per metre.
vec2 px_per_m(vec3 at, vec3 way, float focal) {
	float deep = max(-at.z, 0.1);
	return focal * (way.xy * deep + at.xy * way.z) / (deep * deep);
}

void vertex() {
	vec3 out_way = normalize(vec3(VERTEX.x, 0.0, VERTEX.z));
	vec3 at = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float focal = abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y * 0.5;
	vec2 across = px_per_m(at, (MODELVIEW_MATRIX * vec4(out_way, 0.0)).xyz, focal);
	vec2 along = px_per_m(at, (MODELVIEW_MATRIX * vec4(-out_way.z, 0.0, out_way.x, 0.0)).xyz, focal);
	float thick = abs(across.x * along.y - across.y * along.x) / max(length(along), 0.0001);
	float wide = clamp(least_px / max(thick, 0.0001), mesh_m, max(most_m, mesh_m));
	cover = clamp(wide * thick, 0.0, 1.0);
	side = UV.x < 0.99 ? UV.x : EDGE_ENDS;
	float more = (side * wide - UV.x * mesh_m) * 0.5;
	VERTEX += out_way * more;
	VERTEX.y += UV.y * abs(more);
	seen_from = length(at);
}

void fragment() {
	float line = COLOR.r * smoothstep(-1.0, -FULL, side) * (1.0 - smoothstep(FULL, 1.0, side));
	float edge = EDGE_STRENGTH * COLOR.r * smoothstep(FULL, 1.0, side) * (1.0 - smoothstep(EDGE_FULL, EDGE_ENDS, side));
	float both = line + edge * (1.0 - line);
	ALBEDO = (colour * line + edge_colour * edge * (1.0 - line)) / max(both, 0.001);
	ALPHA = clamp(both, 0.0, 1.0) * shown * clamp(cover, 0.0, 1.0) * smoothstep(gone_m, full_m, seen_from);
}
