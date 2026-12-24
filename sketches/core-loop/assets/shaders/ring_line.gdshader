shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

// A thin line painted on the ground in a wide ring round the node. Close by it has the width of its mesh. Further off
// it widens on the ground so that it stays `least_px` thick on the screen, up to `most_m`. Each pixel takes the mean of
// what it covers, so that a line thinner than a pixel pales and does not break up into dots.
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

// All in half widths of the line, measured from its middle: how far the paint reaches, and the edge after it.
const float LINE_ENDS = 0.8;
const float EDGE_ENDS = 1.6;
// The least softness of both borders.
const float SOFT = 0.3;
// From 40 m the edge is thinner than a pixel. It stays nearly solid while the line itself is still pale.
const float EDGE_STRENGTH = 1.5;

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
	// One pixel of empty mesh on both sides, so that every pixel the line touches is drawn.
	float beside = min(2.0 / max(wide * thick, 0.0001), 8.0);
	side = UV.x < -0.99 ? -LINE_ENDS - beside : (UV.x > 0.99 ? EDGE_ENDS + beside : UV.x);
	float more = (side * wide - UV.x * mesh_m) * 0.5;
	VERTEX += out_way * more;
	VERTEX.y += UV.y * abs(more);
	seen_from = length(at);
}

// How much of a pixel at `at`, `wide` across, lies between two places.
float share(float at, float wide, float from, float to) {
	return clamp((min(at + wide * 0.5, to) - max(at - wide * 0.5, from)) / wide, 0.0, 1.0);
}

void fragment() {
	float wide = max(fwidth(side), SOFT);
	float line = share(side, wide, -LINE_ENDS, LINE_ENDS) * COLOR.r * shown;
	float edge = share(side, wide, LINE_ENDS, EDGE_ENDS) * min(EDGE_STRENGTH * shown, 1.0);
	ALBEDO = (colour * line + edge_colour * edge) / max(line + edge, 0.001);
	ALPHA = min(line + edge, 1.0) * smoothstep(gone_m, full_m, seen_from);
}
