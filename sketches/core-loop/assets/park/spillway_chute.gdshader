shader_type spatial;
render_mode cull_disabled;

// The same surface carries the falling sheet, its curling impact crown
// and the shallow channel beyond. Vertex alpha selects the flow profile.
global uniform float water_flow_scale;
uniform sampler2D erosion : source_color, repeat_enable, filter_linear_mipmap;
#include "res://assets/shaders/world_water.gdshaderinc"

void vertex() {
	float time = TIME * water_flow_scale;
	float gust = sin(14.0 * UV.y + COLOR.g * 23.0 + UV.x * 6.0 - 5.7 * time);
	if (COLOR.a > 0.75) {
		float spray = smoothstep(0.09, 0.97, UV.y);
		VERTEX.x += 0.21 * gust * spray;
		VERTEX.y -= 0.48 * smoothstep(0.90, 1.0, UV.y);
		VERTEX.z += 0.15 * sin(8.0 * UV.x + 1.1 * gust) * spray;
	} else if (COLOR.a > 0.4) {
		// Keep both edges rooted where the broken surface meets the bed.
		float jet = sin(TAU * (6.0 * UV.x - 0.78 * time + COLOR.g));
		VERTEX.y += (0.37 * jet + 0.13 * gust) * sin(PI * UV.y);
	} else {
		VERTEX.y += 0.038 * gust;
	}
}

#include "res://assets/shaders/chase_clearance.gdshaderinc"

void fragment() {
	if (chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	float t = TIME * water_flow_scale;
	float y = UV.y;
	float edge = abs(2.0 * UV.x - 1.0);
	vec3 foam = vec3(1.0, 0.99, 0.94);
	vec3 clear = vec3(0.043, 0.109, 0.094);
	float white;
	float opacity;
	vec2 bump;
	if (COLOR.a > 0.75) {
		// The sheet's rows trace equal time steps on a ballistic arc.
		// Keep the lip fixed and stretch the moving ribs as the sheet drops.
		float flight = y - t * (0.31 + 0.13 * COLOR.g);
		vec2 strand = vec2(UV.x * 0.91 + COLOR.g * 4.2, flight);
		vec2 drift = texture(erosion, strand * vec2(0.57, 1.42)).rg - 0.48;
		float tear = smoothstep(0.04, 0.91, y);
		strand.x += drift.x * (0.07 + 0.50 * tear);
		vec2 ribs = texture(erosion, strand * vec2(2.4, 0.53)).rg - 0.48;
		vec2 spray = texture(erosion, strand * vec2(4.71, 1.62) + ribs * 0.048).rg - 0.48;
		float density = 0.47 + 0.52 * drift.y + 0.68 * ribs.r + 0.44 * spray.g;
		float split = edge + 0.17 * tear + (0.52 - density) * (1.02 + 2.6 * tear);
		float core = 1.0 - smoothstep(0.53, 1.06, split);
		float air = smoothstep(0.02, 0.65, y + 1.02 * (density - 0.45));
		white = mix(0.11, 0.90, air) + 1.22 * ribs.y + 0.93 * spray.r;
		white += smoothstep(0.77, 1.0, y) * 0.28;
		opacity = core * mix(0.56, 1.0, air) * smoothstep(0.16, 0.53, density + 0.28 * (1.0 - tear));
		bump = vec2(ribs.x + spray.x, drift.y * 0.75);
	} else {
		bool crown = COLOR.a > 0.4;
		vec2 bed = vec2(y * 13.0, UV.x * (crown ? 42.0 : 12.0) + 45.0 * COLOR.g);
		vec3 flow = water_current(erosion, bed, t * (crown ? 6.0 : 3.6));
		bump = flow.xy;
		if (crown) {
			float lift = sin(PI * y);
			float plume = flow.z + 0.48 * flow.x - 0.28 * lift;
			white = 0.87 + flow.y;
			opacity = (0.81 - 0.55 * lift) * smoothstep(0.21, 0.62, plume);
			opacity *= 1.0 - smoothstep(0.56, 0.98, y);
		} else {
			float energy = 1.0 - smoothstep(0.04, 0.92, y);
			white = smoothstep(0.49, 0.79, flow.z + 0.29 * energy);
			opacity = (1.0 - smoothstep(0.52, 1.0, edge + flow.x)) * (0.57 + 0.43 * white);
			opacity *= 1.0 - smoothstep(0.60, 1.0, y + 0.24 * flow.y);
		}
	}
	white = clamp(white, 0.0, 1.0);
	ALBEDO = mix(clear, foam, white) * (0.82 + 0.18 * COLOR.r + white * (0.56 + 0.85 * bump.x));
	// As the stream aerates, droplets scatter skylight from above the sheet.
	vec3 up = VIEW_MATRIX[1].xyz;
	NORMAL = normalize(mix(NORMAL, up, white * 0.76) + vec3(bump * 0.86, 0.0));
	ROUGHNESS = mix(0.18, 0.61, white);
	SPECULAR = 0.28;
	BACKLIGHT = ALBEDO * 0.52;
	ALPHA = opacity;
}
