shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
stencil_mode read, compare_not_equal, 96;

// One line round all of a machine that is gone before the lens, never round each of its parts: what
// lens_line_mask.gdshader has marked is left out. Dark ink, and wider and red while the machine is about to strike.

uniform vec3 quiet : source_color = vec3(0.10, 0.11, 0.13);
uniform vec3 warning : source_color = vec3(1.0, 0.204, 0.125);
// In pixels of a picture 1080 high.
uniform vec2 wide = vec2(3.5, 5.0);
// x: how much of the machine stays, y: how near it is to striking.
instance uniform vec2 near_kept : instance_index(8) = vec2(1.0, 0.0);
// How much of the line is drawn: none of it while most of the machine is outside the picture.
instance uniform float line_fits : instance_index(9) = 1.0;

void vertex() {
	vec4 at = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec2 out_way = (PROJECTION_MATRIX * vec4(MODELVIEW_NORMAL_MATRIX * NORMAL, 0.0)).xy * VIEWPORT_SIZE;
	float far = length(out_way);
	if (far > 0.0001) {
		at.xy += out_way / far * mix(wide.x, wide.y, near_kept.y) * VIEWPORT_SIZE.y / 1080.0 * 2.0 / VIEWPORT_SIZE * at.w;
	}
	POSITION = at;
}

void fragment() {
	ALBEDO = mix(quiet, warning, near_kept.y);
	ALPHA = (1.0 - near_kept.x) * line_fits;
}
