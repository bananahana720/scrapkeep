shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, skip_vertex_transform;

// A dark line round a shape: copies of it, each moved a little to another side and all of them set back along the line of
// sight, so that only what sticks out round the shape is seen. Lengths are in the units of the mesh.
uniform vec4 tint : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float wide = 0.1;
uniform float behind = 1.0;
uniform float copies = 8.0;

void vertex() {
	vec3 at = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float metre = length(MODELVIEW_MATRIX[0].xyz);
	float turn = TAU * float(INSTANCE_ID) / copies;
	at.xy += vec2(cos(turn), sin(turn)) * wide * metre;
	// A flame, which can be seen through, has no edge.
	VERTEX = COLOR.a < 0.99 ? vec3(0.0) : at * (1.0 + behind * metre / max(-at.z, 0.1));
}

void fragment() {
	ALBEDO = tint.rgb;
}
