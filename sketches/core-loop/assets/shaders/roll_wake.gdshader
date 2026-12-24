shader_type spatial;
render_mode vertex_lighting, cull_disabled, blend_mix, depth_draw_never, specular_disabled;

#include "res://assets/shaders/roll_surface.gdshaderinc"

// Dry dust takes the light of the ground it leaves. Water and live slag shine by themselves.
uniform vec4 sand : source_color;
uniform int finish;
// What a drop of water shines with, and whether the water throws drops alone and no foam.
uniform vec3 glint = vec3(0.74, 0.97, 1.0);
uniform bool foamless = false;
// How much of the ground a puff hides at its middle, and over how many metres it fades into the ground.
uniform float dense = 0.58;
uniform float soft_m = 0.2;
global uniform vec4 horde_sight_ball;
instance uniform float scrape;
uniform sampler2D erosion : filter_linear_mipmap, repeat_enable;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
varying flat vec2 drift;
varying flat vec4 tint;
varying flat float grit;
varying flat float particle_z;
varying flat vec3 ball;

void vertex() {
	float age = INSTANCE_CUSTOM.y;
	float seed = fract(float(INSTANCE_ID) * 0.618034);
	bool dry = finish != WATER && finish != CINDER;
	bool spray = finish == WATER;
	grit = step(0.72, fract(float(INSTANCE_ID) * 0.4241));
	vec2 shape;
	float billow = smoothstep(0.04, 0.62, age);
	float bank = 0.0;
	if (dry) {
		// A puff opens fast and then only thins. A grain is a speck and stays small.
		float open = 1.0 - (1.0 - age) * (1.0 - age);
		shape = mix(vec2(1.65, 0.92) * mix(0.65, 2.0, open) * mix(0.7, 1.2, seed), vec2(0.13) * (1.0 - 0.7 * age), grit);
	} else {
		grit = max(grit, step(spray ? (foamless ? 0.0 : 0.42) : 0.16, seed));
		float swell = mix(0.88, 2.75, smoothstep(0.0, 0.78, age));
		shape = vec2(1.48, 0.92) * swell * (spray ? vec2(1.07, 0.54) : vec2(0.54));
		shape = grit > 0.5 ? (spray ? vec2(0.13, 0.40) : vec2(0.11, 0.37)) * (1.0 - age) : shape;
		// The fast drops ride the foot. The rest takes time to billow out.
		bank = scrape * (1.0 - grit);
		shape *= mix(vec2(1.0), mix(vec2(0.67, 0.24), vec2(1.44, 1.07), billow) * mix(0.47, 1.14, seed), bank);
	}
	VERTEX.xy *= length(MODEL_MATRIX[0].xyz) * shape;
	// A puff stands on the ground, not half in it.
	VERTEX.y += dry ? 0.16 * shape.y * (1.0 - grit) : 0.0;
	float lean = (seed - 0.5) * 1.56 * grit;
	VERTEX.xy = mat2(vec2(cos(lean), sin(lean)), vec2(-sin(lean), cos(lean))) * VERTEX.xy;
	MODELVIEW_MATRIX = mat4(vec4(1.0, 0.0, 0.0, 0.0), vec4(0.0, 1.0, 0.0, 0.0),
		vec4(0.0, 0.0, 1.0, 0.0), VIEW_MATRIX * MODEL_MATRIX[3]);
	// Lit like the ground below it, so it is dim in the shade and never glows there.
	MODELVIEW_NORMAL_MATRIX = mat3(1.0);
	NORMAL = VIEW_MATRIX[1].xyz;
	particle_z = MODELVIEW_MATRIX[3].z;
	ball = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	drift = vec2(seed, seed * 2.0 + age * 0.12);
	float near = smoothstep(1.5, 4.0, length(MODELVIEW_MATRIX[3].xyz));
	if (dry) {
		tint = vec4(sand.rgb, mix(dense, 0.75, grit) * smoothstep(0.0, 0.10, age) * (1.0 - smoothstep(0.25, 1.0, age)) * near * COLOR.a);
	} else {
		vec3 grain_col = mix(sand.rgb, vec3(1.0, 0.90, 0.66), 0.45 * grit);
		tint = vec4(grain_col * mix(0.60, 1.18, seed), mix(mix(0.54, 0.78, seed), 1.0, grit) * (1.0 - smoothstep(0.14, 1.0, age)) * near * COLOR.a);
		tint.a *= mix(1.0, mix(0.52, 0.86, billow), bank);
		if (grit > 0.5) {
			tint.rgb = mix(sand.rgb, spray ? glint : vec3(1.0, 0.76, 0.23), 1.0 - age);
		}
	}
}

// Metres from the puff to what stands behind this pixel.
float room(vec2 screen_uv, mat4 inv_projection) {
	vec4 hit = inv_projection * vec4(screen_uv * 2.0 - 1.0, texture(scene_depth, screen_uv).r, 1.0);
	return particle_z - hit.z / max(0.00001, hit.w);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	bool dry = finish != WATER && finish != CINDER;
	ROUGHNESS = 1.0;
	if (dry) {
		ALBEDO = tint.rgb;
		float out_r = length(p);
		float body = 1.0 - smoothstep(0.35, 1.0, out_r);
		if (grit < 0.5) {
			// Read far down the picture's chain: broad soft lumps, never the hard cells of its top level.
			float lump = texture(erosion, UV * vec2(0.5, 0.34) + drift, 3.0).r;
			body = (1.0 - smoothstep(0.0, 0.96, out_r + (0.5 - lump) * 1.5)) * (1.0 - smoothstep(0.7, 1.0, out_r));
			body *= smoothstep(0.0, soft_m, room(SCREEN_UV, INV_PROJECTION_MATRIX));
		}
		// Between the eye and the ball there is none.
		vec3 look = normalize(VERTEX);
		vec3 off = ball - look * dot(ball, look);
		if (VERTEX.z > ball.z && horde_sight_ball.w > 0.0) {
			body *= smoothstep(1.0, 1.9, dot(off, off));
		}
		ALPHA = body * tint.a;
	} else {
		ALBEDO = vec3(0.0);
		vec2 q = abs(p);
		if (grit > 0.5) {
			EMISSION = tint.rgb;
			ALPHA = (1.0 - smoothstep(0.70, 1.06, q.x + q.y)) * tint.a;
		} else {
			float grain = texture(erosion, UV * 0.64 + drift).r;
			EMISSION = tint.rgb * mix(0.70, 1.22, grain);
			float radial = length(p) + (0.5 - grain) * 0.42;
			ALPHA = (1.0 - smoothstep(0.12, 0.98, radial)) * (1.0 - smoothstep(0.72, 1.0, max(q.x, q.y))) * tint.a;
			if (scrape > 0.0) {
				ALPHA *= smoothstep(0.0, 0.14, room(SCREEN_UV, INV_PROJECTION_MATRIX));
			}
		}
	}
}
