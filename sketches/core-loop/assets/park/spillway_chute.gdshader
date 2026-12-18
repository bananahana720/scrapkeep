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

void fragment() {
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
		// Fuller cascading water volume with subtle rock-notched edges and varied width
		// (avoiding thin sparse translucent ribbon cards at distance).
		float seed = COLOR.g * 17.3 + COLOR.b * 9.1;
		float flicker = sin(23.0 * UV.y + 11.0 * UV.x + 30.0 * COLOR.g - 4.2 * t);
		float scallop = 0.22 * flicker + 1.24 * (warp.r - 0.47) + 0.48 * (drops.g - 0.42);
		float ribbon_shift = 0.06 * sin(seed + UV.y * 2.0);
		float asymmetric_hem = abs(UV.x - (0.5 + ribbon_shift)) * 2.0 * (1.0 - spray);
		float width_var = 0.88 + 0.18 * sin(seed * 1.7 + UV.y * 1.2);
		split = 0.70 * (asymmetric_hem * asymmetric_hem) / max(width_var, 0.5) + 0.62 * (1.0 - strand) + (0.34 + 0.46 * UV.y) * scallop * asymmetric_hem;
		if (runout < 0.5) {
			// Gentle rock-notched top lip so sheets break organically without thinning the fall.
			float notch = 0.032 * (0.5 + 0.5 * sin(UV.x * 15.0 + seed)) + 0.025 * warp.r;
			if (UV.y < notch * (0.55 + 0.65 * asymmetric_hem)) {
				discard;
			}
			fan = smoothstep(0.06, 0.72, UV.y);
			float thread = sin(27.0 * UV.x + 7.0 * warp.g + 13.0 * COLOR.b + 2.0 * flicker);
			split += fan * (0.24 * thread + 0.30 * (0.59 - streak)) * (0.36 + asymmetric_hem);
			// Irregular misty break-up at the landing toe.
			float toe_billow = 0.5 + 0.5 * sin(UV.x * 17.0 + seed * 1.3 + t * 1.5) * 0.6 + (0.52 - warp.r);
			split += smoothstep(0.82, 1.0, UV.y) * (0.38 * toe_billow + 0.22 * asymmetric_hem);
		}
		if (split > 1.08) {
			discard;
		}
	}
	float foam = smoothstep(0.38, 0.74, 0.47 * warp.g + 0.67 * strand + mist * 0.50 + 0.22 * hem + 0.14 * spray);
	vec3 deep = mix(vec3(0.016, 0.14, 0.19), vec3(0.068, 0.55, 0.58), smoothstep(0.14, 0.66, warp.r));
	float tendrils = smoothstep(0.42, 0.78, streak + 0.14 * COLOR.b);
	vec3 chute = mix(deep, vec3(0.46, 0.91, 0.89), 0.84 * tendrils);
	chute = mix(chute, vec3(0.92, 0.99, 0.97), foam);
	chute *= COLOR.r * (0.42 + 0.58 * smoothstep(0.0, 0.28, UV.y + spray + runout)) * (0.64 + 0.68 * drops.g);
	float volume = 1.0 - smoothstep(0.02, 0.91, UV.y);
	float eddies = smoothstep(0.38, 0.84, 0.48 * warp.r + 0.45 * braid.g + 0.56 * drops.r + 0.22 * volume);
	vec3 channel = mix(vec3(0.023, 0.147, 0.184), vec3(0.38, 0.76, 0.74), eddies * (0.51 + 0.49 * volume));
	chute = mix(chute, channel * (0.74 + 0.57 * drops.g), runout);
	ALBEDO = chute;
	float light = smoothstep(0.36, 0.76, drops.g + 0.22 * warp.r);
	EMISSION = chute * vec3(0.38, 0.58, 0.66) * (0.70 + 0.58 * mist + 0.52 * light + 0.48 * spray);
	EMISSION += vec3(0.26, 0.38, 0.40) * (fan * smoothstep(0.68, 1.02, split) + spray * light);
	EMISSION += vec3(0.064, 0.118, 0.136) * smoothstep(120.0, 290.0, distance_m);
	ROUGHNESS = 0.22 + 0.32 * foam;
	SPECULAR = 0.34;
}
