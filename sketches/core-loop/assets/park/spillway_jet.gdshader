shader_type spatial;
render_mode cull_back, depth_draw_never, shadows_disabled, specular_disabled, vertex_lighting;

#include "res://assets/shaders/chase_clearance.gdshaderinc"
global uniform float water_flow_scale;
uniform sampler2D cloud : repeat_enable, filter_linear_mipmap;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;

// Outfall vertex red distinguishes three nested jets, windborne mist and
// a runout draped over the bed. Jet UV.y is elapsed fraction of flight.
varying vec2 spray;
varying float crest;
varying float lee;

void vertex() {
	float t = TIME * water_flow_scale;
	spray = vec2(0.0);
	crest = 0.0;
	lee = 0.0;
	if (COLOR.r > 0.7) {
		float layer = floor((1.0 - COLOR.r) * 8.0 + 0.5);
		float drop = UV.y * UV.y;
		float flight = UV.y * (4.0 * COLOR.b);
		float launch = flight - t * (1.0 + 0.017 * layer);
		spray = vec2(UV.x + COLOR.g + 0.38 * layer, flight * flight);
		vec3 swell = textureLod(cloud, vec2(spray.x, launch) * vec2(0.29, 0.36), 2.0).rgb - 0.5;
		VERTEX += NORMAL * (0.07 + drop * (1.6 + layer)) * swell.r;
		VERTEX.xz += swell.gb * (0.05 + drop * (1.4 + layer));
	} else if (COLOR.r > 0.2) {
		// The outfall is translated without rotation or scale. Recover
		// each puff's centre, then orient its corners toward the camera.
		vec2 corner = UV - 0.5;
		float age = fract(COLOR.g + t * (0.26 + 0.21 * COLOR.a));
		vec2 size = mix(vec2(6.3, 3.6), vec2(13.0, 6.5), age) + COLOR.b;
		vec3 drift = vec3(2.1 + 3.4 * COLOR.b, 2.8 + 4.8 * COLOR.a, -3.7);
		vec3 offset = mat3(INV_VIEW_MATRIX) * vec3(corner * size, 0.0) + drift * age;
		VERTEX += offset - vec3(corner.x, 2.0 * corner.y, 0.0);
		NORMAL = vec3(0.0, 1.0, 0.0);
		spray = vec2(offset.y, age);
	} else {
		// The close rows are 22.5 cm apart. Keep three samples on each
		// short crest, then let the longer swell take over in the tail.
		vec2 p = UV / COLOR.a;
		spray.y = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
		float distance_m = length(p);
		float amplitude = 1.0 - smoothstep(7.0, 40.0, distance_m);
		float short_wave = 1.0 - smoothstep(3.0, 5.6, abs(p.y));
		float phase = 9.1 * p.y + 10.2 * t + 0.31 * p.x + COLOR.g * TAU;
		float swell = sin(1.14 * p.y + 0.85 * p.x + 4.3 * t);
		crest = 0.50 + 0.34 * short_wave * sin(phase) + 0.16 * swell;
		lee = -short_wave * cos(phase);
		VERTEX.y += COLOR.a * amplitude * (0.055 + 0.46 * crest);
	}
}

void fragment() {
	// Transparent water can fade continuously across the chase aperture.
	float coverage = chase_coverage(VERTEX, VIEW_MATRIX);
	if (coverage <= 0.0) { discard; }
	float t = TIME * water_flow_scale;
	vec3 up = VIEW_MATRIX[1].xyz;
	vec3 foam = vec3(1.33, 1.35, 1.32);
	float opacity;
	float glint = 0.0;
	if (COLOR.r > 0.7) {
		float layer = floor((1.0 - COLOR.r) * 8.0 + 0.5);
		float drop = UV.y * UV.y;
		// Squared flight time varies linearly with height. Recover time
		// here so the strands accelerate even between mesh rows.
		float launch = sqrt(spray.y) - t * (1.0 + 0.017 * layer);
		vec2 parcel = vec2(spray.x, launch);
		vec3 tuft = texture(cloud, parcel * vec2(0.54, 0.72)).rgb - 0.5;
		vec3 fibre = texture(cloud, parcel * vec2(4.3, 0.51)).rgb - 0.5;
		vec3 fine = texture(cloud, parcel * vec2(12.4, 1.5)).rgb - 0.5;
		float density = 0.5 + 0.75 * tuft.g + 0.52 * fibre.r + 0.29 * fine.b;
		float fringe = 1.0 - smoothstep(0.04, 0.42, abs(dot(NORMAL, VIEW)));
		// Two to three ropes leave each opening. They stay connected
		// above the knee of the fall and part in the last third.
		float rope = cos(8.7 * UV.x + COLOR.g * 3.0 + 0.53 * tuft.b + 0.4 * drop);
		density += 0.17 * rope;
		float breakup = smoothstep(0.56, 0.92, drop);
		float loose = smoothstep(0.10, 0.81, density - 0.12 * layer - 0.20 * breakup);
		opacity = layer < 0.5 ? mix(1.0, smoothstep(-0.20, 0.62, density - 0.31 * breakup), breakup) : loose;
		opacity *= (1.0 - fringe) * (1.0 - smoothstep(0.95, 1.0, UV.y));
		float lit = smoothstep(0.1, 0.95, COLOR.a);
		vec3 shade = mix(vec3(0.37, 0.44, 0.53), foam, lit);
		ALBEDO = shade * (0.92 + 0.16 * rope + 0.43 * tuft.r + 0.46 * fibre.g + 0.31 * fine.r);
		NORMAL = normalize(NORMAL * 0.49 + up * 0.78 + 0.23 * fibre + 0.18 * tuft);
		BACKLIGHT = ALBEDO * (0.12 + 0.07 * layer);
		ROUGHNESS = 0.68;
	} else if (COLOR.r > 0.2) {
		vec2 centred = UV - 0.5;
		float radius2 = dot(centred, centred);
		if (radius2 > 0.22 || spray.x <= 0.26 || -VERTEX.z < 1.6) { discard; }
		float depth = texture(scene_depth, SCREEN_UV).r;
		vec4 scene = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
		float gap = -scene.z / max(scene.w, 0.00001) + VERTEX.z;
		float fade = smoothstep(0.0, 1.6, min(gap, spray.x - 0.26));
		fade *= smoothstep(0.0, 0.13, spray.y);
		fade *= smoothstep(1.6, 4.6, -VERTEX.z) * (1.0 - smoothstep(0.26, 1.0, spray.y));
		vec3 puff = texture(cloud, UV * vec2(0.62, 0.44) + COLOR.a - spray.y * vec2(0.17, 0.24)).rgb;
		float veil = 1.0 - smoothstep(0.04, 0.22, radius2);
		float torn = smoothstep(-0.06, 0.06, 0.15 - radius2 + 0.21 * (puff.r - 0.5));
		opacity = fade * veil * torn * (0.08 + 0.10 * puff.g);
		ALBEDO = foam * (0.78 + 0.4 * puff.r);
		NORMAL = up;
		BACKLIGHT = ALBEDO * 0.5;
		ROUGHNESS = 0.9;
	} else {
		float span = COLOR.a;
		float run = -UV.y / span;
		vec2 extent = span > 0.9 ? vec2(18.0, 12.0) : vec2(8.0, 6.0);
		float border = max(abs(UV.x) / extent.x, UV.y / extent.y);
		border = max(border, -UV.y / (span > 0.9 ? 42.0 : 8.0));
		float radius = length(UV / vec2(10.0 * COLOR.b + 2.7 * span, 5.2 * span));
		float channel = abs(UV.x / span - 2.3 * sin(run * 0.29 + COLOR.g)) + 0.13 * run + max(0.0, -run);
		float bank = min((radius - 1.37) * 5.4, channel - 3.9);
		opacity = (1.0 - smoothstep(0.0, 2.9, bank)) * (1.0 - smoothstep(0.83, 1.0, border));
		if (span > 0.9) {
			opacity *= 1.0 - smoothstep(0.15, 1.42, spray.y);
		}
		if (opacity < 0.004) { discard; }
		vec2 flow = UV + vec2(COLOR.g, 3.5 * t);
		float energy = 1.0 - smoothstep(0.50, 1.58, radius);
		vec3 streak = texture(cloud, flow * vec2(0.34, 0.068)).rgb - 0.5;
		vec3 clumps = texture(cloud, flow * vec2(0.54, 0.43)).rgb - 0.5;
		vec3 bubbles = texture(cloud, flow * 2.3).rgb - 0.5;
		float froth = mix(streak.g, clumps.g, 0.36 + 0.47 * energy);
		froth += 0.42 * bubbles.r + 0.19 * (crest - 0.5) + 0.10 * lee;
		float edge = mix(0.15, -0.096, energy) + 0.004 * max(0.0, run);
		float feather = 0.026 + min(0.13, fwidth(froth) * 0.52);
		float air = smoothstep(edge - feather, edge + feather, froth) * smoothstep(0.60, 1.0, opacity);
		vec2 chop = 0.89 * clumps.rb + 0.4 * bubbles.gb + vec2(0.38 * streak.r, 0.33 * lee);
		NORMAL = mat3(VIEW_MATRIX) * normalize(vec3(chop.x, 1.0, chop.y));
		float sheen = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		vec3 pool = mix(vec3(0.023, 0.101, 0.076), vec3(0.12, 0.21, 0.27), sheen * sheen);
		ALBEDO = mix(pool, foam * (0.58 + 0.52 * crest + 0.45 * bubbles.r), air);
		ROUGHNESS = mix(0.23, 0.79, air);
		glint = (1.0 - air) * 0.26;
	}
	SPECULAR = glint;
	EMISSION = ALBEDO * vec3(0.19, 0.212, 0.238);
	ALBEDO *= 0.42;
	ALPHA = opacity * coverage;
}
