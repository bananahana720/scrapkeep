shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;

// Granite pillars from 300 m out. Their stone is the near rock's own (highdraft_surface.gdshaderinc). Slopes,
// hollows and shade come from the kept volume of distances (tools/far_pillar.py), so every level of detail
// is lit alike.
uniform sampler3D solid : filter_linear, repeat_disable;
uniform vec3 sun_way = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_colour : source_color = vec3(1.0, 0.85, 0.65);
uniform float sun_energy = 1.5;
uniform vec3 sky_colour : source_color = vec3(0.55, 0.62, 0.80);
uniform float sky_energy = 0.4;
uniform vec3 fill_way = vec3(0.0, 1.0, 0.0);
uniform vec3 fill_colour : source_color = vec3(0.55, 0.72, 0.89);
uniform float fill_energy = 0.0;
#include "res://assets/shaders/far_air.gdshaderinc"
#include "res://assets/shaders/far_depth.gdshaderinc"
#include "res://assets/shaders/far_cloud.gdshaderinc"
#include "res://assets/park/highdraft_surface.gdshaderinc"

// As in tools/far_pillar.py.
const vec3 VOLUME_M = vec3(153.6, 409.6, 153.6);
const float FOOT = -70.0;
const float REACH = 8.0;

varying vec3 place;
varying vec3 own;
varying vec3 round_n;

void vertex() {
	own = VERTEX;
	round_n = MODEL_NORMAL_MATRIX * NORMAL;
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	POSITION = far_place(MODELVIEW_MATRIX * vec4(VERTEX, 1.0), PROJECTION_MATRIX);
}

// Metres into the stone at a place in the pillar's own block, up to REACH either way.
float depth_at(vec3 p) {
	vec3 at = vec3(p.x, p.y - FOOT, p.z) / VOLUME_M + vec3(0.5, 0.0, 0.5);
	return (textureLod(solid, at.xzy, 0.0).r - 0.5) * 2.0 * REACH;
}

void fragment() {
	float pixel = max(length(dFdx(own)), length(dFdy(own)));
	vec3 rough_n = normalize(round_n);
	mat3 turn = mat3(normalize(MODEL_MATRIX[0].xyz), normalize(MODEL_MATRIX[1].xyz), normalize(MODEL_MATRIX[2].xyz));
	// The mesh lies near the kept surface but not on it, so step onto it first.
	vec3 own_n = rough_n * turn;
	vec3 seat = own + own_n * clamp(depth_at(own), -3.0, 3.0);
	float e = max(1.2, pixel);
	vec3 g = vec3(depth_at(seat + vec3(e, 0.0, 0.0)) - depth_at(seat - vec3(e, 0.0, 0.0)),
			depth_at(seat + vec3(0.0, e, 0.0)) - depth_at(seat - vec3(0.0, e, 0.0)),
			depth_at(seat + vec3(0.0, 0.0, e)) - depth_at(seat - vec3(0.0, 0.0, e)));
	own_n = normalize(mix(own_n, -normalize(g + own_n * -0.02), 0.85));
	vec3 n = turn * own_n;
	// How open the air is a few steps out, close by for cracks and farther out for corners.
	float crack = clamp(-depth_at(seat + own_n * 2.5) / 2.5, 0.0, 1.0);
	float corner = clamp(-depth_at(seat + own_n * 8.0) / 7.5, 0.0, 1.0);
	float bay = clamp(-depth_at(seat + own_n * 19.0) / 7.8, 0.0, 1.0);
	float open = (0.35 + 0.65 * crack) * (0.45 + 0.55 * corner) * (0.65 + 0.35 * bay);
	// Its own shade: walk toward the sun and keep the narrowest pass.
	vec3 way = sun_way * turn;
	float lit = 1.0;
	float walk = 2.2;
	for (int i = 0; i < 12; i++) {
		float clear = -depth_at(seat + own_n * 1.4 + way * walk);
		lit = min(lit, 0.5 + clear / (0.05 * walk + 0.5));
		walk += clamp(clear, 1.6 + 0.12 * walk, 14.0);
	}
	lit = clamp(lit, 0.0, 1.0);
	lit *= lit * (3.0 - 2.0 * lit);

	Surface rock = high_rock(place, n, 1.0, 0.0, place);
	vec3 base = rock.albedo;
	// Thin beds show as fine level lines, whole storeys differ a little in tone and hollows keep their stain.
	float level = place.y + 2.5 * world_patch(place.xz / 43.0);
	float upright = 1.0 - smoothstep(0.35, 0.75, n.y);
	float storey = world_patch(vec2(level / 17.0, 3.3));
	float line = smoothstep(0.60, 0.78, world_patch(vec2(level / 1.7, dot(place.xz, vec2(0.02, 0.017)))));
	base *= 1.0 + upright * (0.34 * (storey - 0.5) - 0.22 * line * (1.0 - smoothstep(0.7, 2.4, pixel)));
	base *= mix(vec3(0.62, 0.60, 0.56), vec3(1.0), smoothstep(0.1, 0.7, crack));
	// Moss and grass hold wherever soil can lie, and a green breath climbs the damp corners.
	float hold = smoothstep(0.42, 0.72, n.y + 0.22 * (world_patch(place.xz / 5.5) - 0.5) + 0.12 * (1.0 - corner));
	float damp = 0.42 * smoothstep(0.75, 0.25, corner) * smoothstep(0.45, 0.70, world_patch(vec2(dot(place.xz, vec2(0.7, 0.7)) / 13.0, place.y / 37.0)));
	vec3 turf = mix(vec3(0.225, 0.190, 0.075), vec3(0.098, 0.122, 0.036), world_patch(place.xz / 11.0 + place.y / 60.0));
	base = mix(base, turf, max(hold, damp));

	float facing = max(dot(rock.normal, sun_way), 0.0) * smoothstep(-0.05, 0.12, dot(n, sun_way));
	// The cloud below is a second sky: bright, and lit by the same sun.
	vec3 sun = sun_colour * sun_energy;
	vec3 sky = sky_colour * sky_energy;
	vec3 below = 0.16 * sun * max(sun_way.y, 0.12) + 0.45 * sky;
	vec3 light = sun * facing * lit + open * rock.occlusion * (mix(below, sky, 0.5 + 0.5 * n.y)
			+ fill_colour * fill_energy * max(dot(n, fill_way), 0.0));
	vec3 toward = normalize(place - CAMERA_POSITION_WORLD);
	vec3 through = air_through(CAMERA_POSITION_WORLD, place);
	vec3 seen = base * light;
	// Cloud laps against the rock and thins out above its own top.
	float over = place.y - sea_level - sea_top(place.xz, TIME);
	over -= 26.0 * world_patch(vec2(dot(place.xz, vec2(0.7, 0.7)) / 60.0 - 0.05 * TIME, place.y / 24.0)) - 8.0;
	seen = mix(cloud_light(sun, sky, 0.30), seen, 1.0 - exp(-max(over, 0.0) / 14.0));
	ALBEDO = under_park_fog(seen * through + air_light(toward) * (1.0 - through), toward, distance(CAMERA_POSITION_WORLD, place));
}
