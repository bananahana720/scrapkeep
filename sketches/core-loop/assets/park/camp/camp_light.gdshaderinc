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

vec3 last_sun(vec3 place, vec3 normal, float open) {
	vec2 toward = normalize(last_sun_way.xz);
	float along = dot(place.xz, vec2(-toward.y, toward.x));
	// The outline of the rim that throws the shade.
	float rim = 5.0 * (world_patch(vec2(along / 41.0, 3.1)) - 0.5) + 2.2 * (world_patch(vec2(along / 9.0, 8.4)) - 0.5);
	float line = shade_y + rim + shade_fall * (dot(place.xz, toward) + 90.0);
	float lit = smoothstep(-1.1, 1.5, place.y - line);
	return last_sun_colour * last_sun_energy * lit * open * max(dot(normal, last_sun_way), 0.0);
}
