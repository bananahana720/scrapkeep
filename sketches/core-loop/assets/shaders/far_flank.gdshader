shader_type spatial;

// The rock under a high park's decks, from the rim down into the cloud (tools/far_flank.py). It meets the park's own
// walls, so the engine lights it like them. Down in the cloud it is lost as the far pillars are.
#include "res://assets/park/highdraft_surface.gdshaderinc"
uniform vec3 sun_colour : source_color = vec3(1.0, 0.85, 0.65);
uniform float sun_energy = 1.5;
uniform vec3 sky_colour : source_color = vec3(0.55, 0.62, 0.80);
uniform float sky_energy = 0.4;
#include "res://assets/shaders/far_cloud.gdshaderinc"

varying vec3 place;
varying vec3 face;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 n = normalize(face);
	float open = UV.x;
	float corner = 1.0 - UV.y;
	Surface rock = high_rock(place, n, 0.0, 0.0, place);
	vec3 base = rock.albedo * mix(vec3(0.66, 0.64, 0.60), vec3(1.0), smoothstep(0.15, 0.8, corner));
	// Whole storeys differ a little in tone.
	float upright = 1.0 - smoothstep(0.35, 0.75, n.y);
	float level = place.y + 2.5 * world_patch(place.xz / 43.0);
	base *= 1.0 + upright * 0.30 * (world_patch(vec2(level / 17.0, 3.3)) - 0.5);
	// Moss and grass hold wherever soil can lie, and a green breath climbs the damp corners.
	float hold = n.y + 0.34 * (world_patch(place.xz / 5.5) - 0.5) + 0.26 * (world_patch(place.xz / 1.3 + 4.1) - 0.5) + 0.30 * (UV.y - 0.45);
	hold = smoothstep(0.62, 0.86, hold);
	float damp = 0.30 * smoothstep(0.75, 0.25, corner) * smoothstep(0.45, 0.70, world_patch(vec2(dot(place.xz, vec2(0.7, 0.7)) / 13.0, place.y / 37.0)));
	vec3 turf = mix(vec3(0.150, 0.140, 0.055), vec3(0.072, 0.100, 0.032), world_patch(place.xz / 11.0 + place.y / 60.0));
	base = mix(base, turf * (0.65 + 0.7 * world_patch(place.xz * 1.35)), max(hold, damp));

	// Cloud laps against whatever stands in it and thins out above its own top, as in far_pillar.gdshaderinc.
	float over = place.y - sea_level - sea_top(place.xz, TIME);
	over -= 26.0 * world_patch(vec2(dot(place.xz, vec2(0.7, 0.7)) / 60.0 - 0.05 * TIME, place.y / 24.0)) - 8.0;
	float lost = exp(-max(over, 0.0) / 14.0);
	ALBEDO = base * (1.0 - lost);
	EMISSION = cloud_light(sun_colour * sun_energy, sky_colour * sky_energy, 0.30) * lost;
	NORMAL = normalize(mat3(VIEW_MATRIX) * rock.normal);
	AO = rock.occlusion * open;
	AO_LIGHT_AFFECT = 0.35;
	ROUGHNESS = rock.roughness;
	SPECULAR = 0.3 * (1.0 - lost);
}
