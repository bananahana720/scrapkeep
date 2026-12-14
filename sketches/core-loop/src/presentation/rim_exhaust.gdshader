shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix;
#include "res://assets/shaders/env_weathering.gdshaderinc"

uniform float stroke;
uniform float near_alpha;
uniform vec4 tint : source_color = vec4(.925, .902, .847, 1.0);

void vertex() {
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(side * length(MODEL_MATRIX[0].xyz), 0.0),
		MODEL_MATRIX[1],
		vec4(cross(side, vec3(0.0, 1.0, 0.0)), 0.0),
		MODEL_MATRIX[3]);
}

void fragment() {
	// A stroke expels steam at bottom dead centre. Older steam expands, blows
	// across the shaft and breaks up rather than rising in equally spaced rings.
	float age = 1.0 - UV.y;
	float phase = stroke - 6.7 * age;
	float pulse = pow(.5 - .5 * sin(phase), 3.0);
	float lean = age * (.37 + .24 * sin(phase * 1.8 + age * 3.0));
	float x = 2.0 * UV.x - 1.0 - lean;
	vec2 flow = vec2(x * 2.75, age * 9.0 - stroke * 1.28);
	float swirl = env_noise2(flow + vec2(age * 2.0, .5));
	float mist = env_noise2(flow * 2.4 + vec2(swirl, stroke * .23));
	float grain = .65 * swirl + .35 * mist;
	float spread = .061 + sqrt(age) * (.39 + .44 * pulse);
	float edge = abs(x + (swirl - .5) * age * .62) / spread + (.5 - grain) * 1.47;
	float smoke = (1.0 - smoothstep(.03, 1.1, edge)) * (.28 + .56 * pulse + .34 * mist);
	float dissolve = smoothstep(.0, .045, age) * (1.0 - smoothstep(.1, .97, age + .36 * (.5 - grain)));
	ALBEDO = tint.rgb * (.44 + grain * .63) + vec3(.04, .14, .29) * (1.0 - age);
	ALPHA = smoke * dissolve * near_alpha * (1.0 - smoothstep(.78, 1.0, abs(UV.x * 2.0 - 1.0)));
}
