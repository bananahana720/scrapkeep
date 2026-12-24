#ifndef WORLD_WATER_MARKS
#define WORLD_WATER_MARKS

global uniform vec4 water_basin; // centre XZ, half extents
global uniform vec3 water_datum; // downstream XZ, high bank elevation

float water_basin_radius(vec2 q) {
	q.x -= (0.17 * sin(4.3 * q.y - 0.46) + 0.12 * q.y) * (1.0 - q.x * q.x);
	q.y += 0.12 * sin(4.5 * q.x + 0.57) * (1.0 - q.y * q.y);
	return length(q * (0.77 + 0.23 * abs(q)));
}

// Also used by the surface. Height limits the depth on the uphill side,
// the footprint limits it on the dry flat. Both slopes are in metres.
float water_bank_depth(vec3 p, vec2 q, float width_m, float level_m) {
	float tide_line = 0.055 * sin(1.6 * p.x + 0.8 * p.z) + 0.034 * sin(4.8 * p.z - 3.1 * p.x);
	float shelf = (0.85 - water_basin_radius(q)) * width_m * 0.33;
	return min(level_m - p.y, shelf) - tide_line;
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
	float bank = -water_bank_depth(p, q, water_basin.z, water_datum.z);
	float wet = 1.0 - smoothstep(0.10, 0.40, bank);
	float salt = 1.0 - smoothstep(0.04, 0.24, abs(bank - 0.83));
	return vec2(wet, salt);
}
#endif
