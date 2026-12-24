shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;

// The lake behind the dam, 0.8 to 12 km off. A mirror of the scanned sky that wind breaks up
// at two scales: broad lanes and gusts decide where it is rough, waves tip the mirror. The
// tool's shore map gives the depth, so the water pales to the colour of its floor at the edge.
uniform sampler2DArray shape_near : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2DArray shape_wide : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2DArray clear : filter_linear_mipmap, repeat_disable;
uniform vec2 sheet_at = vec2(0.0);
uniform vec3 deep_colour : source_color = vec3(0.075, 0.215, 0.235);
uniform vec3 shoal_colour : source_color = vec3(0.33, 0.35, 0.27);
uniform vec3 shore_rock = vec3(0.29, 0.16, 0.11);
uniform vec3 sun_way = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_colour : source_color = vec3(1.0, 0.85, 0.65);
uniform float sun_energy = 1.5;
uniform vec3 sky_colour : source_color = vec3(0.55, 0.62, 0.80);
uniform float sky_energy = 0.4;
uniform vec3 fill_way = vec3(0.0, 1.0, 0.0);
uniform vec3 fill_colour : source_color = vec3(0.55, 0.72, 0.89);
uniform float fill_energy = 0.0;
uniform vec2 breeze = vec2(0.91, 0.41);
#include "res://assets/shaders/bank_within.gdshaderinc"
#include "res://assets/shaders/far_air.gdshaderinc"
#include "res://assets/shaders/far_depth.gdshaderinc"
#include "res://assets/shaders/far_cloud.gdshaderinc"

varying vec3 place;
varying vec2 own;

void vertex() {
	own = VERTEX.xz + sheet_at;
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	POSITION = far_place(MODELVIEW_MATRIX * vec4(VERTEX, 1.0), PROJECTION_MATRIX);
}

// Slope of drifting waves of one length. It fades out before a wave gets as small as a pixel.
// Smooth random swells, 0 to 1.
float ripple(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	vec4 h = fract(sin(vec4(dot(i, vec2(127.1, 311.7)), dot(i + vec2(1.0, 0.0), vec2(127.1, 311.7)),
			dot(i + vec2(0.0, 1.0), vec2(127.1, 311.7)), dot(i + vec2(1.0), vec2(127.1, 311.7)))) * 43758.5453);
	return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y);
}

vec2 chop(vec2 p, float wave_m, float speed, float pixel) {
	float seen = 1.0 - smoothstep(0.16, 0.42, pixel / wave_m);
	if (seen <= 0.0) {
		return vec2(0.0);
	}
	vec2 along = vec2(dot(p, breeze), dot(p, vec2(-breeze.y, breeze.x)) * 0.45) / wave_m;
	along.x -= TIME * speed / wave_m;
	float here = ripple(along);
	vec2 tip = vec2(ripple(along + vec2(0.18, 0.0)), ripple(along + vec2(0.0, 0.18))) - here;
	return (breeze * tip.x + vec2(-breeze.y, breeze.x) * tip.y * 0.45) * seen * 3.0;
}

void fragment() {
	vec3 toward = normalize(place - CAMERA_POSITION_WORLD);
	float metres = distance(place, CAMERA_POSITION_WORLD);
	float pixel = max(length(dFdx(place.xz)), length(dFdy(place.xz)));
	float near_map = 1.0 - smoothstep(2850.0, 3000.0, max(abs(own.x), abs(own.y)));
	float edge = mix(texture(shape_wide, vec3(own / 24576.0 + 0.5, 3.0)).r, texture(shape_near, vec3(own / 6144.0 + 0.5, 3.0)).r, near_map);
	// Next to the park the collar's own shore counts.
	edge = mix(edge, texture(clear, vec3(place.xz / 2800.0 + 0.5, 5.0)).r, 1.0 - smoothstep(1330.0, 1385.0, max(abs(place.x), abs(place.z))));
	float depth = max(edge - 0.3, 0.0) * 60.0;
	float lit = mix(texture(clear, vec3(place.xz / 24576.0 + 0.5, 0.0)).r, texture(clear, vec3(place.xz / 6144.0 + 0.5, 1.0)).r,
			1.0 - smoothstep(2850.0, 3000.0, max(abs(place.x), abs(place.z))));
	lit = smoothstep(0.40, 0.60, lit);

	// Lanes the wind draws down the valley, and gusts that run over them.
	vec2 sail = place.xz - breeze * TIME * 4.5;
	vec2 lane = vec2(dot(sail, breeze) / 1500.0, dot(sail, vec2(-breeze.y, breeze.x)) / 210.0);
	float broad = ripple(lane + 0.35 * ripple(sail / 520.0));
	float gust = ripple((place.xz - breeze * TIME * 7.0) / vec2(190.0, 130.0));
	float rough = smoothstep(0.32, 0.70, 0.62 * broad + 0.38 * gust);
	rough *= smoothstep(0.0, 7.0, depth);

	vec2 tilt = (chop(place.xz, 6.5, 2.6, pixel) * 0.5 + chop(place.xz, 17.0, 4.2, pixel) * 0.7 + chop(place.xz, 46.0, 6.5, pixel) * 0.5)
			* mix(0.05, 0.20, rough);
	// Waves too small to see still lift the mirror as a crowd.
	float crowd = mix(0.018, 0.115, rough);
	vec3 up = normalize(vec3(-tilt.x, 1.0, -tilt.y));
	float cosine = clamp(dot(up, -toward), 0.0, 1.0);
	// Seen from afar, waves turn their near sides to the eye, so the water keeps some of its own dark.
	float mirror = 0.02 + 0.98 * pow(1.0 - min(cosine + mix(0.55, 1.0, smoothstep(1500.0, 5000.0, metres)) * crowd, 1.0), 5.0);
	vec3 back = reflect(toward, up);
	back.y = abs(back.y);
	vec3 sky = vec3(0.0);
	for (int i = 0; i < 3; i++) {
		vec3 ray = normalize(back + vec3(0.0, crowd * (0.35 + float(i) * 0.95), 0.0));
		sky += own_look(textureLod(sky_light, sky_uv(ray), 0.0).rgb, ray.y) * sky_level / 3.0;
	}
	// Canyon walls stand in calm water. Ruffled water tips past them to the sky.
	vec3 rock = shore_rock * (sun_colour * sun_energy * 0.30 + sky_colour * sky_energy * 0.8);
	float wall = (1.0 - smoothstep(0.03, 0.17, back.y + crowd)) * (0.75 - 0.6 * rough);
	// Far off only the water near a bank mirrors it, in a dark band the wind tears open.
	float bank = max(textureLod(shape_wide, vec3(own / 24576.0 + 0.5, 3.0), 3.0).r * 0.6 + textureLod(shape_wide, vec3(own / 24576.0 + 0.5, 3.0), 4.6).r * 0.4 - 0.3, 0.0);
	float band = smoothstep(0.62, 0.22, bank + 0.45 * (broad - 0.5) + 0.25 * (gust - 0.5));
	sky = mix(sky, rock, mix(wall, 0.85 * band, smoothstep(1500.0, 4500.0, metres)));

	vec3 day = sun_colour * sun_energy * lit * max(sun_way.y, 0.04) + sky_colour * sky_energy + fill_colour * fill_energy * fill_way.y;
	vec3 body = mix(shoal_colour, deep_colour, 1.0 - exp(-depth / 2.0)) * day;
	vec3 c = mix(body, sky, mirror);
	// The sun's path: many small mirrors, fewer the farther they must lean.
	vec3 halfway = normalize(sun_way - toward);
	float lean = dot(halfway.xz - up.xz * halfway.y, halfway.xz - up.xz * halfway.y) / max(halfway.y * halfway.y, 0.001);
	float wide = 0.0025 + crowd * crowd * 0.8;
	c += sun_colour * sun_energy * lit * mirror * min(exp(-lean / wide) * 0.055 / wide, 5.0);
	// A thin pale line where wavelets break on the rock, a few metres wide at most.
	float lap = ripple(place.xz / 9.0 + TIME * 0.12);
	c = mix(c, vec3(0.5) * day, 0.3 * smoothstep(0.75, 0.15, depth + 0.35 * lap) * (1.0 - smoothstep(4.0, 14.0, pixel)));

	// Damp air lies over the water, so its far end has no edge.
	vec3 through = air_through(CAMERA_POSITION_WORLD, place) * (1.0 - 0.8 * smoothstep(4500.0, 12000.0, metres));
	ALBEDO = under_park_fog(c * through + air_light(toward) * (1.0 - through), toward, distance(CAMERA_POSITION_WORLD, place));
	ALBEDO = behind_bank(ALBEDO, VERTEX, INV_VIEW_MATRIX);
}
