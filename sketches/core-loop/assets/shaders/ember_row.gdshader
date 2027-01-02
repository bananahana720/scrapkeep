shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never, fog_disabled, skip_vertex_transform;

// A hole with fire behind it, seen across the park. It never gets smaller than a few lines of the picture, so a row of them
// still reads as a row from the far side.
uniform vec3 ember = vec3(1.5, 0.50, 0.12);
uniform float size_m = 0.95;
// Its least height as a share of the picture's.
uniform float least = 0.0042;

varying float own;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	own = fract(sin(dot(at.xz, vec2(12.9898, 78.233))) * 437.5);
	vec3 seen = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	float size = max(size_m, least * 2.0 * -seen.z / abs(PROJECTION_MATRIX[1][1]));
	// In front of the wall it is cut into, by as much as the drawn wall may differ from the height it was placed by.
	seen *= 1.0 - min(0.3, 3.0 / max(length(seen), 1.0));
	VERTEX = seen + vec3(VERTEX.xy * vec2(size * 0.85, size), 0.0);
}

void fragment() {
	vec2 p = abs(UV - 0.5) * 2.0;
	// An arched mouth, paler low down where the fire lies.
	float mouth = 1.0 - smoothstep(0.75, 1.0, length(vec2(p.x, max(0.0, 0.5 - UV.y) * 2.0)));
	ALBEDO = mix(ember * vec3(1.0, 0.72, 0.6), ember, smoothstep(0.2, 0.8, UV.y)) * (0.6 + 0.7 * own);
	ALPHA = mouth;
}
