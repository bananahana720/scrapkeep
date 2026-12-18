shader_type spatial;
#include "res://assets/park/spillway_reflection.gdshaderinc"

// Steel launch deck. The original mesh carries the painted chevrons and edge caps.
uniform sampler2D erosion : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D whitewater : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D waves : hint_normal, repeat_enable, filter_linear_mipmap;
varying vec3 world;
instance uniform float half_m = 13.0;
instance uniform float wash_m = 0.0;
varying vec2 deck_m;
varying vec3 face;

void vertex() {
	deck_m = VERTEX.xz;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = MODEL_NORMAL_MATRIX * NORMAL;
}

float band(float at, float half_width) {
	float aa = max(0.007, 0.75 * fwidth(at));
	return 1.0 - smoothstep(half_width - aa, half_width + aa, abs(at));
}

void fragment() {
	vec2 p = deck_m;
	float x = abs(p.x);
	vec3 n = normalize(face);
	vec3 cast = texture(erosion, p * 0.095 + 0.76).rgb;
	vec3 salt = texture(erosion, p * vec2(0.48, 0.21) + cast.r * 0.17).rgb;
	vec3 grain = texture(erosion, p * vec2(1.32, 0.76)).rgb;
	float key = smoothstep(-0.27, 0.86, dot(n, vec3(-0.42, 0.77, -0.47)));
	float arrow = smoothstep(0.20, 0.39, COLOR.r - COLOR.g) * smoothstep(0.38, 0.66, COLOR.r);
	float edge = smoothstep(0.49, 0.72, COLOR.g);
	float inset = min(3.34, half_m * 0.27);
	float rail = x - half_m + inset;
	float track = band(rail, min(0.84, 0.36 * inset));
	float runner = band(rail - min(0.96, 0.41 * inset), 0.092) + band(rail + min(0.93, 0.41 * inset), 0.092);
	float wear = smoothstep(0.33, 0.73, 0.41 * cast.r + 0.34 * salt.r + 0.25 * grain.g);
	float rust = smoothstep(0.49, 0.75, 0.55 * cast.r + 0.26 * salt.g + 0.19 * grain.r + 0.09 * track);
	vec3 steel = mix(vec3(0.048, 0.118, 0.139), vec3(0.245, 0.341, 0.36), wear);
	steel *= 0.68 + 0.94 * COLOR.r;
	steel = mix(steel, vec3(0.032, 0.044, 0.052), track * 0.74);
	steel = mix(steel, vec3(0.43, 0.187, 0.079), rust);
	vec2 pitch = vec2(4.46, 4.89);
	vec2 gap = (fract((p + vec2(2.23, 1.92)) / pitch) - 0.5) * pitch;
	float seam = max(band(gap.x, 0.034), band(gap.y, 0.028));
	float lip = max(band(gap.x + 0.061, 0.025), band(gap.y + 0.062, 0.024));
	float bolts = band(length(abs(gap) - vec2(0.21)), 0.069);
	steel *= (1.0 - 0.71 * seam + 0.45 * lip - 0.6 * bolts);
	float track_plate = band(fract((p.y + 0.4 * x) * 0.63) - 0.5, 0.16);
	float paint = max(arrow, 0.65 * track * track_plate);
	float scuff = smoothstep(0.29, 0.53, 0.60 * salt.g + 0.4 * grain.b);
	steel = mix(steel, vec3(1.0, 0.43, 0.048), paint * (0.51 + 0.49 * scuff));
	steel = mix(steel, vec3(0.84, 0.69, 0.43), max(runner, edge) * (0.62 + 0.38 * scuff));
	steel *= 0.94 + 0.62 * (grain.g - 0.43) + 0.52 * (salt.g - 0.47);
	// Salt catches in the seams. The far end keeps a polished wheel line.
	float shoulder = smoothstep(0.70, 0.91, x / half_m);
	float crust = smoothstep(0.46, 0.72, salt.g + 0.16 * (grain.b - 0.50));
	steel = mix(steel, vec3(0.35, 0.656, 0.586), 0.31 * shoulder * crust * (1.0 - paint));
	float skin = 0.015 * grain.b + 0.027 * salt.g + 0.021 * lip - 0.043 * seam;
	vec3 across = cross(dFdy(VERTEX), NORMAL);
	float area = dot(dFdx(VERTEX), across);
	vec3 tilt = (across * dFdx(skin) + cross(NORMAL, dFdx(VERTEX)) * dFdy(skin)) * sign(area) / max(abs(area), 0.0001);
	NORMAL = normalize(NORMAL - tilt * inversesqrt(1.0 + 4.0 * dot(tilt, tilt)));
	ALBEDO = steel;
	METALLIC = 0.38 - 0.25 * rust - 0.11 * paint;
	ROUGHNESS = clamp(0.29 + 0.28 * salt.g + 0.29 * rust - 0.09 * key, 0.25, 0.88);
	EMISSION = steel * (vec3(0.16, 0.23, 0.27) + key * vec3(0.12, 0.085, 0.042))
			+ paint * steel * 0.22 + vec3(0.008, 0.019, 0.024) * (1.0 - key);
	// A rolling tongue of water climbs the low end of a deck. Its wet stain
	// extends past the moving foam and lingers in the sunken fastener channels.
	if (water_bounds.z > 0.0) {
		float t = TIME * water_flow_scale;
		vec2 q = world.xz;
		float reach = reflected_reach(world);
		float from_toe = p.y + water_plane.w;
		float height = world.y - water_plane.z;
		vec2 stream = vec2(q.x - 2.4 * sin(0.144 * q.y), q.y);
		vec2 warp = texture(erosion, q * 0.05).rg * vec2(0.25, 0.095);
		vec2 flow = stream * vec2(0.076, 0.055) + warp - t * vec2(0.012, 0.19);
		vec2 a = texture(waves, flow).xy * 2.0 - 1.0;
		vec2 back = q.yx * vec2(0.132, 0.195) + a * 0.077 - t * vec2(0.24, 0.031);
		vec2 b = texture(waves, back).yx * 2.0 - 1.0;
		vec2 ripple = a * 0.93 + b * 0.53;
		vec3 curl = texture(whitewater, flow + b * 0.055).rgb;
		float tide = 0.94 * sin(0.46 * q.x + 2.76 * t + 2.8 * warp.r)
				+ 0.67 * sin(q.x * 0.72 - t * 1.9) + 2.4 * (cast.r - 0.5) + 1.8 * ripple.y;
		float line = from_toe - (wash_m + tide + 1.08 * (track + 0.52 * seam)) * reach;
		float flood = (1.0 - smoothstep(-1.35, 0.85, line)) * reach * (1.0 - smoothstep(-0.85, 0.55, height));
		float foam = (1.0 - smoothstep(0.02, 1.05, abs(line))) * reach * smoothstep(0.20, 0.68, curl.r + 0.42 * salt.g + ripple.x);
		// Deeper glistening wet-steel rim just above the waterline for grounded water contact.
		float wet = (1.0 - smoothstep(-1.65, 0.95, height + 0.47 * (cast.r - 0.48) - 0.16 * track)) * reach;
		float damp_lip = smoothstep(0.0, 2.2, line) * (1.0 - smoothstep(1.2, 5.2, line)) * wet;
		float glint = ripple_light(world, ripple, t);
		float skim = wet * (0.20 + 0.80 * (1.0 - smoothstep(1.0, 10.5, from_toe - tide)));
		vec3 water = vec3(0.024, 0.25, 0.28) + curl * vec3(0.24, 0.48, 0.46);
		vec3 sheen = mix(ALBEDO, ALBEDO * vec3(0.22, 0.44, 0.56), wet * (0.72 + 0.28 * damp_lip));
		ALBEDO = mix(mix(sheen, water, flood * 0.88), vec3(0.80, 0.96, 0.95), clamp(foam * 1.18, 0.0, 1.0));
		float grazing = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.8);
		EMISSION = EMISSION * (1.0 - 0.78 * wet) + vec3(0.14, 0.44, 0.48) * (skim * (0.10 + 0.95 * glint) + grazing * wet * 1.15);
		EMISSION += vec3(0.40, 0.64, 0.62) * foam;
		// Upturned steel catches warm skylight beyond the reach of the wash.
		float sun = smoothstep(0.12, 0.8, n.y) * smoothstep(0.0, 7.0, line) * (1.0 - wet);
		EMISSION += steel * vec3(0.32, 0.24, 0.14) * sun * (0.66 + 0.5 * key + 0.4 * lip);
		METALLIC *= 1.0 - 0.94 * wet;
		ROUGHNESS = mix(ROUGHNESS, 0.08 + 0.10 * salt.g + 0.18 * foam, wet);
		NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * vec3(ripple.x, 0.0, ripple.y) * (0.14 * skim + 0.73 * flood));
	}
}
