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
	// Broken edges of the skylight cast fingers of shade across both the dust
	// and the first solid ledge. The light falls away before the end of the volume.
	vec2 slit = p.xz * vec2(4.6, 2.8);
	float gaps = env_noise2(slit) * .69 + env_noise2(slit * 2.6 + 7.2) * .31;
	float haze = env_noise2(p.xy * 3.0 + TIME * vec2(.085, .025));
	float soft_radial = pow(radial, 1.85);
	float vert_fade = smoothstep(-.98, .12, p.y) * smoothstep(.96, .35, p.y);
	float dust = min(thickness * .021, .38) * soft_radial * vert_fade;
	float streak = smoothstep(.18, .72, gaps) * (.74 + .46 * haze);
	vec3 hit = eye + ray * stop;
	float pool = max(0.0, 1.0 - dot(hit, hit));
	if (lamp > .5) {
		float cone = 1.0 - smoothstep(.22, 1.0, length(p.xz) / max(.22, .62 - p.y * .45));
		dust *= pow(cone, 1.65) * 1.92;
		if (clearance > 0.0) {
			dust *= .56 * smoothstep(.14, .68, gaps);
		}
		streak = (.56 + .62 * gaps) * (.70 + .48 * haze);
	}
	ALBEDO = mix(vec3(1.0, .70, .43), vec3(1.0, .55, .20), lamp);
	float weight = smoothstep(0.0, max(.03, clearance * 1.8), thickness);
	ALPHA = weight * fade * (dust + .22 * pool * pool * soft_radial) * (.14 + streak * .86);
}
