shader_type spatial;
render_mode depth_draw_always;

#define WATER_REFLECTION
#include "res://assets/shaders/world_water.gdshaderinc"
#include "res://assets/shaders/water_marks.gdshaderinc"

// All three draped shells use the same local frame. Cut the shoreline into
// the drawing so the corner of a shell can never become a physical lip.
global uniform float water_flow_scale;
uniform sampler2D erosion : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D cloud : repeat_enable, filter_linear_mipmap;
uniform sampler2D waves : hint_normal, repeat_enable, filter_linear_mipmap;
uniform vec2 half_span;
uniform float bank_level_m = -0.75;
uniform bool under_span = true;
instance uniform vec4 wake_path = vec4(0.0); // bow xz, direction xz
instance uniform vec4 wake_force = vec4(0.0); // trail length, strength, outward drift
instance uniform vec4 splash_ring = vec4(0.0); // centre xz, radius, strength

varying vec2 reach;
varying vec3 world_point;

void vertex() {
	reach = VERTEX.xz / half_span;
	world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Cover exposed tips of the draped gravel, tapering to zero at the bank.
	VERTEX.y += 0.125 * smoothstep(0.0, 0.45, bank_level_m - world_point.y);
}

#include "res://assets/shaders/chase_clearance.gdshaderinc"

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	vec2 p = world_point.xz;
	float time = TIME * water_flow_scale;
	float depth = water_bank_depth(world_point, reach, half_span.x, bank_level_m);
	if (depth < -0.045) { discard; }

	// A swell passes even through sheltered water. Only the gusts raise
	// the fine cross-ripples, and they die out in the lee of the bank.
	vec3 shelf = texture(cloud, p * 0.006 - time * vec2(0.002, 0.0008)).rgb;
	float shelter = smoothstep(0.05, 1.8, depth);
	float wind = smoothstep(0.29, 0.73, shelf.b) * shelter;
	vec2 swell = texture(cloud, p * 0.027 - time * vec2(0.006, 0.019), 1.0).rg - 0.5;
	vec2 warp = shelf.rg - 0.5;
	vec2 a = texture(waves, p * vec2(0.10, 0.22) - time * vec2(0.013, 0.087), 0.85).xy * 2.0 - 1.0;
	vec2 b = texture(waves, p.yx * vec2(0.17, 0.33) + time * vec2(0.064, 0.027), 1.0).yx * 2.0 - 1.0;
	vec2 stream = vec2(p.y, p.x - 1.3 * sin(0.16 * p.y));
	vec3 current = water_current(cloud, stream, time * (under_span ? 1.45 : 0.48));
	vec2 ripple = swell * (0.014 + 0.043 * shelter) + (a * 0.22 + b * 0.11 + current.yx * 0.065) * wind;
	float crest = 0.0;
	float trough = 0.0;
	vec2 rel = p - wake_path.xy;
	float trail = -dot(rel, wake_path.zw);
	if (wake_force.y > 0.0 && trail > -0.99 && trail < wake_force.x + 0.1) {
		vec2 across = vec2(-wake_path.w, wake_path.z);
		float side = dot(rel, across);
		float run = max(0.0, trail);
		float width = 0.64 + 0.36 * run + wake_force.z;
		vec2 froth = texture(erosion, p * 0.34 + warp + 0.10 * ripple - time * vec2(0.13, 0.26)).rg;
		float tear = (froth.g - 0.44) + 0.78 * b.x + 0.54 * a.y;
		float arm = abs(side) - width + (0.83 + run * 0.18) * tear + 0.34 * sin(trail * 2.9 + side + 3.6 * time);
		float fade = smoothstep(-0.99, 0.20, trail) * (1.0 - smoothstep(wake_force.x * 0.12, wake_force.x + 0.1, trail));
		float waveside = wake_force.y * fade;
		float front = 1.0 - smoothstep(0.02, 0.56 + 0.038 * run, abs(arm));
		float wash = 1.0 - smoothstep(-0.33, 0.43, arm);
		float bubbles = smoothstep(0.34, 0.62, 0.76 * froth.r + 0.64 * current.z + 0.55 * b.y + 0.27 * a.x);
		trough = wash * waveside;
		crest += waveside * (front * (0.28 + 0.94 * bubbles) + 0.59 * bubbles * wash);
		ripple += across * sign(side) * waveside * (front - 0.48 * wash + 0.96 * tear);
	}
	if (splash_ring.w > 0.0) {
		vec2 away = p - splash_ring.xy;
		float rim = length(away) - splash_ring.z + 0.84 * ripple.x + 0.72 * (shelf.r - 0.49);
		float ring = (1.0 - smoothstep(0.05, 0.68, abs(rim))) * splash_ring.w;
		crest += ring * (0.56 + 1.83 * current.z);
		ripple += normalize(away + vec2(0.001)) * ring;
	}
	float rim = depth + 0.024 * current.x + 0.025 * crest;
	float film = smoothstep(0.0, 0.05, rim);
	if (film < 0.001) { discard; }
	float lace = smoothstep(0.55, 0.78, current.z);
	float fringe = 1.0 - smoothstep(0.0, 0.045 + fwidth(depth), abs(rim - 0.045));
	// Ray depth measures the distance to an opaque obstruction, while
	// the draped pool supplies optical depth along the unobstructed bed.
	float raw = textureLod(water_depth, SCREEN_UV, 0.0).r;
	vec4 bed = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	float gap = max(0.0, -bed.z / max(bed.w, 0.00001) + VERTEX.z);
	float contact = 1.0 - smoothstep(0.0, 0.027, gap);
	float motion = smoothstep(0.53, 0.72, current.z + 0.12 * wind);
	float froth = texture(cloud, p * 0.54 + current.xy * 0.07).r;
	float foam = (fringe * 0.21 + contact * 0.10) * motion * smoothstep(0.36, 0.72, froth);
	foam = clamp(foam + crest * (0.34 + lace) + trough * lace, 0.0, 1.0);

	vec3 wave = normalize(vec3(ripple.x, 1.0, ripple.y));
	NORMAL = mat3(VIEW_MATRIX) * wave;
	float facing = clamp(dot(VIEW, NORMAL), 0.0, 1.0);
	float shore = smoothstep(0.02, 0.42, rim) * (1.0 - 0.63 * contact);
	float mirror = (0.045 + 0.91 * pow(1.0 - facing, 3.7)) * (1.0 - foam) * shore;
	float path = rim / max(0.32, facing);
	vec3 through = exp(-vec3(1.45, 0.87, 1.12) * path);
	vec3 deep = vec3(0.036, 0.115, 0.073) * (0.91 + 0.29 * shelf.r);
	vec3 pool = deep * (1.0 - through) * (1.0 - 0.28 * trough);

	vec3 ray = reflect(-VIEW, NORMAL);
	vec3 world_ray = mat3(INV_VIEW_MATRIX) * ray;
	vec4 hit = water_trace(VERTEX, ray, PROJECTION_MATRIX);
	// The side walls rise higher than the view along the channel. Let the
	// sky enter the reflection first in the open direction.
	float across = abs(dot(world_ray.xz, vec2(water_datum.y, -water_datum.x)));
	float horizon = (under_span ? 0.22 : 0.09) + 0.33 * across;
	float sky = smoothstep(horizon - 0.08, horizon + 0.14, world_ray.y);
	vec3 wall = mix(vec3(0.036, 0.042, 0.043), vec3(0.20, 0.093, 0.038), smoothstep(0.05, 0.58, world_ray.y));
	vec3 canyon = mix(wall, vec3(0.43, 0.58, 0.68), sky);
	vec3 reflection = mix(canyon, hit.rgb, hit.a);

	// The rock seen through the last few centimetres stays in registration.
	vec2 shift = ripple * min(0.010, 0.006 * rim * rim) * shore;
	vec3 bottom = textureLod(water_scene, SCREEN_UV + shift, 0.0).rgb;
	ALBEDO = mix(pool * (1.0 - mirror), vec3(0.78, 0.83, 0.79), foam);
	EMISSION = reflection * mirror + bottom * through * (1.0 - mirror) * (1.0 - foam);
	ROUGHNESS = 0.20 + 0.17 * wind + 0.31 * foam;
	SPECULAR = 0.22 * shore;
	ALPHA = film;
}
