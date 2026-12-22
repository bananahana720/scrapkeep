shader_type spatial;
render_mode cull_disabled, depth_draw_never;

#include "res://assets/shaders/chase_clearance.gdshaderinc"
global uniform float water_flow_scale;
uniform sampler2D cloud : repeat_enable, filter_linear_mipmap;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;

// Outfall vertex red distinguishes three nested jets, windborne mist and
// a runout draped over the bed. Jet UV.y is elapsed fraction of flight.
varying vec2 spray;
varying float crest;

void vertex() {
	float t = TIME * water_flow_scale;
	spray = vec2(0.0);
	crest = 0.0;
	if (COLOR.r > 0.7) {
		float layer = floor((1.0 - COLOR.r) * 8.0 + 0.5);
		float drop = UV.y * UV.y;
		float launch = UV.y * (4.0 * COLOR.b) - t * (1.0 + 0.017 * layer);
		spray = vec2(UV.x + COLOR.g + 0.38 * layer, launch);
		vec3 swell = textureLod(cloud, spray * vec2(0.29, 0.36), 2.0).rgb - 0.5;
		VERTEX += NORMAL * (0.07 + drop * (1.6 + layer)) * swell.r;
		VERTEX.xz += swell.gb * (0.05 + drop * (1.4 + layer));
	} else if (COLOR.r > 0.2) {
		// The outfall is translated without rotation or scale. Recover
		// each puff's centre, then orient its corners toward the camera.
		vec2 corner = UV - 0.5;
		float age = fract(COLOR.g + t * (0.26 + 0.21 * COLOR.a));
		float size = mix(2.0 + COLOR.b, 5.0 + COLOR.a, age);
		vec3 drift = vec3(1.7 + 3.4 * COLOR.b, 3.8 + 4.6 * COLOR.a, -2.8);
		vec3 offset = mat3(INV_VIEW_MATRIX) * vec3(corner * size, 0.0) + drift * age;
		VERTEX += offset - vec3(corner.x, 2.0 * corner.y, 0.0);
		spray = vec2(offset.y, age);
	} else {
		// UV in metres from impact. The front runs outwards, then trails
		// downstream along -Z. Keep the troughs above the baked floor.
		vec2 p = UV / COLOR.a;
		float distance_m = length(p);
		float amplitude = 1.0 - smoothstep(15.0, 40.0, distance_m);
		crest = 0.50 + 0.29 * sin(1.36 * distance_m - 5.4 * t + COLOR.g * TAU)
			+ 0.21 * sin(1.84 * p.y + 0.95 * p.x + 6.3 * t);
		VERTEX.y += COLOR.a * amplitude * (0.12 + 0.58 * crest);
	}
}

void fragment() {
	if (chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	float t = TIME * water_flow_scale;
	vec3 up = VIEW_MATRIX[1].xyz;
	vec3 foam = vec3(1.33, 1.35, 1.32);
	float opacity;
	if (COLOR.r > 0.7) {
		if (!FRONT_FACING) { discard; }
		float layer = floor((1.0 - COLOR.r) * 8.0 + 0.5);
		float drop = UV.y * UV.y;
		// Flight time stretches the fibres as the jet accelerates.
		vec3 tuft = texture(cloud, spray * vec2(0.54, 0.72)).rgb - 0.5;
		vec3 fibre = texture(cloud, spray * vec2(4.3, 0.51)).rgb - 0.5;
		vec3 fine = texture(cloud, spray * vec2(12.4, 1.5)).rgb - 0.5;
		float density = 0.5 + 0.75 * tuft.g + 0.52 * fibre.r + 0.29 * fine.b;
		float fringe = 1.0 - smoothstep(0.04, 0.42, abs(dot(NORMAL, VIEW)));
		float breakup = smoothstep(0.60, 1.0, drop);
		float loose = smoothstep(0.12, 0.89, density - 0.12 * layer - 0.18 * breakup);
		opacity = layer < 0.5 ? mix(1.0, loose, breakup) : loose;
		opacity *= (1.0 - fringe) * (1.0 - smoothstep(0.95, 1.0, UV.y));
		float lit = smoothstep(0.1, 0.95, COLOR.a);
		vec3 shade = mix(vec3(0.32, 0.45, 0.56), foam, lit);
		ALBEDO = shade * (0.95 + 0.38 * tuft.r + 0.46 * fibre.g + 0.31 * fine.r);
		NORMAL = normalize(NORMAL * 0.49 + up * 0.78 + 0.23 * fibre + 0.18 * tuft);
		BACKLIGHT = ALBEDO * (0.24 + 0.14 * layer);
		ROUGHNESS = 0.68;
	} else if (COLOR.r > 0.2) {
		vec2 centred = UV - 0.5;
		float radius2 = dot(centred, centred);
		if (radius2 > 0.21 || spray.x <= 0.0) { discard; }
		float depth = texture(scene_depth, SCREEN_UV).r;
		vec4 scene = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
		float gap = -scene.z / max(scene.w, 0.00001) + VERTEX.z;
		float fade = smoothstep(0.0, 1.6, min(gap, spray.x - 0.26));
		fade *= smoothstep(0.4, 2.6, -VERTEX.z) * (1.0 - smoothstep(0.26, 1.0, spray.y));
		vec3 puff = texture(cloud, UV * 0.38 + COLOR.a - spray.y * vec2(0.17, 0.24)).rgb;
		opacity = fade * (1.0 - smoothstep(0.0, 0.21, radius2)) * (0.09 + 0.72 * puff.g);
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
		float bank = min((radius - 1.52) * 5.4, channel - 3.9);
		opacity = (1.0 - smoothstep(0.0, 2.9, bank)) * (1.0 - smoothstep(0.83, 1.0, border));
		if (opacity < 0.004) { discard; }
		vec2 flow = UV + vec2(COLOR.g, 3.5 * t);
		vec3 streak = texture(cloud, flow * vec2(0.14, 0.043)).rgb;
		vec3 lace = texture(cloud, flow * vec2(0.46, 0.28)).rgb;
		vec3 bubbles = texture(cloud, flow * 1.45).rgb;
		float energy = 1.0 - smoothstep(0.68, 2.28, radius);
		float white = 0.52 * streak.g + 0.34 * lace.r + 0.24 * bubbles.g;
		white += 0.47 * energy + 0.36 * crest - 0.006 * max(0.0, run);
		float air = smoothstep(0.76, 1.01, white);
		vec3 chop = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
		if (dot(chop, up) < 0.0) { chop = -chop; }
		NORMAL = normalize(chop + 0.36 * (lace - 0.5) + 0.22 * (bubbles - 0.5));
		ALBEDO = mix(vec3(0.044, 0.143, 0.11), foam * (0.7 + 0.48 * bubbles.r), air);
		ROUGHNESS = mix(0.22, 0.74, air);
	}
	SPECULAR = 0.28;
	ALPHA = opacity;
}
