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
varying flat vec3 leaf_color;

// Upper envelope of all four 128-pixel banks, sampled at the eight
// subdivisions of the mesh. Clip the empty corners before rasterization.
const float RIDGE[9] = float[9](42.0, 21.0, 9.0, 3.0, 2.0, 2.0, 5.0, 5.0, 30.0);

// Fold the mist up the flanks of the recovery channel. Keep the centre deep
// so the islands still break the cloud line far above the lower run.
float shoulder(vec3 bed) {
	float ceiling = flight_line.y + (bed.z - flight_line.z) * flight_line.w;
	return max(0.0, ceiling - bed.y) * 1.62 * smoothstep(6.0, 47.0, abs(bed.x - flight_line.x));
}

void vertex() {
	// Fade each bank on approach so the ball never flies through a flat card.
	vec3 center = MODEL_MATRIX[3].xyz;
	float width = length(MODEL_MATRIX[0].xyz);
	float height = length(MODEL_MATRIX[1].xyz);
	float speed = mix(0.105, 0.042, smoothstep(20.0, 70.0, height));
	float phase = INSTANCE_CUSTOM.z + wind_seconds * speed;
	bank = INSTANCE_CUSTOM.w;
	float gust = fract(INSTANCE_CUSTOM.z / TAU + wind_seconds * 0.27);
	if (bank > 1.5) {
		// The crosswind keeps moving even when the rider is still.
		center += vec3(-51.0, 1.3, -6.0) * (gust - 0.5);
		center.y += 0.54 * sin(gust * TAU + phase);
	} else {
		center.xz += sin(phase) * (bank > 0.5 ? vec2(4.0, 1.3) : vec2(38.0, 12.0));
	}
	vec3 eye = CAMERA_POSITION_WORLD - center;
	float fade = max(150.0, 0.48 * width);
	opacity = INSTANCE_CUSTOM.y * smoothstep(fade, fade * 1.85, length(eye));
	vec3 right = INV_VIEW_MATRIX[0].xyz * width;
	vec3 up = INV_VIEW_MATRIX[1].xyz * height;
	clearance = vec3(10.0);
	if (bank > 2.5) {
		// A curled blade turns edge-on and catches the light on its underside.
		float roll = wind_seconds * 5.2 + phase * 7.0;
		float tilt = sin(roll) * 0.83;
		vec3 across = INV_VIEW_MATRIX[0].xyz;
		vec3 vertical = INV_VIEW_MATRIX[1].xyz;
		right = width * (cos(tilt) * across + sin(tilt) * vertical);
		up = height * (cos(tilt) * vertical - sin(tilt) * across);
		float x = 2.0 * VERTEX.x;
		VERTEX.y = VERTEX.y * (1.0 - x * x) * cos(roll * 1.3) + 0.38 * x * x;
		leaf_color = mix(vec3(0.17, 0.39, 0.043), vec3(1.48, 0.72, 0.093), step(1.5, INSTANCE_CUSTOM.x));
		leaf_color *= 0.95 + 0.38 * sin(roll * 1.3);
	} else if (bank > 1.5) {
		// Sweep a pair of tapered streamers along the same arc as the leaves.
		right = vec3(-0.992, 0.025, -0.121) * width * 1.36;
		VERTEX.y += 0.26 * sin(UV.x * 6.0 + phase + gust * TAU);
	} else if (bank > -0.5) {
		float base = bank > 0.9 ? min(0.86, 0.5 + 6.6 / height) : 0.86;
		UV.y = mix(RIDGE[int(round(UV.x * 8.0))] / 128.0, base, UV.y);
		VERTEX.y = 0.5 - UV.y;
	}
	if (bank > 1.5) {
		opacity = INSTANCE_CUSTOM.y * smoothstep(5.0, 10.0, length(eye)) * (1.0 - smoothstep(44.0, 84.0, length(eye)));
		opacity *= smoothstep(0.0, 0.24, min(gust, 1.0 - gust));
	} else if (bank > 0.5 && bank < 0.9) {
		// Collars around the higher shelves read from above and below. Thin
		// them before the observer reaches the rock or passes into the bank.
		float approach = max(14.0, width * 0.52);
		opacity = INSTANCE_CUSTOM.y * smoothstep(approach, approach * 1.65, length(eye));
		opacity *= 1.0 - smoothstep(255.0, 470.0, length(eye));
	} else if (bank > 0.9) {
		// Leave a trough between the billows. Sample at the actual vertex so that
		// even a broad bank facing an oblique camera stays below the landing.
		vec3 p = center + right * VERTEX.x + up * VERTEX.y;
		float roof = flight_line.y + (p.z - flight_line.z) * flight_line.w;
		float t = clamp((p.z - bend.x) / max(bend.y, 1.0), 0.0, 1.0);
		float arc = sin(PI * t);
		float path = flight_line.x + arc * arc * bend.z;
		clearance = vec3(p.x - path, roof - p.y, VERTEX.y * height + 6.6);
		opacity = INSTANCE_CUSTOM.y * smoothstep(1.2, 8.5, eye.y) * smoothstep(7.0, 14.0, length(eye));
		opacity *= 1.0 - smoothstep(230.0, 390.0, length(eye));
	}
	if (bank < -0.5) {
		// The local normal of this strip points down. Dissolve the whole veil
		// before a rider on either side can pass through it.
		VERTEX.z -= shoulder((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz);
		vec3 slope = MODEL_MATRIX[1].xyz;
		float at_eye = (CAMERA_POSITION_WORLD.z - MODEL_MATRIX[3].z) / slope.z;
		vec3 bed = vec3(CAMERA_POSITION_WORLD.x, MODEL_MATRIX[3].y + at_eye * slope.y, CAMERA_POSITION_WORLD.z);
		float below = CAMERA_POSITION_WORLD.y - bed.y - shoulder(bed);
		opacity = INSTANCE_CUSTOM.y * smoothstep(0.5, 6.0, below);
	} else {
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(right, 0.0), vec4(up, 0.0),
			vec4(INV_VIEW_MATRIX[2].xyz, 0.0), vec4(center, 1.0));
		if (bank < 1.5) {
			UV.y = (UV.y + INSTANCE_CUSTOM.x) * 0.25;
		}
	}
	if (opacity < 0.001) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	if (bank > 2.5) {
		ALBEDO = leaf_color * mix(0.62, 1.17, smoothstep(0.47, 0.53, UV.y));
		ALPHA = opacity;
	} else if (bank > 1.5) {
		float taper = smoothstep(0.0, 0.52, UV.x) * (1.0 - smoothstep(0.78, 1.0, UV.x));
		float aa = max(fwidth(UV.y), 0.012);
		float spine = abs(UV.y - 0.46);
		float curl = abs(UV.y - 0.46 - 0.25 * (1.0 - UV.x));
		float strand = 1.0 - smoothstep(0.025 * taper, 0.075 * taper + aa, spine);
		float flyaway = 1.0 - smoothstep(0.014 * taper, 0.048 * taper + aa, curl);
		ALBEDO = mix(vec3(0.76, 0.92, 0.99), sunlight * 1.24, strand * 0.72);
		ALPHA = opacity * taper * (max(0.42 * strand, 0.24 * flyaway) + 0.12 * (1.0 - smoothstep(0.0, 0.34, spine)));
		// Fade the near end even when the centre of a long ribbon is distant.
		ALPHA *= smoothstep(9.0, 18.0, -VERTEX.z);
	} else if (bank < -0.5) {
		vec2 at = UV * vec2(1.5, 2.9) + vec2(wind_seconds * 0.009, 0.0);
		float mist = texture(billows, at).b;
		float detail = texture(billows, at.yx * 2.5 - vec2(0.0, wind_seconds * 0.007)).b;
		vec2 edge = smoothstep(vec2(0.0), vec2(0.14), min(UV, 1.0 - UV));
		float deck = smoothstep(0.24, 0.88, mix(mist, detail, 0.32));
		vec3 valley_teal = mix(shadow, vec3(0.54, 0.78, 0.83), 0.56);
		ALBEDO = mix(valley_teal, sunlight * 1.04, deck);
		ALPHA = opacity * edge.x * edge.y * mix(0.84, 1.0, deck);
	} else {
		vec4 cloud = texture(billows, UV);
		float room = min(clearance.z, max(abs(clearance.x) - 8.0, clearance.y));
		ALBEDO = mix(shadow * vec3(0.76, 0.88, 1.00), sunlight * 1.48, smoothstep(0.18, 0.86, cloud.r));
		ALPHA = opacity * cloud.g * smoothstep(0.0, 4.6, room);
	}
	// Dissolve the near billows into the cliff faces and the landing rim.
	// Only the low mist and near banks need a depth lookup.
	if (abs(bank) > 0.5 && bank < 2.5) {
		float z = texture(scene_depth, SCREEN_UV).r;
		vec4 surface = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
		float gap = VERTEX.z - surface.z / max(0.00001, surface.w);
		ALPHA *= smoothstep(0.0, 5.5, gap);
	}
}
