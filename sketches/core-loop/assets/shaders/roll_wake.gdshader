shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;

uniform vec4 sand : source_color;
uniform sampler2D erosion : filter_linear_mipmap, repeat_enable;
varying flat vec2 drift;
varying flat vec4 tint;
varying flat float grit;

void vertex() {
	float age = INSTANCE_CUSTOM.y;
	float seed = fract(float(INSTANCE_ID) * 0.618034);
	grit = step(0.72, fract(float(INSTANCE_ID) * 0.4241));
	// Fine grains shrink away while the softer sand spreads close to the ground.
	float swell = mix(0.72, 2.25, smoothstep(0.0, 0.8, age));
	vec2 shape = mix(vec2(1.36, 0.82) * swell, vec2(0.20, 0.15) * (1.0 - age), grit);
	VERTEX.xy *= length(MODEL_MATRIX[0].xyz) * shape;
	MODELVIEW_MATRIX = mat4(vec4(1.0, 0.0, 0.0, 0.0), vec4(0.0, 1.0, 0.0, 0.0),
		vec4(0.0, 0.0, 1.0, 0.0), VIEW_MATRIX * MODEL_MATRIX[3]);
	drift = vec2(seed, seed * 2.0 + age * 0.12);
	float fade = (1.0 - smoothstep(0.08, 1.0, age)) * smoothstep(1.5, 4.0, length(MODELVIEW_MATRIX[3].xyz));
	tint = vec4(sand.rgb * mix(0.52, 1.1, seed), mix(mix(0.40, 0.64, seed), 1.0, grit) * fade * COLOR.a);
}

void fragment() {
	vec2 p = abs(UV * 2.0 - 1.0);
	if (grit > 0.5) {
		ALBEDO = tint.rgb;
		ALPHA = (1.0 - smoothstep(0.70, 1.06, p.x + p.y)) * tint.a;
	} else {
		float grain = texture(erosion, UV * 0.64 + drift).r;
		ALBEDO = tint.rgb * mix(0.68, 1.15, grain);
		ALPHA = (1.0 - smoothstep(0.12, 0.98, length(p) + (0.5 - grain) * 0.44)) * tint.a;
	}
}
