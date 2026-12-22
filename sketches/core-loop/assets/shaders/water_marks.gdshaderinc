#ifndef WORLD_WATER_MARKS
#define WORLD_WATER_MARKS

global uniform vec4 water_basin; // centre XZ, half extents
global uniform vec3 water_datum; // downstream XZ, high bank elevation

float water_basin_radius(vec2 q) {
	q.x -= (0.17 * sin(4.3 * q.y - 0.46) + 0.12 * q.y) * (1.0 - q.x * q.x);
	q.y += 0.12 * sin(4.5 * q.x + 0.57) * (1.0 - q.y * q.y);
	return length(q * (0.77 + 0.23 * abs(q)));
}

// Wet rock and the pale deposit above it. Only the visible park owns the datum.
vec2 water_marks(vec3 p) {
	float height = p.y - water_datum.z;
	if (water_basin.z <= 0.0 || height > 2.2 || height < -8.0) {
		return vec2(0.0);
	}
	vec2 offset = p.xz - water_basin.xy;
	vec2 along = water_datum.xy;
	vec2 q = vec2(dot(offset, vec2(along.y, -along.x)), dot(offset, along)) / water_basin.zw;
	if (max(abs(q.x), abs(q.y)) > 1.2) {
		return vec2(0.0);
	}
	float bank = (water_basin_radius(q) - 0.85) * water_basin.z;
	float stain = 0.09 * sin(1.6 * p.x + 0.8 * p.z) + 0.04 * sin(4.8 * p.z - 3.1 * p.x);
	float shore = max(height + stain, bank * 0.32);
	float wet = 1.0 - smoothstep(0.08, 0.72, shore);
	float salt = 1.0 - smoothstep(0.04, 0.35, abs(height + 0.5 * stain - 1.12));
	return vec2(wet, salt * (1.0 - smoothstep(0.0, 3.2, bank)));
}
#endif
