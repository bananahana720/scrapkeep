// What a wet floor mirrors in the turbine hall: its rows of bright windows. The room is a box and the windows a band
// round it (src/presentation/pipe_look.gd cuts them by the same numbers), so the mirror image lies where it belongs.
uniform vec3 hall_low = vec3(0.0);
uniform vec3 hall_high = vec3(0.0);
uniform vec3 hall_day : source_color = vec3(0.80, 0.86, 0.88);
// Metres from one window to the next, half the width of one, and its sill and head above the floor.
uniform vec4 hall_windows = vec4(8.0, 3.2, 9.0, 17.2);
// From where to where along z the western wall has no window, because a door is there.
uniform vec2 hall_blank = vec2(0.0);
// What stands before the windows, as balls: middle and radius.
uniform vec4 hall_bulks[4];
// Fires that light the room: place and reach.
uniform vec4 hall_fires[4];
// The way each fire door looks.
uniform vec3 hall_fire_ways[4];
uniform vec3 hall_fire : source_color = vec3(1.0, 0.46, 0.16);

// How much of the day a face gets: little when it looks into the room from its rim, as the back of a door does.
float hall_shade(vec3 at, vec3 normal) {
	if (any(lessThan(at, hall_low - 2.0)) || any(greaterThan(at, hall_high + 2.0)) || at.y > hall_high.y - 1.6) {
		return 1.0;
	}
	vec3 inward = vec3(at.x < hall_low.x + 1.5 ? 1.0 : at.x > hall_high.x - 1.5 ? -1.0 : 0.0, 0.0,
		at.z < hall_low.z + 1.5 ? 1.0 : at.z > hall_high.z - 1.5 ? -1.0 : 0.0);
	return dot(normal, inward) > 0.5 ? 0.30 : 1.0;
}

vec3 hall_firelight(vec3 at, vec3 normal) {
	float lit = 0.0;
	for (int k = 0; k < 4; k++) {
		// Light through a door: it falls ahead of it and widens on the way.
		vec3 to = at - hall_fires[k].xyz;
		float ahead = dot(to, hall_fire_ways[k]);
		if (ahead < 0.05) {
			continue;
		}
		float far = max(length(to), 0.6);
		vec2 off = vec2(length(to.xz - hall_fire_ways[k].xz * ahead), abs(to.y)) - 0.7;
		vec2 beam = 1.0 - smoothstep(vec2(0.45, 0.8), vec2(0.75, 1.5), off / ahead);
		float edge = max(1.0 - pow(far / max(hall_fires[k].w, 0.01), 4.0), 0.0);
		lit += max(dot(normal, -to / far), 0.0) * edge * edge * beam.x * beam.y / (far + 1.0);
	}
	return hall_fire * lit * 3.0;
}

vec3 hall_mirror(vec3 at, vec3 normal, vec3 from_eye, float rough) {
	if (any(lessThan(at, hall_low - 0.4)) || any(greaterThan(at, hall_high))) {
		return vec3(0.0);
	}
	vec3 ray = reflect(from_eye, normal);
	vec3 wall = (mix(hall_low, hall_high, step(vec3(0.0), ray)) - at) / (abs(ray) + 0.0001) * sign(ray);
	wall = abs(wall);
	float reach = min(wall.x, wall.z);
	if (ray.y <= 0.0 || wall.y < reach) {
		return vec3(0.0);
	}
	vec3 hit = at + ray * reach;
	float blur = 0.02 + rough * reach * 0.7;
	float along = wall.x < wall.z ? hit.z - hall_low.z : hit.x - hall_low.x;
	float aside = abs(fract(along / hall_windows.x) - 0.5) * hall_windows.x;
	float up = hit.y - hall_low.y;
	// The bars between the panes, as long as the water is calm enough to show them.
	vec2 light = vec2(hall_windows.y * 2.0, hall_windows.w - hall_windows.z);
	vec2 pane = light / round(light / vec2(1.25, 1.45));
	vec2 bar = abs(fract(vec2(aside + hall_windows.y, up - hall_windows.z) / pane + 0.5) - 0.5) * pane;
	float glass = mix(1.0, smoothstep(0.05, 0.08 + blur, bar.x) * smoothstep(0.05, 0.08 + blur, bar.y), 1.0 - smoothstep(0.1, 0.5, blur));
	float seen = glass * (1.0 - smoothstep(hall_windows.y - blur, hall_windows.y + blur, aside))
		* smoothstep(hall_windows.z - blur, hall_windows.z + blur, up) * (1.0 - smoothstep(hall_windows.w - blur, hall_windows.w + blur, up));
	if (ray.x < 0.0 && wall.x < wall.z && hit.z > hall_blank.x && hit.z < hall_blank.y) {
		seen = 0.0;
	}
	for (int k = 0; k < 4; k++) {
		vec3 to = hall_bulks[k].xyz - at;
		float near = clamp(dot(to, ray), 0.0, reach);
		seen *= smoothstep(-0.15 - blur, 0.05 + blur, length(to - ray * near) - hall_bulks[k].w);
	}
	float facing = clamp(dot(-from_eye, normal), 0.0, 1.0);
	return hall_day * seen * (0.04 + 0.96 * pow(1.0 - facing, 5.0)) * pow(1.0 - rough, 2.0) * 1.5;
}
