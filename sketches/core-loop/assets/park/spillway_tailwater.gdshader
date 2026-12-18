shader_type spatial;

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

void fragment() {
	vec2 p = world_point.xz;
	float time = TIME * water_flow_scale;
	vec2 bend = reach;
	bend.x -= (0.17 * sin(4.3 * bend.y - 0.46) + 0.12 * bend.y) * (1.0 - bend.x * bend.x);
	bend.y += 0.12 * sin(4.5 * bend.x + 0.57) * (1.0 - bend.y * bend.y);
	float basin = length(bend * (0.77 + 0.23 * abs(bend)));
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
	vec2 stream = vec2(p.x - 2.4 * sin(0.144 * p.y), p.y);
	vec2 warp = vec2(shelf.r, shelf.g) * vec2(0.25, 0.095);
	vec2 flow = stream * vec2(0.076, 0.055) + warp - time * vec2(0.012, 0.19);
	vec2 a = texture(waves, flow).xy * 2.0 - 1.0;
	vec2 backwash = p.yx * vec2(0.132, 0.195) + a * 0.077 - time * vec2(0.24, 0.031);
	vec2 b = texture(waves, backwash).yx * 2.0 - 1.0;
	vec3 curl = texture(whitewater, flow + b * 0.055).rgb;
	vec3 eddy = texture(whitewater, backwash).rgb;
	vec2 ripple = a * 0.93 + b * 0.53;
	float foot = 0.0;
	float boil = 0.0;
	float runup = 0.0;
	if (under_span) {
		// Distance in metres from the fractured nose of the arch and its longer east flank.
		vec2 nose = p - vec2(-29.1, 462.5);
		foot = min(length(nose * vec2(1.0, 0.89)) - 6.82,
				length((p - vec2(-28.6, 477.0)) * vec2(1.0, 0.38)) - 5.44);
		foot += 1.66 * (shelf.r - 0.51) + 0.95 * (grit.g - 0.44);
		boil = 1.0 - smoothstep(0.16, 5.54, foot);
		runup = sin(3.35 * foot + 2.5 * a.x + 1.14 * b.y - 3.2 * time);
		ripple += boil * runup * 0.32 * normalize(nose + vec2(0.001));
	}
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
		float bubbles = smoothstep(0.34, 0.62, 0.76 * froth.r + 0.64 * eddy.g + 0.55 * b.y + 0.27 * a.x);
		trough = wash * waveside;
		crest += waveside * (front * (0.28 + 0.94 * bubbles) + 0.59 * bubbles * wash);
		ripple += across * sign(side) * waveside * (front - 0.48 * wash + 0.96 * tear);
	}
	if (splash_ring.w > 0.0) {
		vec2 away = p - splash_ring.xy;
		float rim = length(away) - splash_ring.z + 0.84 * ripple.x + 0.72 * (grit.r - 0.49);
		float ring = (1.0 - smoothstep(0.05, 0.68, abs(rim))) * splash_ring.w;
		crest += ring * (0.56 + 1.83 * eddy.r);
		ripple += normalize(away + vec2(0.001)) * ring;
	}
	float surface = smoothstep(-0.63, 0.23, depth + 0.47 * ripple.y);
	float near_shore = 1.0 - smoothstep(0.35, 3.6, depth);
	float breaker = depth + 0.36 * sin(0.8 * stream.x + 2.2 * time + 2.0 * shelf.r) + 0.35 * ripple.x;
	float surf = (1.0 - smoothstep(0.015, 0.42, abs(breaker - 0.39))) * smoothstep(0.22, 0.56, grit.g);
	// Warm emerald-turquoise shallow to deep indigo-teal gradient with lively current ribbons.
	float open_foam = smoothstep(0.49, 0.81, 0.70 * curl.r + 0.44 * eddy.g + 0.27 * ripple.y);
	float foam = open_foam * (0.28 + 0.72 * near_shore);
	float lace = 0.52 * curl.r + 0.64 * eddy.r + 0.48 * grit.g + 0.067 * runup + 0.11 * ripple.x;
	foam += boil * smoothstep(0.51, 0.92, lace + 0.14 * boil);
	foam += crest * (0.22 + 1.05 * smoothstep(0.35, 0.85, lace)) + trough * smoothstep(0.35, 0.72, eddy.g + ripple.x * 0.25);
	float channel = smoothstep(0.21, 6.2, depth - 3.7 * (shelf.r - 0.5));
	vec3 pool = mix(vec3(0.078, 0.63, 0.41), vec3(0.006, 0.142, 0.206), channel);
	pool *= 0.97 + 0.66 * (shelf.r - 0.5);
	pool = pool * 0.82 + (curl * 0.40 + eddy * 0.22) * vec3(0.39, 0.67, 0.62);
	vec2 bed = texture(riverbed, p * 0.093 + (a + b) * 0.026 * surface).rg;
	float gravel = bed.r - 0.40;
	float sun = texture(riverbed, p.yx * 0.054 + 0.056 * ripple + time * vec2(0.021, -0.027)).g;
	float light = smoothstep(0.46, 0.86, sun + 0.48 * bed.g);
	pool *= 1.0 + gravel * mix(1.9, 0.37, channel);
	pool += vec3(0.15, 0.40, 0.25) * light * (1.0 - 0.54 * channel);
	// Wet darkened shoreline rim for grounded rock-to-water contrast.
	vec3 bank = mix(vec3(0.42, 0.195, 0.115), vec3(0.078, 0.048, 0.036), film);
	bank *= max(0.12, 0.38 + 1.24 * grit.g + 0.55 * (shelf.r - 0.47) + 2.56 * gravel);
	bank += vec3(0.14, 0.13, 0.075) * smoothstep(0.35, 0.63, bed.r) * (1.0 - film);
	// Full animated wave normals with glossy Fresnel golden-sky & cool-zenith reflection.
	vec2 slope = mix((grit.rg - 0.46) * 0.50, ripple, surface);
	vec3 wave = normalize(vec3(slope.x * 0.88, 1.0, slope.y * 0.91));
	NORMAL = mat3(VIEW_MATRIX) * wave;
	vec3 reflected = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, NORMAL);
	float sky = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.7);
	float horizon_warm = 1.0 - smoothstep(0.02, 0.38, max(reflected.y, 0.0));
	vec3 sky_env = mix(vec3(0.19, 0.35, 0.44), vec3(0.56, 0.46, 0.34), horizon_warm * 0.48);
	float gleam = smoothstep(0.982, 1.0, dot(reflected, vec3(0.406, 0.40, 0.821))) * smoothstep(0.18, 0.76, sky + curl.g);
	pool = mix(pool, sky_env, clamp(sky * 0.54, 0.0, 0.50));
	bank += vec3(0.14, 0.29, 0.33) * sky * film * (0.4 + grit.r);
	pool *= 1.0 - 0.48 * trough;
	float shade = 0.0;
	if (under_span) {
		// Soft grounded contact at the arch foot while keeping open-water ripples rich.
		shade = 1.0 - smoothstep(0.5, 6.4, foot);
		pool *= mix(vec3(1.04, 1.19, 1.11), vec3(0.26, 0.45, 0.56), shade);
		// Reflect the warm sandstone arch across the quieter sheen of the pool.
		vec3 ray = reflect(mat3(INV_VIEW_MATRIX) * (-VIEW), normalize(vec3(a.x * 0.24, 1.0, b.y * 0.28)));
		vec2 axis = vec2(0.535, 1.0);
		float side = 464.1 - dot(p, axis);
		float reach_m = abs(side) / max(0.001, sign(side) * dot(ray.xz, axis));
		vec2 face = (world_point.xy + ray.xy * reach_m + vec2(40.0, 6.0)) / vec2(76.0, 38.0);
		float red = texture(riverbed, clamp(face, vec2(0.002), vec2(0.998))).b;
		float mirror = red * (1.0 - smoothstep(56.0, 78.0, reach_m)) * (0.44 + 0.46 * sky);
		pool = mix(pool, vec3(0.19, 0.092, 0.064) * (0.50 + red * curl.r * 0.65), mirror);
		gleam *= 1.0 - mirror;
	}
	pool = mix(pool, vec3(0.087, 0.052, 0.051), 0.59 * boil * (0.73 + 0.27 * ripple.x));
	vec3 water = mix(pool, vec3(0.83, 0.94, 0.91), clamp(foam + 0.94 * surf, 0.0, 1.0));
	ALBEDO = mix(bank, water, surface);
	ROUGHNESS = mix(0.68 - 0.52 * film - 0.28 * gravel, 0.16 + 0.28 * min(foam, 1.0), surface);
	SPECULAR = 0.44 - 0.20 * shade;
	EMISSION = vec3(0.26, 0.20, 0.12) * gleam * (1.0 - shade) * film;
	EMISSION += vec3(0.30, 0.55, 0.56) * surface * (boil * foam + 0.58 * crest);
}
