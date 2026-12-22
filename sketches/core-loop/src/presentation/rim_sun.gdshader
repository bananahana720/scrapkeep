shader_type spatial;
render_mode unshaded, cull_front, blend_add, depth_draw_never, depth_test_disabled, fog_disabled;
#include "res://assets/shaders/env_weathering.gdshaderinc"

uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform float clearance = 0.0;
varying vec3 eye;
varying vec3 back;
varying flat float fade;
varying flat float lamp;

void vertex() {
	eye = (inverse(MODELVIEW_MATRIX) * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	back = VERTEX;
	lamp = INSTANCE_CUSTOM.r;
	fade = 1.0 - smoothstep(220.0, 250.0, distance(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD));
	if (fade == 0.0) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	// Clip a ray through the ellipsoid to the first opaque surface, including when inside it.
	vec3 ray = (back - eye) / length(VERTEX);
	float stretch = 1.0 / dot(ray, ray);
	float middle = -dot(eye, ray) * stretch;
	vec3 nearest = eye + ray * middle;
	float radial = max(0.0, 1.0 - dot(nearest, nearest));
	float span = sqrt(radial * stretch);
	float z = texture(scene_depth, SCREEN_UV).r;
	vec4 surface = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	float start = max(clearance, middle - span);
	float depth = length(surface.xyz) / max(surface.w, .00001);
	float stop = min(depth, middle + span);
	float thickness = max(stop - start, 0.0);
	if (thickness <= 0.0) {
		discard;
	}
	vec3 p = eye + ray * (start + thickness * .5);
	vec2 slit = p.xz * vec2(4.6, 2.8);
	float gaps = env_noise2(slit) * .69 + env_noise2(slit * 2.6 + 7.2) * .31;
	float haze = env_noise2(p.xy * 3.0 + TIME * vec2(.085, .025));
	float dust = min(thickness * .023, .44) * radial;
	float streak;
	vec3 hit = eye + ray * stop;
	float pool = max(0.0, 1.0 - dot(hit, hit));
	// Broken edges of the skylight cast fingers of shade across the first solid ledge.
	float ledge = .16 + smoothstep(.17, .67, gaps) * (.76 + .48 * haze);
	if (lamp > .5) {
		// Lit dust, not a beam: thickest under the hood, thinning downward, with no side to see.
		float cone = 1.0 - smoothstep(0.0, 1.0, length(p.xz) / max(.18, .6 - p.y * .45));
		dust *= cone * smoothstep(-.35, 1.0, p.y) * 1.6 * smoothstep(-.98, .17, p.y);
		streak = (.8 + .3 * gaps) * (.72 + .5 * haze);
		ledge = .16 + streak;
	} else {
		// Daylight through a hole: one soft body with no side to point at, brightest at the
		// hole (p.y -.6) and gone before the floor.
		dust *= radial * 1.5 * smoothstep(-.94, -.6, p.y) * (1.0 - .6 * smoothstep(-.55, .5, p.y));
		streak = .58 + .28 * haze;
	}
	ALBEDO = mix(vec3(1.0, .69, .41), vec3(1.0, .54, .18), lamp);
	float weight = smoothstep(0.0, max(.02, clearance * 1.5), thickness);
	ALPHA = weight * fade * (dust * (.16 + streak) + .24 * pool * pool * ledge);
}
