// Camp stands far from the parks' own origin. `home` is where its middle lies, and every
// map of Camp counts from there. The sun is already behind the east rim: only rock above
// the shade it throws still burns, so that light is worked out here and not by a lamp.
uniform vec3 home = vec3(0.0);
uniform vec3 last_sun_way = vec3(0.94, 0.07, -0.34);
uniform vec3 last_sun_colour : source_color = vec3(1.0, 0.5, 0.24);
uniform float last_sun_energy = 0.0;
// Height of the shade on the west wall, and how far it falls for every metre away from the sun.
uniform float shade_y = 27.0;
uniform float shade_fall = 0.07;

// The burning wall in the west throws a little of its own colour back over the canyon floor.
const vec3 GLOWING = vec3(-104.0, 42.0, -6.0);

vec3 wall_glow(vec3 place, vec3 normal) {
	vec3 to = GLOWING - place;
	to.z *= 0.35;
	float far_m = length(to);
	float seen = max(dot(normal, to / far_m) * 0.75 + 0.25, 0.0);
	return vec3(1.0, 0.46, 0.27) * last_sun_energy * 0.125 * seen / (1.0 + far_m * far_m / 9000.0);
}

vec3 last_sun(vec3 place, vec3 normal, float open) {
	vec2 toward = normalize(last_sun_way.xz);
	float along = dot(place.xz, vec2(-toward.y, toward.x));
	// The outline of the rim that throws the shade.
	float rim = 5.0 * (world_patch(vec2(along / 41.0, 3.1)) - 0.5) + 2.2 * (world_patch(vec2(along / 9.0, 8.4)) - 0.5);
	float line = shade_y + rim + shade_fall * (dot(place.xz, toward) + 90.0);
	float lit = smoothstep(-1.1, 1.5, place.y - line);
	return last_sun_colour * last_sun_energy * lit * open * max(dot(normal, last_sun_way), 0.0) + wall_glow(place, normal) * open * (1.0 - lit);
}

// What a mirror on the ground sees: the sky that deepens upwards, and in the west the wall with its lit crown.
uniform vec3 evening_low : source_color = vec3(0.70, 0.60, 0.57);
uniform vec3 evening_high : source_color = vec3(0.29, 0.40, 0.60);

vec3 evening(vec3 place, vec3 way) {
	vec3 sky = mix(evening_low, evening_high, smoothstep(0.0, 0.55, way.y));
	// Low down it is not sky but the far country, as blue as it stands on the horizon.
	float mesas = 0.075 + 0.05 * (world_patch(vec2(way.x, way.z) * 5.0) - 0.5);
	sky = mix(vec3(0.075, 0.080, 0.125), sky, smoothstep(mesas - 0.012, mesas + 0.012, way.y));
	float west = max(-way.x, 0.001);
	float up = place.y + way.y / west * max(place.x + 92.0, 1.0);
	float along = place.z + way.z / west * max(place.x + 92.0, 1.0);
	float wall = smoothstep(0.02, 0.10, -way.x) * smoothstep(47.0, 44.0, up + 5.0 * world_patch(vec2(along / 11.0, 2.0))) * smoothstep(-125.0, -100.0, along);
	vec3 rock = mix(vec3(0.12, 0.085, 0.09), last_sun_colour * vec3(0.105, 0.072, 0.064) * last_sun_energy, smoothstep(shade_y - 2.0, shade_y + 2.0, up));
	return mix(sky, rock, wall);
}
