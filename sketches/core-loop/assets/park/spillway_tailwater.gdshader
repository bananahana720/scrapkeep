shader_type spatial;
render_mode depth_draw_always;

#define WATER_REFLECTION
#include "res://assets/shaders/world_water.gdshaderinc"
#include "res://assets/shaders/water_marks.gdshaderinc"

// All three draped shells use the same local frame. Cut the shoreline into
// the drawing so the corner of a shell can never become a physical lip.
global uniform float water_flow_scale;
uniform sampler2D erosion : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D whitewater : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D waves : hint_normal, repeat_enable, filter_linear_mipmap;
// Gravel, refracted light and the projection of the breached fin.
uniform sampler2D riverbed : repeat_enable, filter_linear_mipmap;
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
}

#include "res://assets/shaders/chase_clearance.gdshaderinc"

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	vec2 p = world_point.xz;
	float time = TIME * water_flow_scale;
	float basin = water_basin_radius(reach);
	vec3 shelf = texture(erosion, p * 0.050).rgb;
	vec3 grit = texture(erosion, p.yx * 0.23).rgb;
	float cut = 0.852 + 0.206 * (shelf.r - 0.5) + 0.096 * (grit.r - 0.5);
	float depth = (min(cut, 0.94) - basin) * half_span.x * 0.84;
	// The channel narrows around exposed ribs of raised ground in the wash.
	depth = min(depth, (bank_level_m - world_point.y + 0.75 * (shelf.r - 0.5)) * 3.0);
	// Let the dark silt extend beyond the moving foam, but taper off before
	// the draped mesh runs out along either axis.
	float film = smoothstep(-4.7, -0.63, depth + 1.04 * (grit.r - 0.45));
	film *= 1.0 - smoothstep(0.94, 0.999, max(abs(reach.x), abs(reach.y)));
	if (film <= 0.001 + 0.19 * grit.g) {
		discard;
	}
	// Two crossing wind trains travel independently of the current.
	vec2 warp = shelf.rg - 0.48;
	vec2 a = texture(waves, p * vec2(0.10, 0.22) - time * vec2(0.013, 0.087), 0.85).xy * 2.0 - 1.0;
	vec2 b = texture(waves, p.yx * vec2(0.17, 0.33) + time * vec2(0.064, 0.027), 1.0).yx * 2.0 - 1.0;
	vec2 stream = vec2(p.y, p.x - 1.3 * sin(0.16 * p.y));
	vec3 current = water_current(erosion, stream, time * (under_span ? 1.45 : 0.48));
	vec2 ripple = (a * 0.32 + b * 0.21 + current.yx * 0.13);
	float boil = under_span ? 1.0 - smoothstep(0.0, 2.2, depth) : 0.0;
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
		float rim = length(away) - splash_ring.z + 0.84 * ripple.x + 0.72 * (grit.r - 0.49);
		float ring = (1.0 - smoothstep(0.05, 0.68, abs(rim))) * splash_ring.w;
		crest += ring * (0.56 + 1.83 * current.z);
		ripple += normalize(away + vec2(0.001)) * ring;
	}
	float rim = depth + ripple.x + (current.z - 0.5) * 0.22;
	float surface = smoothstep(-0.14, 0.10, rim);
	float fringe = 1.0 - smoothstep(0.01, 0.08 + fwidth(depth), abs(rim - 0.04));
	float lace = smoothstep(0.56, 0.75, current.z);
	// A submerged rock interrupts the thin layer above the bed.
	float raw = textureLod(water_depth, SCREEN_UV, 0.0).r;
	vec4 bed = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	float behind = -bed.z / max(bed.w, 0.00001);
	float gap = max(0.0, behind + VERTEX.z);
	float contact = 1.0 - smoothstep(0.005, 0.115, gap);
	float foam = fringe * (0.17 + 0.55 * lace) + boil * lace * 0.65;
	foam += contact * (0.12 + 0.74 * lace) + smoothstep(0.68, 0.81, current.z) * 0.27;
	foam += crest * (0.34 + lace) + trough * lace;
	foam = clamp(foam, 0.0, 1.0);
	float gravel = texture(riverbed, p * 0.093).r;
	vec3 mud = vec3(0.104, 0.058, 0.033) * (0.38 + 1.5 * gravel);
	vec3 wave = normalize(vec3(ripple.x, 1.0, ripple.y));
	NORMAL = mat3(VIEW_MATRIX) * wave;
	float facing = clamp(dot(VIEW, NORMAL), 0.0, 1.0);
	float mirror = (0.045 + 0.91 * pow(1.0 - facing, 3.7)) * (1.0 - foam);

	// The rideable sheet sits just above the ground. Its optical depth
	// follows the basin, leaving the real bed visible in the shallows.
	float path = max(0.0, depth) / max(0.27, facing);
	vec3 through = exp(-vec3(1.45, 0.87, 1.12) * path);
	vec3 deep = vec3(0.036, 0.115, 0.073) * (0.91 + 0.29 * shelf.r);
	vec3 pool = deep * (1.0 - through) * (1.0 - 0.28 * trough);
	vec3 light = vec3(0.0);
	if (surface > 0.0) {
		vec3 ray = reflect(-VIEW, NORMAL);
		vec3 world_ray = mat3(INV_VIEW_MATRIX) * ray;
		vec4 hit = water_trace(VERTEX, ray, PROJECTION_MATRIX);
		float sky = smoothstep(0.12, 0.62, world_ray.y);
		vec3 canyon = mix(vec3(0.105, 0.081, 0.056), vec3(0.49, 0.63, 0.74), sky);
		light = mirror * mix(canyon, hit.rgb, hit.a);
		vec2 shift = ripple * min(0.046, path * 0.047);
		vec3 bottom = textureLod(water_scene, SCREEN_UV + shift, 0.0).rgb;
		light += bottom * through * (1.0 - mirror) * (1.0 - foam);
	}
	ALBEDO = mix(mud, mix(pool * (1.0 - mirror), vec3(0.78, 0.83, 0.79), foam), surface);
	EMISSION = surface * light;
	ROUGHNESS = mix(0.58, 0.21 + foam * 0.4, surface);
	SPECULAR = mix(0.18, 0.28, surface);
	ALPHA = smoothstep(0.0, 0.77, film);
}
