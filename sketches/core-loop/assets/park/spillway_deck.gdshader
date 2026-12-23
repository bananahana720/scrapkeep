shader_type spatial;
#include "res://assets/park/spillway_reflection.gdshaderinc"

// Steel launch deck: worn and scratched plate, rusting at its sides and joints, with the remains
// of an old coat. The mesh carries the painted chevrons and edge caps. Steep vertical sides project
// in their own wall plane so cheeks and ribs show dark worn iron without vertical streaks, keeping
// the same four texture reads on both top and side. A toe that stands in a pool is wet and
// silt-marked; the water itself is the pool's.
uniform sampler2D erosion : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 world;
instance uniform float half_m = 13.0;
instance uniform float wash_m = 0.0;
// A plate that marks its take-off: how far its lip lies from its middle. Its lip is painted worn
// cream, it carries no side strips and its arrows are dull. Zero or less: the plain ramp.
instance uniform float lip_m = -1.0;
varying vec3 local_p;
varying vec3 local_n;

void vertex() {
	local_p = VERTEX;
	local_n = NORMAL;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float band(float at, float half_width) {
	float aa = max(0.007, 0.75 * fwidth(at));
	return 1.0 - smoothstep(half_width - aa, half_width + aa, abs(at));
}

void fragment() {
	vec3 ln = normalize(local_n);
	// Every non-kicker dam_* user has abs(ny) >= 0.25, so only steep vertical ramp walls switch plane.
	bool is_side = abs(ln.y) < 0.25;
	bool side_x = abs(ln.x) > abs(ln.z);
	vec2 p = is_side ? (side_x ? vec2(local_p.z, local_p.y) : vec2(local_p.x, local_p.y)) : local_p.xz;
	float x = abs(local_p.x);
	vec3 cast = texture(erosion, p * 0.095 + 0.76).rgb;
	vec3 salt = texture(erosion, p * vec2(0.48, 0.21) + cast.r * 0.17).rgb;
	vec3 grain = texture(erosion, p * vec2(1.32, 0.76)).rgb;
	vec2 score_scale = is_side ? vec2(0.14, 1.8) : vec2(2.3, 0.085);
	float score = texture(erosion, p * score_scale + vec2(cast.r * 0.06, salt.g * 0.03)).g;
	vec2 pitch = vec2(4.46, 4.89);
	vec2 gap = (fract((p + vec2(2.23, 1.92)) / pitch) - 0.5) * pitch;
	float seam = max(band(gap.x, 0.034), band(gap.y, 0.028));
	float lip = max(band(gap.x + 0.061, 0.025), band(gap.y + 0.062, 0.024));
	float bolts = band(length(abs(gap) - vec2(0.21)), 0.069);
	float joint = 1.0 - smoothstep(0.05, 0.55, min(abs(gap.x), abs(gap.y)));
	float wear = smoothstep(0.33, 0.73, 0.41 * cast.r + 0.34 * salt.r + 0.25 * grain.g);
	float inset = min(3.34, half_m * 0.27);
	float rail = x - half_m + inset;
	float track = band(rail, min(0.84, 0.36 * inset));
	float runner = band(rail - min(0.96, 0.41 * inset), 0.092) + band(rail + min(0.93, 0.41 * inset), 0.092);
	float track_plate = band(fract((p.y + 0.4 * x) * 0.63) - 0.5, 0.16);
	float scuff = smoothstep(0.29, 0.53, 0.60 * salt.g + 0.4 * grain.b);
	vec3 steel;
	float rust;
	float scratch;
	float paint = 0.0;
	if (is_side) {
		// Vertical cheeks, ribs, and gussets: dark worn iron at the same texture scale as the top.
		float base_rust = 1.0 - smoothstep(0.0, 1.35, local_p.y);
		rust = smoothstep(0.50, 0.72, 0.55 * cast.r + 0.26 * salt.g + 0.19 * grain.r + 0.18 * base_rust + 0.08 * joint);
		scratch = smoothstep(0.68, 0.82, score) * smoothstep(0.35, 0.70, salt.r) * (1.0 - rust);
		vec3 iron = mix(vec3(0.085, 0.069, 0.056), vec3(0.230, 0.195, 0.160), wear);
		float col_lum = dot(COLOR.rgb, vec3(0.2126, 0.7152, 0.0722));
		float is_copper = smoothstep(0.06, 0.18, COLOR.r - COLOR.b) * smoothstep(0.08, 0.20, COLOR.r - COLOR.g);
		steel = mix(iron * (0.72 + 1.35 * col_lum), vec3(0.34, 0.20, 0.105), 0.72 * is_copper);
		steel = mix(steel, vec3(0.36, 0.32, 0.27), 0.65 * scratch);
		steel = mix(steel, mix(vec3(0.145, 0.056, 0.023), vec3(0.295, 0.128, 0.045), grain.g), rust);
		steel *= (1.0 - 0.62 * seam + 0.36 * lip - 0.55 * bolts);
		steel *= 0.94 + 0.58 * (grain.g - 0.43) + 0.48 * (salt.g - 0.47);
	} else {
		float arrow = smoothstep(0.20, 0.39, COLOR.r - COLOR.g) * smoothstep(0.38, 0.66, COLOR.r);
		float edge = smoothstep(0.49, 0.72, COLOR.g);
		// Water stands longest along the sides and in the joints, so rust starts there.
		float shoulder = smoothstep(0.70, 0.96, x / half_m);
		rust = smoothstep(0.52, 0.72, 0.55 * cast.r + 0.26 * salt.g + 0.19 * grain.r + 0.17 * shoulder + 0.08 * joint);
		steel = mix(vec3(0.100, 0.078, 0.060), vec3(0.270, 0.228, 0.184), wear);
		steel *= 0.68 + 0.94 * COLOR.r;
		// What is left of the old coat, flaked away where wheels and weather reached it.
		float coat = smoothstep(0.50, 0.60, 0.7 * cast.g + 0.3 * grain.r) * (1.0 - track);
		steel = mix(steel, vec3(0.240, 0.185, 0.112), 0.62 * coat);
		steel = mix(steel, vec3(0.048, 0.038, 0.030), track * 0.74);
		// Long scratches run the way things are dragged and driven up the plate.
		scratch = smoothstep(0.66, 0.80, score) * smoothstep(0.35, 0.70, salt.r) * (1.0 - rust);
		steel = mix(steel, vec3(0.40, 0.355, 0.30), 0.7 * scratch);
		steel = mix(steel, mix(vec3(0.150, 0.058, 0.024), vec3(0.310, 0.135, 0.048), grain.g), rust);
		steel *= (1.0 - 0.71 * seam + 0.45 * lip - 0.6 * bolts);
		paint = max(arrow, lip_m > 0.0 ? 0.0 : 0.65 * track * track_plate);
		steel = mix(steel, vec3(1.0, 0.43, 0.048), paint * (lip_m > 0.0 ? 0.30 + 0.45 * scuff : 0.51 + 0.49 * scuff));
		float take_off = lip_m > 0.0 ? smoothstep(lip_m - 1.35, lip_m - 1.15, p.y + 0.5 * (salt.g - 0.5)) : 0.0;
		steel = mix(steel, vec3(0.84, 0.69, 0.43), max(runner, max(edge, take_off)) * (0.62 + 0.38 * scuff));
		steel *= 0.94 + 0.62 * (grain.g - 0.43) + 0.52 * (salt.g - 0.47);
	}
	float skin = 0.015 * grain.b + 0.027 * salt.g + 0.021 * lip - 0.043 * seam;
	vec3 across = cross(dFdy(VERTEX), NORMAL);
	float area = dot(dFdx(VERTEX), across);
	vec3 tilt = (across * dFdx(skin) + cross(NORMAL, dFdx(VERTEX)) * dFdy(skin)) * sign(area) / max(abs(area), 0.0001);
	NORMAL = normalize(NORMAL - tilt * inversesqrt(1.0 + 4.0 * dot(tilt, tilt)));
	// Dull old steel: a brighter shine only mirrors the sky and reads as blue paint.
	METALLIC = 0.12 - 0.08 * rust - 0.04 * paint;
	ROUGHNESS = clamp(0.48 + 0.28 * salt.g + 0.29 * rust - 0.14 * scratch, 0.25, 0.88);
	// Where the toe stands in a pool: dark wet steel, and the silt left a hand above it.
	float wet = 0.0;
	if (water_bounds.z > 0.0) {
		float reach = reflected_reach(world);
		float height = world.y - water_plane.z;
		float wet_y = is_side ? local_p.z : p.y;
		float line = wet_y + water_plane.w
				- (wash_m + 2.4 * (cast.r - 0.5) + 0.7 * (salt.g - 0.5) + 0.7 * ((is_side ? 0.0 : track) + 0.52 * seam)) * reach;
		float low = reach * (1.0 - smoothstep(-0.55, 0.45, height));
		wet = (1.0 - smoothstep(-0.15, 0.25, line)) * low;
		float silt = (1.0 - smoothstep(0.08, 0.55, abs(line - 0.42))) * low * smoothstep(0.30, 0.66, grain.g);
		steel = mix(steel, vec3(0.245, 0.170, 0.095), 0.65 * silt);
		ROUGHNESS = mix(ROUGHNESS, 0.16 + 0.12 * salt.g, wet);
		METALLIC *= 1.0 - 0.7 * wet;
	}
	ALBEDO = steel * (1.0 - 0.52 * wet);
	// The plate lies in the shade of the cut: an even fill keeps it and its paint readable.
	EMISSION = steel * (0.30 + (lip_m > 0.0 ? 0.08 : 0.34) * paint) * (1.0 - 0.6 * wet);
}
