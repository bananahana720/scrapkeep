shader_type spatial;
render_mode specular_disabled, cull_disabled, blend_mix, depth_draw_never;

#include "res://assets/shaders/roll_surface.gdshaderinc"

uniform vec4 sand : source_color;
uniform int finish;
instance uniform float scrape;
// Where the ball meets the ground and which way is up there: concrete's dust
// takes the light of that ground and keeps off the ball's shadow.
instance uniform vec3 foot;
instance uniform vec3 ground_up = vec3(0.0, 1.0, 0.0);
uniform sampler2D erosion : filter_linear_mipmap, repeat_enable;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
varying flat vec2 drift;
varying flat vec4 tint;
varying flat float grit;
varying flat float particle_z;
varying flat float streak;
varying flat vec3 foot_view;
varying flat vec3 up_view;

void vertex() {
	float age = INSTANCE_CUSTOM.y;
	float seed = fract(float(INSTANCE_ID) * 0.618034);
	grit = step(0.72, fract(float(INSTANCE_ID) * 0.4241));
	// Fine grains shrink away while thick layered sandy billows spread close to the ground.
	float swell = mix(0.88, 2.75, smoothstep(0.0, 0.78, age));
	vec2 shape = mix(vec2(1.48, 0.92) * swell, vec2(0.22, 0.16) * (1.0 - age), grit);
	bool hot = finish == CINDER;
	bool spray = finish == WATER;
	// Iron and concrete throw pale dust. Their grains streak into sparks only
	// while the shell scrapes: none at a straight run, more the harder it turns.
	float spark = 0.0;
	if (hot || finish == BASALT) {
		grit = max(grit, step(hot ? 0.16 : 0.46, seed));
		shape = grit > 0.5 ? vec2(0.11, 0.37) * (1.0 - age) : shape * 0.54;
	} else if (finish == METAL) {
		grit = max(grit, step(0.55, fract(float(INSTANCE_ID) * 0.236)));
		float turn = fract(float(INSTANCE_ID) * 0.7548) * 0.6;
		spark = grit * step(0.55, fract(float(INSTANCE_ID) * 0.5497))
			* smoothstep(turn, turn + 0.4, smoothstep(0.45, 0.78, scrape));
		vec2 speck = vec2(0.16, 0.12) * (1.0 - age);
		shape = grit > 0.5 ? mix(speck, vec2(0.08, 0.36) * (1.0 - age), spark) : shape * 0.54;
	} else if (spray) {
		grit = max(grit, step(0.42, seed));
		shape = grit > 0.5 ? vec2(0.13, 0.40) * (1.0 - age) : shape * vec2(1.07, 0.54);
	} else if (finish == CLOUD) {
		shape *= vec2(1.42, 0.45);
	} else if (finish == TAILINGS) {
		shape *= mix(0.82, 1.32, grit);
	}
	// The fast grit rides the foot. Loose sand takes time to billow out.
	float billow = smoothstep(0.04, 0.62, age);
	float bank = scrape * (1.0 - grit);
	shape *= mix(vec2(1.0), mix(vec2(0.67, 0.24), vec2(1.44, 1.07), billow)
		* mix(0.47, 1.14, seed), bank);
	VERTEX.xy *= length(MODEL_MATRIX[0].xyz) * shape;
	float lean = (seed - 0.5) * 1.56 * grit;
	mat2 roll_by = mat2(vec2(cos(lean), sin(lean)), vec2(-sin(lean), cos(lean)));
	if (spark > 0.0) {
		// A spark is a streak along its flight, as it is seen on screen.
		vec2 flight = (VIEW_MATRIX * vec4(MODEL_MATRIX[1].xyz, 0.0)).xy;
		flight /= max(length(flight), 0.0001);
		roll_by = mat2(vec2(flight.y, -flight.x), flight);
	}
	VERTEX.xy = roll_by * VERTEX.xy;
	MODELVIEW_MATRIX = mat4(vec4(1.0, 0.0, 0.0, 0.0), vec4(0.0, 1.0, 0.0, 0.0),
		vec4(0.0, 0.0, 1.0, 0.0), VIEW_MATRIX * MODEL_MATRIX[3]);
	particle_z = MODELVIEW_MATRIX[3].z;
	drift = vec2(seed, seed * 2.0 + age * 0.12);
	// Concrete's dust is gone sooner than loose ground's.
	float gone = finish == METAL && spark == 0.0 ? 0.62 : 1.0;
	float fade = (1.0 - smoothstep(0.14, gone, age)) * smoothstep(1.5, 4.0, length(MODELVIEW_MATRIX[3].xyz));
	vec3 grain_col = mix(sand.rgb, vec3(1.0, 0.90, 0.66), 0.45 * grit);
	tint = vec4(grain_col * mix(0.60, 1.18, seed), mix(mix(0.54, 0.78, seed), 1.0, grit) * fade * COLOR.a);
	tint.a *= mix(1.0, mix(0.52, 0.86, billow), bank);
	if ((hot || spray) && grit > 0.5) {
		tint.rgb = mix(sand.rgb, spray ? vec3(0.74, 0.97, 1.0) : vec3(1.0, 0.76, 0.23), 1.0 - age);
	} else if (finish == CLOUD) {
		tint.a *= 0.64;
	}
	if (finish == METAL) {
		// Stone dust, and grains as dark as the ground they come from.
		tint.rgb = sand.rgb * (grit > 0.5 ? 0.45 : mix(0.68, 0.88, seed));
		tint.a *= grit > 0.5 ? 1.0 : 0.85;
	}
	// Warm yellow, never a warning's orange. The fragment adds the white core.
	tint.rgb = mix(tint.rgb, vec3(1.0, 0.76, 0.22), spark);
	streak = spark;
	foot_view = (VIEW_MATRIX * vec4(foot, 1.0)).xyz;
	up_view = normalize((VIEW_MATRIX * vec4(ground_up, 0.0)).xyz);
}

void fragment() {
	vec2 p = abs(UV * 2.0 - 1.0);
	vec3 col;
	float alpha;
	if (streak > 0.5) {
		float core = (1.0 - smoothstep(0.15, 0.55, p.x)) * (1.0 - smoothstep(0.30, 0.90, p.y));
		col = mix(tint.rgb, vec3(1.0, 0.98, 0.90), core);
		alpha = (1.0 - smoothstep(0.45, 1.0, p.x)) * (1.0 - smoothstep(0.55, 1.0, p.y)) * tint.a;
	} else if (grit > 0.5) {
		col = tint.rgb;
		alpha = (1.0 - smoothstep(0.70, 1.06, p.x + p.y)) * tint.a;
	} else {
		// Concrete's puffs are even and soft: no hard spots, no crisp rim.
		bool soft = finish == METAL;
		float grain = texture(erosion, UV * 0.64 + drift).r;
		col = tint.rgb * (soft ? mix(0.92, 1.08, grain) : mix(0.70, 1.22, grain));
		float radial = length(p) + (0.5 - grain) * (soft ? 0.14 : 0.42);
		float fade = (1.0 - (soft ? smoothstep(0.0, 1.0, radial) : smoothstep(0.12, 0.98, radial)))
			* (1.0 - smoothstep(0.72, 1.0, max(p.x, p.y)));
		if (scrape > 0.0) {
			// Fade gently into steep slopes without washing out ground-hugging dust billows.
			float depth = texture(scene_depth, SCREEN_UV).r;
			vec4 hit = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
			float gap = particle_z - hit.z / max(0.00001, hit.w);
			fade *= smoothstep(0.0, 0.14, gap);
		}
		alpha = fade * tint.a;
	}
	bool lit = finish == METAL && streak <= 0.5;
	if (lit) {
		// Nothing over the ball's shadow: fade where this pixel looks at the ground under it.
		float facing = dot(VERTEX, up_view);
		if (facing < -0.0001) {
			float along = dot(foot_view, up_view) / facing;
			alpha *= smoothstep(0.8, 1.5, distance(VERTEX * along, foot_view));
		}
	}
	// Concrete's dust and grains are lit like the ground under them. Everything
	// else keeps its own colour in any light.
	NORMAL = up_view;
	ROUGHNESS = 1.0;
	ALBEDO = lit ? col : vec3(0.0);
	EMISSION = lit ? vec3(0.0) : col;
	ALPHA = alpha;
}
