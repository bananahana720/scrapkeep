shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// Teeth of a ring round an open core, always seen flat on. They stand up one after the other, the first with the first hit, and close to one whole ring.
uniform vec4 mine : source_color;
uniform vec4 edge : source_color;
uniform float stored;
uniform float toward = 4.0;
const float TEETH = 10.0;
const float OUTER = 0.94;
const float INNER = 0.74;

void vertex() {
	vec4 middle = MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
	float size = length(MODEL_MATRIX[0].xyz);
	middle.xy += VERTEX.xy * size;
	// He is a round body: his own front would cover the ring drawn through his middle.
	middle.xyz *= max(0.2, 1.0 - toward / max(length(middle.xyz), 0.01));
	POSITION = PROJECTION_MATRIX * middle;
}

void fragment() {
	vec2 at = UV * 2.0 - 1.0;
	float r = length(at);
	float turn = fract(atan(at.x, -at.y) / TAU + 1.0) * TEETH;
	bool whole = stored > 0.999;
	bool stands = whole || floor(turn) < ceil(stored * TEETH - 0.001);
	// The gap between two teeth in the measure of the ring, so that it is as wide outside as inside.
	float side = whole ? 1.0 : (0.5 - abs(fract(turn) - 0.5)) * TAU * r / TEETH - 0.03;
	float inside = min(min(OUTER - r, r - (whole ? INNER - 0.06 : INNER)), side);
	if (!stands || inside < 0.0) {
		discard;
	}
	ALBEDO = mix(edge.rgb, mine.rgb, step(0.028, inside));
	ALPHA = 0.95;
}
