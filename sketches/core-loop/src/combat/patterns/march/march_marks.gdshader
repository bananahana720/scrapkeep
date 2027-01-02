shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

// The ground a blade sweeps on its next step, shown one beat ahead.
uniform float beat_share = 0.0;
// danger: the blade that comes down here. PatternSystem.tint says the colour for every trial.
uniform vec3 hot : source_color = vec3(0.9, 0.04, 0.02);
varying float meets_edge;

void vertex() {
	meets_edge = dot(normalize(MODEL_MATRIX[2].xyz), normalize(CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz));
}

void fragment() {
	float teeth = abs(fract(UV.x * 3.0) - 0.5) * 0.16;
	float edge = min(min(UV.x, 1.0 - UV.x) * 1.5, UV.y);
	bool front = UV.y > 0.84 - teeth;
	bool full = UV.y < beat_share;
	// danger: the blade comes down here on the next beat
	ALBEDO = hot;
	ALPHA = (front || edge < 0.05 ? 0.9 : (full ? 0.45 : 0.14)) * step(UV.y, 1.0 - teeth) * smoothstep(0.05, 0.25, meets_edge);
}
