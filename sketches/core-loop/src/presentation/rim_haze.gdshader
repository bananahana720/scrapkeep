shader_type spatial;
render_mode unshaded, cull_front, blend_mix, depth_draw_never, depth_test_disabled, fog_disabled;

uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform float extinction = .011;
uniform float opacity_limit = 1.0;
varying flat vec3 eye;
varying vec3 to_back;

void vertex() {
	eye = (inverse(MODELVIEW_MATRIX) * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	to_back = VERTEX - eye;
}

void fragment() {
	float z = texture(scene_depth, SCREEN_UV).r;
	vec4 hit = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	float dist2 = dot(hit.xyz, hit.xyz);
	if (dist2 <= 46.0 * 46.0 * hit.w * hit.w) {
		discard;
	}
	// Integrate a soft ellipsoid of suspended dust at the foot of the vault.
	// A ray that stops at the rim or a passing cart never reaches the haze.
	vec3 ray = to_back / length(VERTEX);
	float stretch = 1.0 / dot(ray, ray);
	float middle = -dot(eye, ray) * stretch;
	vec3 nearest = eye + ray * middle;
	float radial = max(0.0, 1.0 - dot(nearest, nearest));
	float span = sqrt(radial * stretch);
	float surface = sqrt(dist2) / max(hit.w, .00001);
	float start = max(0.0, middle - span);
	float stop = min(surface, middle + span);
	if (stop <= max(start, 46.0) || start >= 325.0) {
		discard;
	}
	vec3 mid = eye + ray * ((start + stop) * .5);
	float density = max(0.0, 1.0 - dot(mid, mid));
	float depth = stop - max(start, 46.0);
	ALBEDO = mix(vec3(.002, .006, .019), vec3(.011, .037, .073), smoothstep(-.45, .54, mid.y));
	// Looking back across the pit, a distant pocket of dust dissolves into the room.
	float near_bank = 1.0 - smoothstep(76.0, 325.0, start);
	ALPHA = near_bank * min(opacity_limit, 1.0 - exp(-extinction * depth * density));
}
