shader_type spatial;
render_mode cull_disabled;

// The same surface carries the falling sheet, its curling impact crown
// and the shallow channel beyond. Vertex alpha selects the flow profile.
global uniform float water_flow_scale;
uniform sampler2D erosion : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D whitewater : source_color, repeat_enable, filter_linear_mipmap_anisotropic;

void vertex() {
	float time = TIME * water_flow_scale;
	float gust = sin(14.0 * UV.y + COLOR.g * 23.0 + UV.x * 6.0 - 5.7 * time);
	if (COLOR.a > 0.75) {
		float spray = smoothstep(0.09, 0.97, UV.y);
		VERTEX.x += 0.32 * gust * spray;
		VERTEX.y -= 0.48 * smoothstep(0.90, 1.0, UV.y);
		VERTEX.z += 0.26 * sin(8.0 * UV.x + 3.0 * gust) * spray;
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
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	float t = TIME * water_flow_scale;
	float spray = step(0.4, COLOR.a) * (1.0 - step(0.75, COLOR.a));
	float runout = 1.0 - step(0.4, COLOR.a);
	float distance_m = length(VERTEX);
	float speed = 0.73 + 0.56 * COLOR.g + spray * 0.44;
	vec2 fall = vec2(UV.x * (1.0 + spray * 2.7), UV.y - t * speed);
	vec2 warp = texture(erosion, fall * vec2(0.84, 0.67) + COLOR.g).rg;
	vec3 braid = texture(whitewater, fall * vec2(1.72, 0.54 + runout) + warp * 0.18).rgb;
	vec2 fine = vec2(fall.x * 5.8, UV.y * 1.38 - 2.24 * t);
	vec3 drops = texture(erosion, fine + 0.23 * warp + COLOR.g).rgb;
	float hem = abs(UV.x - 0.5) * 2.0 * (1.0 - spray);
	float mist = smoothstep(0.63, 1.01, UV.y) * (1.0 - runout);
	float strand = mix(braid.r, drops.g, 0.43);
	float streak = 0.55 * braid.g + 0.34 * drops.r + 0.24 * warp.g;
	float split = 0.0;
	float fan = 0.0;
	if (spray > 0.5) {
		// Only the low rolling lip stays solid. Open the rising crown into
		// jets and droplets so the mist behind it shows between the crests.
		float crest = smoothstep(0.06, 0.98, sin(PI * UV.y));
		float fingers = sin(TAU * 9.0 * UV.x + 7.0 * warp.g - 3.4 * t + COLOR.b);
		float flecks = 0.5 * streak + 0.33 * warp.r + 0.28 * drops.g + 0.079 * fingers;
		float cut = 0.34 + 0.37 * crest + 0.19 * smoothstep(0.86, 1.0, UV.y);
		if (flecks < cut + 0.21 * (1.0 - smoothstep(5.0, 15.0, distance_m))) {
			discard;
		}
	} else {
		// Break the silhouettes at two scales so distant outlets keep uneven
		// fingers after the fine whitewater has fallen into the mip chain.
		float flicker = sin(23.0 * UV.y + 11.0 * UV.x + 30.0 * COLOR.g - 4.2 * t);
		float scallop = 0.23 * flicker + 1.34 * (warp.r - 0.47) + 0.52 * (drops.g - 0.42);
		split = 0.76 * hem * hem + 0.75 * (1.0 - strand) + (0.38 + 0.52 * UV.y) * scallop * hem;
		if (runout < 0.5) {
			// A fast thread pulls free of the outer sheet between the lip and the toe.
			fan = smoothstep(0.04, 0.66, UV.y);
			float thread = sin(27.0 * UV.x + 7.0 * warp.g + 13.0 * COLOR.b + 2.0 * flicker);
			split += fan * (0.31 * thread + 0.41 * (0.59 - streak)) * (0.41 + hem);
		}
		if (split > 1.04) {
			discard;
		}
	}
	float foam = smoothstep(0.44, 0.78, 0.47 * warp.g + 0.67 * strand + mist * 0.39 + 0.19 * hem + 0.13 * spray);
	vec3 deep = mix(vec3(0.012, 0.118, 0.165), vec3(0.056, 0.51, 0.54), smoothstep(0.16, 0.68, warp.r));
	float tendrils = smoothstep(0.47, 0.81, streak + 0.12 * COLOR.b);
	vec3 chute = mix(deep, vec3(0.43, 0.89, 0.87), 0.82 * tendrils);
	chute = mix(chute, vec3(0.89, 0.99, 0.95), foam);
	chute *= COLOR.r * (0.37 + 0.63 * smoothstep(0.0, 0.31, UV.y + spray + runout)) * (0.61 + 0.67 * drops.g);
	float volume = 1.0 - smoothstep(0.02, 0.91, UV.y);
	float eddies = smoothstep(0.38, 0.84, 0.48 * warp.r + 0.45 * braid.g + 0.56 * drops.r + 0.22 * volume);
	vec3 channel = mix(vec3(0.023, 0.147, 0.184), vec3(0.36, 0.73, 0.72), eddies * (0.51 + 0.49 * volume));
	chute = mix(chute, channel * (0.72 + 0.57 * drops.g), runout);
	ALBEDO = chute;
	float light = smoothstep(0.38, 0.78, drops.g + 0.22 * warp.r);
	EMISSION = chute * vec3(0.38, 0.58, 0.66) * (0.68 + 0.57 * mist + 0.51 * light + 0.46 * spray);
	EMISSION += vec3(0.25, 0.36, 0.38) * (fan * smoothstep(0.68, 1.02, split) + spray * light);
	EMISSION += vec3(0.056, 0.108, 0.124) * smoothstep(102.0, 262.0, distance_m);
	ROUGHNESS = 0.22 + 0.32 * foam;
	SPECULAR = 0.32;
}
