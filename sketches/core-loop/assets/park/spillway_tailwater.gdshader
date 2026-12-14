shader_type spatial;

// All three draped shells use the same local frame. Cut the shoreline into
// the drawing so the corner of a shell can never become a physical lip.
global uniform float water_flow_scale;
uniform sampler2D erosion : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D whitewater : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D waves : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec2 half_span;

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
	float depth = (min(cut, 0.94) - basin) * 25.0;
	// The channel narrows around exposed ribs of raised ground in the wash.
	depth = min(depth, (-world_point.y - 0.75 + 0.75 * (shelf.r - 0.5)) * 3.0);
	if (depth < -0.8) {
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
	// Distance in metres from the fractured nose of the arch and its longer east flank.
	vec2 nose = p - vec2(-29.1, 462.5);
	float foot = min(length(nose * vec2(1.0, 0.89)) - 6.82,
			length((p - vec2(-28.6, 477.0)) * vec2(1.0, 0.38)) - 5.44);
	foot += 1.66 * (shelf.r - 0.51) + 0.95 * (grit.g - 0.44);
	float boil = 1.0 - smoothstep(0.16, 5.54, foot);
	float runup = sin(3.35 * foot + 2.5 * a.x + 1.14 * b.y - 3.2 * time);
	ripple += boil * runup * 0.32 * normalize(nose + vec2(0.001));
	float surface = smoothstep(-0.63, 0.23, depth + 0.47 * ripple.y);
	float breaker = depth + 0.36 * sin(0.8 * stream.x + 2.2 * time + 2.0 * shelf.r) + 0.35 * ripple.x;
	float surf = (1.0 - smoothstep(0.015, 0.42, abs(breaker - 0.39))) * smoothstep(0.22, 0.56, grit.g);
	float foam = smoothstep(0.48, 0.81, 0.70 * curl.r + 0.44 * eddy.g + 0.27 * ripple.y);
	foam *= 0.34 + 0.66 * (1.0 - smoothstep(0.48, 4.16, depth));
	float lace = 0.52 * curl.r + 0.64 * eddy.r + 0.48 * grit.g + 0.067 * runup + 0.11 * ripple.x;
	foam += boil * smoothstep(0.53, 0.94, lace + 0.14 * boil);
	float channel = smoothstep(0.21, 6.3, depth - 3.8 * (shelf.r - 0.5));
	vec3 pool = mix(vec3(0.115, 0.562, 0.398), vec3(0.012, 0.137, 0.178), channel);
	pool *= 0.97 + 0.68 * (shelf.r - 0.5);
	pool = pool * 0.79 + (curl * 0.49 + eddy * 0.28) * vec3(0.62, 0.64, 0.58);
	vec3 bank = vec3(0.355, 0.157, 0.086) * (0.53 + 1.1 * grit.g);
	// The film of water flows across the terrain triangles. Their face normals
	// would break a sun reflection into a line at every change of grade.
	vec3 wave = normalize(vec3(ripple.x * 0.88, 1.0, ripple.y * 0.91));
	NORMAL = mat3(VIEW_MATRIX) * wave;
	vec3 reflected = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, NORMAL);
	float sky = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float gleam = smoothstep(0.96, 1.0, dot(reflected, vec3(0.406, 0.40, 0.821))) * smoothstep(0.18, 0.76, sky + curl.g);
	pool += vec3(0.21, 0.32, 0.35) * sky;
	// The span is higher at the pier. Its projected shadow reaches farther up the wash there.
	float span = p.y - (450.4 - 0.62 * (p.x + 4.0)) - 1.26 * sin(0.27 * p.x) - 1.64 * (shelf.r - 0.5);
	float shade = (1.0 - smoothstep(5.5, 10.5, abs(span))) * smoothstep(-38.0, -29.0, p.x);
	shade = max(shade, 1.0 - smoothstep(0.5, 8.0, foot));
	pool *= mix(vec3(1.0), vec3(0.23, 0.44, 0.54), shade);
	pool = mix(pool, vec3(0.087, 0.052, 0.051), 0.61 * boil * (0.73 + 0.27 * ripple.x));
	vec3 water = mix(pool, vec3(0.79, 0.91, 0.88), clamp(foam + 0.96 * surf, 0.0, 1.0));
	ALBEDO = mix(bank, water, surface);
	ROUGHNESS = mix(0.52, 0.185 + 0.35 * foam, surface);
	SPECULAR = 0.45 - 0.32 * shade;
	EMISSION = (vec3(0.24, 0.174, 0.096) * gleam * (1.0 - shade) + vec3(0.30, 0.55, 0.56) * boil * foam) * surface;
}
