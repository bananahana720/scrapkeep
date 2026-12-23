shader_type spatial;
render_mode cull_disabled;

// Boards and poles a flood has torn loose. A unit box is stretched to the size in INSTANCE_CUSTOM.xyz, its ends are
// splintered, and it is wet all over. INSTANCE_CUSTOM.w picks its wood.
uniform sampler2DArray boards_ah : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
const float WOODS = 7.0;

varying vec3 at_m;
varying vec3 size_m;
varying float luck;

void vertex() {
	size_m = INSTANCE_CUSTOM.xyz;
	luck = INSTANCE_CUSTOM.w;
	VERTEX *= size_m;
	at_m = VERTEX;
}

void fragment() {
	float across = at_m.x + at_m.y;
	float tooth = fract(sin(floor(across * 34.0 + luck * 60.0) * 12.99 + luck * 71.0) * 43758.55);
	if (size_m.z * 0.5 - abs(at_m.z) < tooth * 0.42) {
		discard;
	}
	vec3 wood = texture(boards_ah, vec3(across / 0.2 * 0.5 + 0.5, at_m.z * 0.5 + luck * 9.0, floor(luck * WOODS))).rgb;
	ALBEDO = wood * mix(vec3(0.20, 0.17, 0.15), vec3(0.42, 0.38, 0.33), luck) * (FRONT_FACING ? 1.0 : 0.25);
	ROUGHNESS = 0.2;
	SPECULAR = 0.4;
}
