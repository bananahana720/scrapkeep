shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform sampler2D billows : filter_linear_mipmap, repeat_disable;
uniform vec3 sunlight : source_color;
uniform vec3 shadow : source_color;
uniform float wind_seconds;

varying float opacity;

void vertex() {
	// Fade each bank on approach so the ball never flies through a flat card.
	vec3 center = MODEL_MATRIX[3].xyz;
	float width = length(MODEL_MATRIX[0].xyz);
	float height = length(MODEL_MATRIX[1].xyz);
	float speed = mix(0.105, 0.042, smoothstep(20.0, 70.0, height));
	float phase = INSTANCE_CUSTOM.z + wind_seconds * speed;
	center.x += sin(phase) * 38.0;
	center.z += sin(phase) * 12.0;
	vec3 eye = CAMERA_POSITION_WORLD - center;
	float fade = max(150.0, 0.48 * width);
	opacity = INSTANCE_CUSTOM.y * smoothstep(fade, fade * 1.85, length(eye));
	vec3 right = INV_VIEW_MATRIX[0].xyz * width;
	vec3 up = INV_VIEW_MATRIX[1].xyz * height;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(right, 0.0), vec4(up, 0.0),
		vec4(INV_VIEW_MATRIX[2].xyz, 0.0), vec4(center, 1.0));
	UV.y = (UV.y + INSTANCE_CUSTOM.x) * 0.25;
}

void fragment() {
	vec4 cloud = texture(billows, UV);
	ALBEDO = mix(shadow * 0.9, sunlight * 1.62, smoothstep(0.32, 0.96, cloud.r));
	ALPHA = opacity * cloud.a;
}
