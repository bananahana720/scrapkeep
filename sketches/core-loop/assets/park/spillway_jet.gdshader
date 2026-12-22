shader_type spatial;
render_mode cull_disabled, depth_draw_never;

#include "res://assets/shaders/chase_clearance.gdshaderinc"
#include "res://assets/shaders/world_water.gdshaderinc"
global uniform float water_flow_scale;
uniform sampler2D cloud : repeat_enable, filter_linear_mipmap;

// The outfall mesh packs the jet, impact, suspended mist and flooded bed
// in descending order of vertex red. Green decorrelates adjacent outlets.
void vertex() {
	float t = TIME * water_flow_scale;
	if (COLOR.r > 0.8) {
		float drop = UV.y * UV.y;
		float launch = UV.y * (4.0 * COLOR.b) - t;
		vec2 sample_at = vec2(UV.x * 0.23 + COLOR.g, launch * 0.39);
		vec3 swell = textureLod(cloud, sample_at, 2.0).rgb - 0.5;
		VERTEX += NORMAL * (0.11 + 2.7 * drop) * swell.r;
		VERTEX.xz += swell.gb * (0.09 + 2.8 * drop);
	} else if (COLOR.r > 0.5) {
		vec2 spread = textureLod(cloud, vec2(UV.x * 2.0, UV.y * 0.35 - t * 0.66), 2.0).rg;
		VERTEX.y -= sin(UV.y * PI) * (2.65 - 2.24 * spread.r);
		VERTEX.xz += NORMAL.xz * 2.3 * (spread.g - 0.48) * UV.y;
	} else if (COLOR.r > 0.2) {
		VERTEX.x += UV.y * 1.9 * sin(t * 0.72 + TAU * COLOR.a);
	} else {
		float lip = length(UV / vec2(10.0 * COLOR.b, 3.1));
		float boil = smoothstep(0.0, 1.0, lip) * (1.0 - smoothstep(1.0, 2.1, lip));
		VERTEX.y += boil * (0.30 + 0.22 * sin(4.0 * lip - t * 7.0 + UV.x));
	}
}

void fragment() {
	if (chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	float t = TIME * water_flow_scale;
	vec3 up = VIEW_MATRIX[1].xyz;
	vec3 foam = vec3(1.32, 1.31, 1.24);
	vec3 water = vec3(0.042, 0.147, 0.112);
	vec3 n = NORMAL;
	float air;
	float opacity;
	float transmit;
	if (COLOR.r > 0.8) {
		// Row spacing grows with flight time. A parcel at distance h below
		// the lip has been in flight for sqrt(2h/g) seconds.
		float drop = UV.y * UV.y;
		float launch = UV.y * (4.0 * COLOR.b) - t;
		vec2 parcel = vec2(UV.x * 0.26 + COLOR.g, launch * 0.41);
		vec3 billow = texture(cloud, parcel).rgb - 0.5;
		vec2 folded = parcel + billow.rg * (0.021 + 0.10 * drop);
		vec3 froth = texture(cloud, folded * vec2(3.7, 2.95) + COLOR.a * 0.074).rgb - 0.5;
		vec3 spray = texture(cloud, folded * vec2(11.7, 7.62) + froth.rg * 0.048).rgb - 0.5;
		float density = 0.50 + 0.74 * billow.g + 0.49 * froth.r + 0.34 * spray.r;
		float side = smoothstep(0.38, 1.0, abs(UV.x));
		float tear = smoothstep(0.09, 0.86, drop);
		float threshold = mix(-0.14 + 0.26 * side, 0.45 + 0.25 * side, tear);
		float body = smoothstep(threshold - 0.10, threshold + 0.10, density);
		float bubbles = smoothstep(0.072, 0.48, drop + 0.39 * billow.r + 0.13 * froth.g);
		air = mix(0.08, 1.0, bubbles) * smoothstep(0.005, 0.10, drop);
		opacity = body * mix(0.54, 0.99, air);
		opacity *= FRONT_FACING ? 1.0 : 0.28;
		opacity *= 1.0 - smoothstep(0.96, 1.01, UV.y + 0.043 * froth.g);
		vec3 scatter = normalize(up * 0.92 + vec3(billow.br + 0.93 * froth.rg, 0.02));
		n = normalize(mix(n, scatter, 0.57 * air) + vec3(spray.gb * 0.21, 0.0));
		foam *= (0.84 + 0.25 * COLOR.a) * (1.0 + 0.43 * billow.b + 0.64 * froth.g + 0.40 * spray.g);
		transmit = 0.4 + 0.44 * side + 0.31 * (1.0 - body);
	} else if (COLOR.r > 0.5) {
		vec2 p = vec2(UV.x * 2.0, UV.y * 0.35 - t * 0.66);
		vec3 swell = texture(cloud, p).rgb;
		vec3 drops = texture(cloud, p * 4.0 + swell.rg * 0.13).rgb;
		vec3 spray = texture(cloud, p * 11.1 + 0.1 * drops.rb).rgb;
		float density = swell.r * 0.41 + drops.g * 0.44 + spray.b * 0.32 - 1.15 * UV.y;
		opacity = smoothstep(0.12, 0.44, density) * (1.0 - smoothstep(0.04, 0.62, UV.y));
		opacity *= smoothstep(0.0, 0.22, UV.y + 0.11 * (drops.r - 0.5));
		n = normalize(0.33 * n + up + (drops - 0.5) * 1.4);
		air = 0.92;
		foam *= 0.85 + drops.r * 0.60;
		transmit = 0.7;
	} else if (COLOR.r > 0.2) {
		vec2 drift = UV * 0.55 + COLOR.a - t * vec2(0.052, 0.081);
		vec3 puff = texture(cloud, drift).rgb - 0.5;
		vec3 haze = texture(cloud, drift * 2.7 + 0.15 * puff.rg).rgb - 0.5;
		float r = length((UV - vec2(0.50, 0.28)) * vec2(2.0, 1.68));
		float shape = 1.0 - smoothstep(0.11, 0.99, r + 0.57 * puff.r + 0.31 * haze.g);
		float fade = smoothstep(1.8, 8.0, length(VERTEX));
		fade *= smoothstep(0.0, 0.12, min(UV.x, 1.0 - UV.x));
		fade *= 1.0 - smoothstep(0.75, 0.97, UV.y);
		opacity = shape * (0.25 + puff.g * 0.39 + haze.b * 0.22) * fade * smoothstep(0.03, 0.16, UV.y);
		n = normalize(up + puff * 0.54);
		air = 1.0;
		transmit = 0.60;
	} else {
		// UV is measured from the point of impact in metres on the bed.
		float span = COLOR.a;
		vec2 q = UV / vec2(COLOR.b * 10.0 + 2.7 * span, 5.2 * span);
		float radial = length(q);
		vec3 shore = texture(cloud, UV * 0.054 + COLOR.g).rgb - 0.5;
		float run = -UV.y / span;
		float channel = abs(UV.x / span - 2.5 * sin(run * 0.32 + COLOR.g) - 2.0 * shore.x);
		float stream = channel - 3.12 + run * 0.102 + max(0.0, -run);
		float bank = min((radial - 1.35) * 5.4, stream) + 1.64 * shore.g;
		float wet = 1.0 - smoothstep(0.0, 4.2, bank);
		wet *= 1.0 - smoothstep(21.0, 31.0, run + 4.0 * shore.b);
		// Fade before the end of the drape, even on the short feeder outlets.
		vec2 extent = span > 0.9 ? vec2(18.0, 12.0) : vec2(8.0, 6.0);
		wet *= 1.0 - smoothstep(0.82, 1.0, max(abs(UV.x) / extent.x, UV.y / extent.y));
		if (wet < 0.005) { discard; }
		float surface = 1.0 - smoothstep(-0.32, 0.47, bank);
		vec3 current = water_current(cloud, vec2(run, UV.x - shore.x), 3.6 * t);
		vec3 churn = texture(cloud, UV * 0.12 + 0.14 * current.xy - 0.16 * t).rgb;
		float energy = 1.0 - smoothstep(0.44, 1.68, radial + churn.r * 0.37);
		vec3 bubbles = texture(cloud, UV * 0.51 + 0.2 * churn.rg - 0.35 * t).rgb;
		air = smoothstep(0.56, 0.85, energy * 0.52 + current.z + 0.46 * (churn.g - 0.5) + 0.44 * (bubbles.r - 0.5));
		foam *= 0.88 + 0.32 * bubbles.g;
		air *= surface;
		opacity = wet * mix(0.47, 0.92, surface);
		water = mix(vec3(0.017, 0.008, 0.004), water, surface);
		n = mat3(VIEW_MATRIX) * normalize(vec3(current.x, 1.0, current.y) + (churn - 0.5) * energy);
		transmit = 0.0;
	}
	ALBEDO = mix(water, foam, air);
	NORMAL = n;
	BACKLIGHT = ALBEDO * transmit;
	ROUGHNESS = mix(0.16, 0.68, air);
	SPECULAR = 0.3;
	ALPHA = clamp(opacity, 0.0, 1.0);
}
