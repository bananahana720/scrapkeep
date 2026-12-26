shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, depth_test_disabled, depth_draw_never;

// A line of even width on the screen, pale inside and dark outside. NORMAL points across the line,
// UV.x is the way along it (0 to 1 the first outline, 1 to 2 the second), UV.y the side, UV2.x counts the dashes,
// UV2.y is how much farther out a corner lies: a stored NORMAL always has length 1.
// The ball that looks at it must not cover it, so depth is not asked; pair_loop.gd shows it only in open sight.
uniform float pale_px = 1.5;
uniform float dark_px = 1.5;
// Never narrower than this on a screen 1080 high, grown about the mesh's origin.
uniform float least_px = 72.0;
uniform float wide = 1.0;
uniform vec3 pale : source_color = vec3(1.0);
uniform float run = 2.0;
uniform float strength = 1.0;
// Its rules look only four times a second: nearer to the lens than this, or behind it, nothing is drawn.
const float NEAREST_M = 1.0;

void vertex() {
	vec4 mid = MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
	vec4 at = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float size = length(MODELVIEW_MATRIX[0].xyz);
	float per_px = 2.0 * -mid.z / (abs(PROJECTION_MATRIX[1][1]) * 1080.0);
	at.xyz = mid.xyz + (at.xyz - mid.xyz) * max(1.0, least_px * per_px / (wide * size));
	at.xyz += (MODELVIEW_MATRIX * vec4(NORMAL * UV2.y, 0.0)).xyz / size * (pale_px + dark_px) * per_px;
	POSITION = mid.z < -NEAREST_M ? PROJECTION_MATRIX * at : vec4(2.0, 2.0, 2.0, 1.0);
}

void fragment() {
	if (UV.x > run || fract(UV2.x) > 0.62) {
		discard;
	}
	float px = abs(UV.y) * (pale_px + dark_px);
	ALBEDO = mix(pale, vec3(0.0), smoothstep(pale_px - 0.5, pale_px + 0.5, px));
	ALPHA = strength;
}
