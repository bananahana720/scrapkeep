shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;

// Granite pillars from 300 m out. Their stone is the near rock's own (highdraft_surface.gdshaderinc). Slopes,
// hollows and shade come from the kept volume of distances (tools/far_pillar.py), so every level of detail
// is lit alike.
#include "res://assets/shaders/bank_within.gdshaderinc"
#include "res://assets/park/highdraft_surface.gdshaderinc"
#include "res://assets/shaders/far_pillar.gdshaderinc"

varying vec3 place;
varying vec3 own;
varying vec3 round_n;

void vertex() {
	own = VERTEX;
	round_n = MODEL_NORMAL_MATRIX * NORMAL;
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	POSITION = far_place(MODELVIEW_MATRIX * vec4(VERTEX, 1.0), PROJECTION_MATRIX);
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
	float lit = sun_reaches(seat + own_n * 1.4, sun_way * turn, 12);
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
	float hold = smoothstep(0.34, 0.62, n.y + 0.22 * (world_patch(place.xz / 5.5) - 0.5) + 0.12 * (1.0 - corner));
	float damp = 0.55 * smoothstep(0.75, 0.25, corner) * smoothstep(0.45, 0.70, world_patch(vec2(dot(place.xz, vec2(0.7, 0.7)) / 13.0, place.y / 37.0)));
	vec3 turf = mix(vec3(0.205, 0.195, 0.070), vec3(0.082, 0.126, 0.034), world_patch(place.xz / 11.0 + place.y / 60.0));
	base = mix(base, turf, max(hold, damp));

	float facing = max(dot(rock.normal, sun_way), 0.0) * smoothstep(-0.05, 0.12, dot(n, sun_way));
	vec3 light = sun_colour * sun_energy * facing * lit + open * rock.occlusion * open_light(n);
	ALBEDO = seen_from_afar(base * light, place, CAMERA_POSITION_WORLD, TIME);
	ALBEDO = behind_bank(ALBEDO, VERTEX, INV_VIEW_MATRIX);
}
