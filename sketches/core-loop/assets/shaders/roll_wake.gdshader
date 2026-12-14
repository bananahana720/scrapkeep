shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;

uniform vec4 sand : source_color;
uniform sampler2D erosion : filter_linear_mipmap, repeat_enable;
varying float age;
varying float seed;
varying float grit;

void vertex() {
	age = INSTANCE_CUSTOM.y;
	seed = fract(float(INSTANCE_ID) * 0.618034);
	grit = step(0.72, fract(float(INSTANCE_ID) * 0.4241));
	// Fine grains shrink away while the softer sand spreads close to the ground.
	float swell = mix(0.72, 2.25, smoothstep(0.0, 0.8, age));
	vec2 shape = mix(vec2(1.36, 0.82) * swell, vec2(0.20, 0.15) * (1.0 - age), grit);
	VERTEX.xy *= length(MODEL_MATRIX[0].xyz) * shape;
	MODELVIEW_MATRIX = mat4(vec4(1.0, 0.0, 0.0, 0.0), vec4(0.0, 1.0, 0.0, 0.0),
		vec4(0.0, 0.0, 1.0, 0.0), VIEW_MATRIX * MODEL_MATRIX[3]);
}

void fragment() {
	float grain = texture(erosion, UV * 0.64 + vec2(seed, seed * 2.0 + age * 0.12)).r;
	vec2 p = abs(UV * 2.0 - 1.0);
	float cloud = 1.0 - smoothstep(0.12, 0.98, length(p) + (0.5 - grain) * 0.44);
	float chip = 1.0 - smoothstep(0.70, 1.06, p.x + p.y);
	float fade = (1.0 - smoothstep(0.08, 1.0, age)) * smoothstep(1.5, 4.0, length(VERTEX));
	ALBEDO = sand.rgb * mix(0.52, 1.1, seed) * mix(0.68, 1.15, grain);
	ALPHA = mix(cloud * mix(0.40, 0.64, seed), chip, grit) * fade * COLOR.a;
}
