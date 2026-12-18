shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

#include "res://assets/shaders/impact_cut.gdshaderinc"
#include "res://assets/shaders/horde_effects.gdshaderinc"

instance uniform float phase = 0.0;
instance uniform float power = 1.0;
instance uniform bool dust = false;
instance uniform vec4 skid = vec4(0.0);
instance uniform float opacity = 1.0;
instance uniform float heat = 1.0;
varying flat float age;
varying flat float seed;
varying flat float family;
varying flat float fade;
varying vec3 particle_view;

void vertex() {
	float i = UV2.x;
	seed = UV2.y;
	float angle = i * 2.39996 + 0.17 * seed;
	if (form == FRACTURE && i >= 6.0 && i < 19.0) {
		angle = mod(i, 4.0) * 1.570796 + 0.55 + 0.15 * seed;
	}
	vec2 ray = vec2(cos(angle), sin(angle));
	vec2 across = vec2(-ray.y, ray.x);
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 centre = origin;
	vec2 card = VERTEX.xy;
	family = i < (dust ? 9.0 : 6.0) ? 0.0 : (i < 19.0 && !dust ? 1.0 : 2.0);
	age = clamp(phase / mix(family == 1.0 ? 0.44 : 0.75, family == 1.0 ? 0.72 : 1.0, seed), 0.0, 1.0);
	float spread = age * (2.0 - age);
	float end = 1.0 - smoothstep(0.52, 1.0, age);
	if (!dust && i < 0.5) {
		// The first card sits behind the departing metal: hold a crisp dark soot core
		// framed by a razor bright rim and bold dark ink stroke to silhouette flying chunks.
		family = 4.0;
		age = clamp(phase / 0.64, 0.0, 1.0);
		float open = age * (2.0 - age);
		float diameter = (2.45 + open * 3.55) * pow(power, 0.55);
		centre -= INV_VIEW_MATRIX[2].xyz * 0.85;
		centre += (right * card.x + up * card.y * 0.92) * diameter;
		card = vec2(0.0);
		end = 1.0 - smoothstep(0.58, 1.0, age);
	} else if (!dust && i < 1.5) {
		// Tight, fast-clearing luminous rim glow behind the burst (zero ground-plane clipping).
		family = 6.0;
		age = clamp(phase / 0.34, 0.0, 1.0);
		float open = age * (2.0 - age);
		float radius = (3.4 + open * 3.0) * pow(power, 0.55);
		centre -= INV_VIEW_MATRIX[2].xyz * 1.45;
		centre += (right * card.x + up * card.y) * radius;
		card = vec2(0.0);
		end = 1.0 - smoothstep(0.18, 1.0, age);
	} else if (!dust && i < 2.5) {
		// Retire spare slot cleanly so no secondary haze card muddies the burst.
		family = 6.0;
		age = 1.0;
		end = 0.0;
		card = vec2(0.0);
	} else if (dust && i < 0.5) {
		family = 3.0;
		vec2 along = length(skid.xy) > 0.01 ? normalize(skid.xy) : vec2(1.0, 0.0);
		vec2 lateral = vec2(-along.y, along.x);
		vec2 scuff = along * card.x * 3.4 + lateral * card.y * 2.35 + skid.xy * spread * 0.7;
		scuff *= (0.65 + 0.35 * spread) * power;
		centre += vec3(scuff.x, 0.04 + dot(scuff, skid.zw), scuff.y);
		card = vec2(0.0);
	} else if (dust) {
		float radius = 0.20 + spread * (0.80 + seed * 0.82);
		float rise = family == 0.0 ? 0.17 + spread * (0.19 + seed * 0.31) : 0.09 + 2.6 * age * (1.0 - age) * seed;
		vec2 drift = ray * radius + skid.xy * spread * (0.7 + seed);
		centre += vec3(drift.x, rise + dot(drift, skid.zw), drift.y) * power;
	} else if (form == SLAM && family != 0.0) {
		centre += vec3(ray.x, 0.0, ray.y) * (0.28 + spread * (1.96 + seed)) * power;
		centre.y += age * (1.0 - age) * (1.17 + 0.61 * seed) * power;
		if (family == 1.0) {
			// Concussive fragments tumble along the floor instead of facing the lens.
			float roll = (seed - 0.5) * 1.9 + 3.6 * age;
			vec3 tangent = vec3(-ray.y, 0.0, ray.x);
			vec3 tilt = vec3(ray.x * cos(roll), sin(roll), ray.y * cos(roll));
			centre += (tangent * card.x * (0.47 + seed * 0.28) + tilt * card.y * (1.17 - 0.58 * age)) * power * end;
			card = vec2(0.0);
		}
	} else {
		float radius = family == 0.0 ? 0.23 + spread * 1.05 : 0.45 + spread * (1.55 + seed * 1.25);
		centre += (right * ray.x + up * ray.y) * radius * power;
		centre += INV_VIEW_MATRIX[2].xyz * (seed - 0.4) * power;
		if (form == SLAG) { centre.y += spread * (family == 0.0 ? 1.33 : 0.65) * power; }
	}
	if (family == 0.0) {
		card *= vec2(1.0, dust ? 0.67 : 1.0) * (0.52 + 0.32 * seed + spread * 0.65);
	} else if (family == 1.0) {
		float width = form == SPARK ? 1.18 : (form == ICE ? 0.84 : (form == 0 ? 0.38 : 0.58));
		card = across * card.x * (width + 0.21 * seed) + ray * card.y * (1.78 - 0.96 * age);
	} else {
		// Multi-scale crisp dark-outlined metallic splinters and bolt shards.
		float turn = angle + age * (7.0 + 7.5 * seed);
		vec2 axis = vec2(cos(turn), sin(turn));
		float scale_k = seed > 0.68 ? (0.28 + 0.14 * fract(seed * 5.3)) : (0.12 + 0.18 * seed);
		float aspect = seed > 0.5 ? 0.48 : 0.74;
		card = (axis * card.x + vec2(-axis.y, axis.x) * card.y * aspect) * scale_k;
	}
	centre += (right * card.x + up * card.y) * power * end;
	fade = end * opacity * smoothstep(2.5, 5.25, distance(CAMERA_POSITION_WORLD, origin));
	horde_ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	particle_view = (VIEW_MATRIX * vec4(centre, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(particle_view, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec3 ink = vec3(0.055, 0.014, 0.052);
	vec3 hot = mix(vec3(2.75, 0.35, 1.85), vec3(5.4, 4.2, 5.2), heat);
	vec3 color;
	float alpha = fade;
	if (family > 5.5) {
		// Zero-edge circular radial flash behind the kill burst (magenta-white fatal pop
		// separates kills instantly from cyan glancing hits, blue bots, and orange lanes).
		float r = length(p);
		if (r > 0.92) { discard; }
		float a = atan(p.y, p.x + 0.00001);
		float rays = 0.66 + 0.34 * pow(abs(cos(a * 8.0 + age * 1.6)), 2.2);
		float edge_zero = smoothstep(0.90, 0.36, r);
		float glow = pow(1.0 - r, 2.15) * rays * edge_zero;
		vec3 tint_c = form == 0 ? vec3(2.85, 0.24, 1.95) : accent.rgb * 3.2;
		color = mix(tint_c, hot * 1.45, pow(1.0 - r, 2.7));
		alpha *= glow * 0.64 * rim_coverage(particle_view, horde_ball_view, max(horde_sight_ball.w, 1.15));
	} else if (family > 4.5) {
		discard;
	} else if (family > 3.5) {
		// Expanding magenta-white inked kill shockwave ring + serrated force-crown.
		float radius = length(p);
		if (radius > 1.0) { discard; }
		float a = atan(p.y, p.x + 0.00001);
		float tooth = abs(fract(a * 2.22817 + 0.12) - 0.5) * 2.0;
		float seam = 0.80 + 0.14 * tooth * tooth + 0.045 * sin(a * 6.0);
		float d = radius / seam;
		float hole = mix(0.18, 0.92, smoothstep(0.08, 1.0, age));
		if (d > 1.0 || d < hole) { discard; }
		float k = (d - hole) / (1.0 - hole);
		vec3 soot = vec3(0.075, 0.014, 0.068);
		vec3 rim_c = form == 0 ? vec3(2.80, 0.22, 1.85) : accent.rgb * 1.92;
		// Thin glowing shockwave shell opening briskly from a luminous white-cyan core.
		color = mix(soot, rim_c, smoothstep(0.08, 0.24, k));
		color = mix(color, hot * 1.25, smoothstep(0.38, 0.62, k));
		color = mix(color, rim_c, smoothstep(0.76, 0.84, k));
		color = mix(color, ink, smoothstep(0.88, 0.96, k));
		alpha *= mix(0.92, 0.72, age);
	} else if (family > 2.5) {
		float d = length(p);
		color = ink;
		alpha *= (1.0 - smoothstep(0.25, 0.99, d)) * 0.48;
	} else if (family < 0.5) {
		// Three overlapping sunlit plumes with a soft shadow rim (no heavy sticker outline).
		float d = min(length(p + vec2(0.42, 0.13)) - 0.51, length(p - vec2(0.41, -0.04)) - 0.55);
		d = min(d, length(p - vec2(0.05, 0.22)) - 0.64);
		if (d > 0.06) { discard; }
		vec3 shade = dust ? vec3(0.32, 0.19, 0.12) : vec3(0.11, 0.072, 0.088);
		vec3 light = dust ? vec3(0.84, 0.62, 0.39) : vec3(0.46, 0.35, 0.30);
		if (dust && form == ICE) {
			shade = vec3(0.096, 0.24, 0.34);
			light = vec3(0.52, 0.84, 0.88);
		}
		color = mix(shade, light, smoothstep(-0.22, 0.22, p.y + 0.31 * p.x));
		color = mix(color, ink, smoothstep(-0.18, 0.02, d) * 0.14);
		if (!dust) {
			vec3 glow = form == 0 ? hot : mix(accent.rgb * 1.6, hot, form == SLAG ? 0.70 : 0.16);
			color = mix(color, glow, (1.0 - smoothstep(0.0, form == SLAG ? 0.80 : 0.47, age)) * 0.82);
		}
		alpha *= smoothstep(0.06, -0.22, d) * (dust ? 0.72 : 0.66) * (1.0 - age * 0.78);
	} else if (family < 1.5 && form != 0) {
		vec4 cut = cut_fragment(p, age, seed, heat);
		color = cut.rgb;
		alpha *= cut.a;
	} else if (family < 1.5) {
		float width = min(1.0 - p.y, (p.y + 1.0) * 2.7);
		float edge = abs(p.x) / max(width, 0.001);
		if (edge > 0.68) { discard; }
		color = mix(hot, vec3(2.65, 0.22, 1.80), smoothstep(0.13, 0.36, edge));
		color = mix(color, ink, smoothstep(0.44, 0.60, edge));
	} else {
		// Crisp inked multi-scale metal splinters with hot magenta-white fatal tips.
		float d = max(max(abs(p.x), abs(p.y)), abs(p.x + p.y) * 0.71);
		if (d > 0.98) { discard; }
		color = mix(vec3(0.24, 0.26, 0.40), ink, step(0.14, p.y));
		vec3 tip = dust ? vec3(0.68, 0.42, 0.22) : mix(vec3(2.8, 0.30, 1.90), hot, 0.55);
		if (form != 0) {
			tip = mix(tip, accent.rgb * 1.36, 1.0 - age);
		}
		color = mix(color, tip, step(0.38, p.y));
		color = mix(color, ink, step(0.76, d));
	}
	ALBEDO = color;
	ALPHA = alpha * horde_coverage(particle_view, horde_ball_view);
}
