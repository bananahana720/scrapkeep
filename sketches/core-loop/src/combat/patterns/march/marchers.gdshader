shader_type spatial;
render_mode cull_disabled;

// A machine in step. Its place on this beat is its transform, the way to the next one stands in INSTANCE_CUSTOM: metres
// east, up and south, then the turn. So the crowd is written once a beat, and between beats one number moves it.
uniform float beat_share = 0.0;
uniform float blade_up = 0.0;
uniform bool is_blade = false;
uniform vec3 paint : source_color = vec3(0.55, 0.56, 0.58);
uniform vec3 back_paint : source_color = vec3(0.86, 0.82, 0.7);
const float MOVE_FROM = 0.62;
const float HOP_M = 0.35;
const vec3 HINGE = vec3(0.0, 0.55, 0.5);
varying float part_front;
varying float meets_edge;

void vertex() {
	float go = clamp((beat_share - MOVE_FROM) / (1.0 - MOVE_FROM), 0.0, 1.0);
	float eased = go * go * (3.0 - 2.0 * go);
	part_front = VERTEX.z;
	if (is_blade) {
		float lift = blade_up * 1.35;
		vec3 off = VERTEX - HINGE;
		VERTEX = HINGE + vec3(off.x, off.y * cos(lift) + off.z * sin(lift), off.z * cos(lift) - off.y * sin(lift));
		NORMAL = vec3(NORMAL.x, NORMAL.y * cos(lift) + NORMAL.z * sin(lift), NORMAL.z * cos(lift) - NORMAL.y * sin(lift));
	}
	// They crouch before the step, stretch in it, and come down flat on the beat.
	float crouch = smoothstep(MOVE_FROM - 0.2, MOVE_FROM, beat_share) * (1.0 - go) + (1.0 - smoothstep(0.0, 0.18, beat_share)) * 0.9;
	// On the spot they stamp, in a figure that holds its pose as well.
	float walks = 1.0;
	VERTEX.y *= 1.0 - 0.22 * crouch * walks;
	float turn = INSTANCE_CUSTOM.w * eased;
	mat2 about = mat2(vec2(cos(turn), -sin(turn)), vec2(sin(turn), cos(turn)));
	VERTEX.xz = about * VERTEX.xz;
	NORMAL.xz = about * NORMAL.xz;
	// They lean into the step and rock back as it ends.
	float lean = sin(go * PI) * 0.22 * walks;
	vec2 heads = normalize(INSTANCE_CUSTOM.xz + vec2(0.0, 1e-5));
	vec3 way = INSTANCE_CUSTOM.xyz * eased + vec3(0.0, sin(go * PI) * HOP_M * walks, 0.0);
	way.xz += heads * VERTEX.y * lean;
	VERTEX += transpose(mat3(MODEL_MATRIX)) * way;
	// Red is only seen by who would run into the edge: from behind the blade is as pale as the back.
	vec3 front = MODEL_MATRIX[0].xyz * sin(turn) + MODEL_MATRIX[2].xyz * cos(turn);
	meets_edge = dot(front, normalize(CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz));
}

void fragment() {
	if (is_blade) {
		// danger: the blade cuts the ball that meets it. Raised it is bare iron.
		vec3 hot = vec3(0.95, 0.05, 0.03);
		float red = (1.0 - blade_up) * smoothstep(0.05, 0.25, meets_edge);
		ALBEDO = mix(mix(back_paint, vec3(0.35), blade_up), hot, red);
		EMISSION = hot * 0.9 * red;
	} else {
		ALBEDO = part_front > 0.0 ? paint : back_paint;
	}
	ROUGHNESS = 0.7;
}
