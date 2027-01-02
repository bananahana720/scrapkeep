shader_type spatial;
render_mode cull_disabled;

// A machine in step. Its place on this beat is its transform, the way to the next one stands in INSTANCE_CUSTOM: metres
// east, up and south, then the turn. So the crowd is written once a beat, and between beats one number moves it.
uniform float beat_share = 0.0;
uniform float blade_up = 0.0;
uniform bool is_blade = false;
// danger: the blade that is down. PatternSystem.tint says the colour for every trial.
uniform vec3 hot : source_color = vec3(0.95, 0.05, 0.03);
uniform vec3 back_paint : source_color = vec3(0.86, 0.82, 0.7);
// Rows of PAINTS in worn_paint.gd.
uniform vec3 paints[8] : source_color;
const float MOVE_FROM = 0.62;
const float HOP_M = 0.3;
const vec3 HINGE = vec3(0.0, 0.6, 0.5);
varying float meets_edge;
varying vec3 skin;
varying float behind;

void vertex() {
	float go = clamp((beat_share - MOVE_FROM) / (1.0 - MOVE_FROM), 0.0, 1.0);
	// Slow off the mark, fastest as it lands: the step ends with a stop.
	float eased = go * (0.5 + 0.5 * go);
	int kind = int(UV2.x * 16.0);
	skin = kind == 0 ? paints[clamp(int(UV2.y * 16.0), 0, 7)] : (kind == 4 || kind == 3 ? vec3(0.08, 0.075, 0.07) : vec3(0.3, 0.29, 0.27));
	behind = is_blade ? 0.0 : smoothstep(0.1, 0.6, -NORMAL.z);
	float high = VERTEX.y;
	if (is_blade) {
		float lift = blade_up * 1.35;
		vec3 off = VERTEX - HINGE;
		VERTEX = HINGE + vec3(off.x, off.y * cos(lift) + off.z * sin(lift), off.z * cos(lift) - off.y * sin(lift));
		NORMAL = vec3(NORMAL.x, NORMAL.y * cos(lift) + NORMAL.z * sin(lift), NORMAL.z * cos(lift) - NORMAL.y * sin(lift));
	}
	// The body gathers before the step and is pressed flat by the landing, and comes up again late.
	float gathers = smoothstep(MOVE_FROM - 0.25, MOVE_FROM, beat_share) * (1.0 - go);
	float lands = exp(-beat_share * 7.0);
	VERTEX.y *= 1.0 - 0.16 * gathers - 0.3 * lands;
	float turn = INSTANCE_CUSTOM.w * eased;
	mat2 about = mat2(vec2(cos(turn), -sin(turn)), vec2(sin(turn), cos(turn)));
	VERTEX.xz = about * VERTEX.xz;
	NORMAL.xz = about * NORMAL.xz;
	// It leans into the step first. The feet stop on the beat, and what is heavy and high nods on and swings back.
	float lean = 0.3 * smoothstep(MOVE_FROM - 0.25, MOVE_FROM + 0.1, beat_share) + 0.3 * lands * cos(beat_share * 16.0);
	vec2 heads = INSTANCE_CUSTOM.xz / max(length(INSTANCE_CUSTOM.xz), 1.0);
	vec3 way = INSTANCE_CUSTOM.xyz * eased + vec3(0.0, sin(go * PI) * HOP_M, 0.0);
	way.xz += heads * high * lean;
	VERTEX += transpose(mat3(MODEL_MATRIX)) * way;
	// Red is only seen by who would run into the edge: from behind the blade is as pale as the back.
	vec3 front = MODEL_MATRIX[0].xyz * sin(turn) + MODEL_MATRIX[2].xyz * cos(turn);
	meets_edge = dot(front, normalize(CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz));
}

void fragment() {
	if (is_blade) {
		// danger: the blade cuts the ball that meets it. Raised it is bare iron.
		float red = (1.0 - blade_up) * smoothstep(0.05, 0.25, meets_edge);
		ALBEDO = mix(mix(back_paint, vec3(0.35), blade_up), hot, red);
		EMISSION = hot * 0.9 * red;
	} else {
		ALBEDO = mix(skin, back_paint, behind * 0.85);
	}
	ROUGHNESS = 0.7;
}
