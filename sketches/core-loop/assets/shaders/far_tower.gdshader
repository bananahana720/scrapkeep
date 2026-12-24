shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;

// Dead clock towers far out in the cloud behind the last boss. A few windows and the clocks' faces still shine.
#include "res://assets/shaders/bank_within.gdshaderinc"
#include "res://assets/park/highdraft_surface.gdshaderinc"
#include "res://assets/shaders/far_pillar.gdshaderinc"

// 1 as found, less once the fight is won (far_land.gd lights_down).
uniform float lights = 1.0;
uniform vec3 window_colour : source_color = vec3(1.0, 0.62, 0.26);
uniform vec3 clock_colour : source_color = vec3(1.0, 0.84, 0.58);

varying vec3 place;
varying vec3 face;
varying float shines;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = MODEL_NORMAL_MATRIX * NORMAL;
	shines = UV.x;
	POSITION = far_place(VIEW_MATRIX * vec4(place, 1.0), PROJECTION_MATRIX);
}

void fragment() {
	vec3 n = normalize(face);
	Surface rock = high_rock(place, n, 0.6, 0.0, place);
	// Courses of cut stone, darker where rain ran for ages.
	float course = smoothstep(0.42, 0.5, abs(fract(place.y / 4.5) - 0.5)) * (1.0 - smoothstep(0.8, 3.0, length(fwidth(place))));
	vec3 base = rock.albedo * vec3(0.92, 0.88, 0.84) * (1.0 - 0.35 * course);
	base *= 0.72 + 0.4 * world_patch(vec2(dot(place.xz, vec2(0.7, 0.7)) / 6.0, place.y / 60.0));
	vec3 light = sun_colour * sun_energy * max(dot(rock.normal, sun_way), 0.0) + open_light(n);
	float window = step(0.75, shines);
	float clock = step(0.25, shines) - window;
	vec3 seen = mix(base * light, base * light * 0.35, clamp(shines * 2.0, 0.0, 1.0));
	seen += lights * (window * window_colour * 4.5 + clock * clock_colour * 1.6);
	ALBEDO = seen_from_afar(seen, place, CAMERA_POSITION_WORLD, TIME);
	ALBEDO = behind_bank(ALBEDO, VERTEX, INV_VIEW_MATRIX);
}
