shader_type spatial;
render_mode cull_disabled, shadows_disabled;

// One plate: it lies as a line of low teeth until its row is called, then stands up and runs by plain sums from the clock.
// INSTANCE_CUSTOM: the second it stands up, the second it goes down, metres of climb a second, radians of turn a second.
// COLOR: metres a second along x and z and of growth, or for what turns: where its post lies from here.
uniform float clock = 0.0;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 edge : source_color = vec3(0.1);
uniform float glow = 0.0;
uniform float teeth = 0.5;

varying float upright;

void vertex() {
	float since = max(0.0, clock - INSTANCE_CUSTOM.x);
	float rise = clamp((clock - INSTANCE_CUSTOM.x) / 0.10 + 1.0, 0.0, 1.0);
	float sink = clamp((clock - INSTANCE_CUSTOM.y) / 0.3, 0.0, 1.0);
	vec3 at = MODEL_MATRIX[3].xyz;
	mat3 turned = mat3(MODEL_MATRIX);
	vec3 local = VERTEX;
	float tall = length(turned[1]);
	// The two tall plates beside the way through stand from the start of the call. They are how it is found.
	local.y *= tall > 3.0 ? 1.0 : mix(teeth / tall, 1.0, rise);
	local.y -= sink * 1.2 * step(0.0, local.y);
	if (INSTANCE_CUSTOM.w != 0.0) {
		float a = INSTANCE_CUSTOM.w * since;
		mat3 by = mat3(vec3(cos(a), 0.0, sin(a)), vec3(0.0, 1.0, 0.0), vec3(-sin(a), 0.0, cos(a)));
		vec3 post = vec3(COLOR.r, 0.0, COLOR.g);
		at += post - by * post;
		turned = by * turned;
	} else {
		at += vec3(COLOR.r, INSTANCE_CUSTOM.z, COLOR.g) * since;
		local.x += sign(local.x) * COLOR.b * since / max(length(turned[0]), 0.01) * abs(local.x);
	}
	upright = UV.y;
	vec3 world = at + turned * local;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
}

void fragment() {
	vec3 paint = mix(edge, tint, smoothstep(0.30, 0.34, UV2.x));
	// Less of the sun and more of its own light: a low warm sun turns this red into the orange of the ball.
	ALBEDO = paint * 0.45;
	EMISSION = paint * glow;
	ROUGHNESS = 0.8;
}
