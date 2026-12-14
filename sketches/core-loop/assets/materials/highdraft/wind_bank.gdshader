shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D billows : filter_linear_mipmap, repeat_enable;
uniform vec3 sunlight : source_color;
uniform vec3 shadow : source_color;
uniform float wind_seconds;
// A point on the underside of the landings and their downhill grade.
uniform vec4 flight_line;
// Start, length and offset of the run's banked turn.
uniform vec3 bend;

varying float opacity;
varying vec3 clearance;
varying flat float bank;

// Upper envelope of all four 128-pixel banks, sampled at the eight
// subdivisions of the mesh. Clip the empty corners before rasterization.
const float RIDGE[9] = float[9](42.0, 21.0, 9.0, 3.0, 2.0, 2.0, 5.0, 5.0, 30.0);

void vertex() {
	// Fade each bank on approach so the ball never flies through a flat card.
	vec3 center = MODEL_MATRIX[3].xyz;
	float width = length(MODEL_MATRIX[0].xyz);
	float height = length(MODEL_MATRIX[1].xyz);
	float speed = mix(0.105, 0.042, smoothstep(20.0, 70.0, height));
	float phase = INSTANCE_CUSTOM.z + wind_seconds * speed;
	bank = INSTANCE_CUSTOM.w;
	float gust = fract(INSTANCE_CUSTOM.z / TAU + wind_seconds * 0.22);
	if (bank > 1.5) {
		// Loose shreds peel off the shoulders and flow against the descent.
		center += vec3(-8.0, 1.3, -22.0) * (gust - 0.5);
	} else {
		center.xz += sin(phase) * (bank > 0.5 ? vec2(4.0, 1.3) : vec2(38.0, 12.0));
	}
	vec3 eye = CAMERA_POSITION_WORLD - center;
	float fade = max(150.0, 0.48 * width);
	opacity = INSTANCE_CUSTOM.y * smoothstep(fade, fade * 1.85, length(eye));
	vec3 right = INV_VIEW_MATRIX[0].xyz * width;
	vec3 up = INV_VIEW_MATRIX[1].xyz * height;
	if (bank > 1.5) {
		right = vec3(-0.76, 0.055, 0.65) * width;
	}
	clearance = vec3(10.0);
	if (bank > -0.5) {
		float base = bank > 0.5 ? min(0.86, 0.5 + 6.6 / height) : 0.86;
		UV.y = mix(RIDGE[int(round(UV.x * 8.0))] / 128.0, base, UV.y);
		VERTEX.y = 0.5 - UV.y;
	}
	if (bank > 0.5) {
		// Leave a trough between the billows. Sample at the actual vertex so that
		// even a broad bank facing an oblique camera stays below the landing.
		vec3 p = center + right * VERTEX.x + up * VERTEX.y;
		float roof = flight_line.y + (p.z - flight_line.z) * flight_line.w;
		float t = clamp((p.z - bend.x) / max(bend.y, 1.0), 0.0, 1.0);
		float arc = sin(PI * t);
		float path = flight_line.x + arc * arc * bend.z;
		clearance = vec3(p.x - path, roof - p.y, VERTEX.y * height + 6.6);
		opacity = INSTANCE_CUSTOM.y * smoothstep(1.2, 8.5, eye.y) * smoothstep(7.0, 14.0, length(eye));
		if (bank > 1.5) {
			clearance.y = -1.0;
			opacity = INSTANCE_CUSTOM.y * smoothstep(6.0, 12.0, length(eye)) * (1.0 - smoothstep(48.0, 118.0, length(eye)));
			opacity *= 4.0 * gust * (1.0 - gust);
		}
	}
	if (bank < -0.5) {
		// The veil follows the run. Fade out above the recovery path.
		vec3 slope = MODEL_MATRIX[1].xyz;
		float at_eye = (CAMERA_POSITION_WORLD.z - MODEL_MATRIX[3].z) / slope.z;
		float below = CAMERA_POSITION_WORLD.y - (MODEL_MATRIX[3].y + at_eye * slope.y);
		opacity = INSTANCE_CUSTOM.y * smoothstep(0.5, 6.0, below);
	} else {
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(right, 0.0), vec4(up, 0.0),
			vec4(INV_VIEW_MATRIX[2].xyz, 0.0), vec4(center, 1.0));
		UV.y = (UV.y + INSTANCE_CUSTOM.x) * 0.25;
	}
	if (opacity < 0.001) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	if (bank < -0.5) {
		vec2 at = UV * vec2(1.5, 2.9) + vec2(wind_seconds * 0.009, 0.0);
		float mist = texture(billows, at).b;
		float detail = texture(billows, at.yx * 2.5 - vec2(0.0, wind_seconds * 0.007)).b;
		vec2 edge = smoothstep(vec2(0.0), vec2(0.12), min(UV, 1.0 - UV));
		ALBEDO = mix(shadow * 0.72, sunlight * 1.4, smoothstep(0.27, 0.91, mix(mist, detail, 0.28)));
		ALPHA = opacity * edge.x * edge.y;
	} else {
		vec4 cloud = texture(billows, UV);
		float room = min(clearance.z, max(abs(clearance.x) - 8.0, clearance.y));
		ALBEDO = mix(shadow * 0.9, sunlight * 1.62, smoothstep(0.32, 0.96, cloud.r));
		ALPHA = opacity * cloud.g * smoothstep(0.0, 4.6, room);
	}
	// Dissolve the near billows into the cliff faces and the landing rim.
	// Only the low mist and near banks need a depth lookup.
	if (abs(bank) > 0.5) {
		float z = texture(scene_depth, SCREEN_UV).r;
		vec4 surface = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
		float gap = VERTEX.z - surface.z / max(0.00001, surface.w);
		ALPHA *= smoothstep(0.0, 5.5, gap);
	}
}
