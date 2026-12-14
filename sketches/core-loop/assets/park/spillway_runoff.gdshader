shader_type spatial;
render_mode cull_disabled, depth_draw_never;

global uniform float water_flow_scale;
uniform sampler2D erosion : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D waves : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D whitewater : source_color, repeat_enable, filter_linear_mipmap;
instance uniform vec4 channel;
instance uniform vec3 extent;
instance uniform vec3 rider = vec3(0.0, -1000.0, 0.0);
instance uniform vec2 velocity = vec2(0.0);
varying vec3 point;
varying vec2 metres;
varying float breaker;

void vertex() {
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 rel = point.xz - channel.xy;
	metres = vec2(dot(rel, vec2(channel.w, -channel.z)), dot(rel, channel.zw));
	breaker = 0.0;
	if (extent.z > 0.5) {
		// The hazard still owns the red lane. Only the live torrent has
		// breaking water, curling above its banks around a low centre.
		float time = TIME * water_flow_scale;
		float run = metres.y - time * 13.5 + 1.13 * metres.x;
		float bank = 1.0 - smoothstep(0.0, 2.26, extent.x - abs(metres.x));
		float lip = 1.0 - smoothstep(0.0, 3.74, metres.y + extent.y);
		float wave = 0.51 + 0.32 * sin(run * 0.58) + 0.17 * sin(1.38 * run + channel.x);
		breaker = max(bank, lip) * (0.27 + 1.46 * wave);
		VERTEX.y += breaker;
		point.y += breaker;
	}
}

void fragment() {
	float time = TIME * water_flow_scale;
	float surge = extent.z;
	vec2 wall = extent.xy - abs(metres);
	float edge = min(wall.x, wall.y);
	vec2 q = metres - vec2(0.0, time * (2.8 + 13.5 * surge));
	vec3 eddy = texture(erosion, q * vec2(0.095, 0.042)).rgb;
	vec2 uv = q * vec2(0.25, 0.073) + eddy.rg * 0.34;
	vec2 a = texture(waves, uv).xy * 2.0 - 1.0;
	vec2 b = texture(waves, uv.yx * vec2(1.86, 0.81) - time * vec2(0.13, 0.17)).yx * 2.0 - 1.0;
	vec2 wave = a + b * 0.63;
	vec3 curl = texture(whitewater, uv + b * 0.16).rgb;
	float line = edge + 1.38 * (eddy.r - 0.54) + wave.y;
	float froth = smoothstep(0.43, 0.82, curl.r + 0.59 * eddy.g + 0.29 * a.x);
	float foam = froth * (0.27 + 0.53 * surge) + (1.0 - smoothstep(0.08, 0.94, abs(line - 0.39))) * (0.34 + froth);
	// A broken V follows the rider over the live sheet. Keep the existing
	// transparency so a deep fill never hides the bottom half of the ball.
	float speed = length(velocity);
	if (speed > 2.5 && abs(point.y - rider.y) < 1.65) {
		vec2 along = velocity / speed;
		vec2 delta = point.xz - rider.xz;
		float back = -dot(delta, along);
		float side = dot(delta, vec2(along.y, -along.x));
		float arm = abs(side) - 0.61 - back * 0.37 + (eddy.g - 0.43) * 1.6 + 0.82 * b.x;
		float wake = smoothstep(-0.89, 0.15, back) * (1.0 - smoothstep(1.3, 11.7, back));
		wake *= 1.0 - smoothstep(0.13, 0.93, abs(arm));
		foam += wake * (0.73 + froth) * smoothstep(2.5, 12.0, speed) * water_flow_scale;
	}
	float crest = smoothstep(0.08, 1.42, breaker);
	foam += crest * (0.76 + 0.34 * curl.r);
	vec3 pool = mix(vec3(0.012, 0.159, 0.217), vec3(0.092, 0.591, 0.52), eddy.r);
	pool += curl * vec3(0.17, 0.23, 0.27);
	float white = clamp(foam, 0.0, 1.0);
	ALBEDO = mix(pool, vec3(0.79, 0.97, 0.94), white);
	EMISSION = ALBEDO * vec3(0.15, 0.29, 0.32) * (0.83 + 0.58 * white);
	NORMAL = mat3(VIEW_MATRIX) * normalize(vec3(wave.x, 1.0, wave.y));
	ROUGHNESS = 0.21 + 0.52 * white;
	EMISSION += vec3(0.23, 0.42, 0.48) * crest;
	ALPHA = (0.56 + 0.29 * white) * smoothstep(-0.16, 0.41, line + 0.61 * crest);
}
