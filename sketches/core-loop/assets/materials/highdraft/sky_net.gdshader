shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

// A rope net over open sky. Fine cord close by, the heavy carrying ropes all the way out.
uniform vec4 cord : source_color = vec4(0.86, 0.80, 0.68, 1.0);
uniform vec4 carrier : source_color = vec4(0.74, 0.52, 0.32, 1.0);
uniform vec4 flash : source_color = vec4(1.0, 0.93, 0.74, 1.0);
uniform float cord_step = 4.0;
uniform float cord_width = 0.16;
uniform float carrier_step = 32.0;
uniform float carrier_width = 0.45;
// World X/Z, how far the net is pushed down there, and how wide the dent is.
uniform vec4 dent = vec4(0.0, 0.0, 0.0, 46.0);

varying vec3 at;
varying float pull;

float rope(vec2 p, float step_m, float width) {
	vec2 cell = abs(fract(p / step_m + 0.5) - 0.5) * step_m;
	vec2 blur = max(fwidth(p), vec2(0.001));
	// A rope thinner than a pixel keeps its share of the pixel, so it fades and never sparkles.
	vec2 seen = smoothstep(vec2(width * 0.5) + blur * 0.5, vec2(width * 0.5) - blur * 0.5, cell) ;
	vec2 share = min(vec2(1.0), width / blur);
	seen = mix(vec2(width / step_m), seen, smoothstep(vec2(step_m * 0.9), vec2(step_m * 0.25), blur)) * mix(vec2(1.0), share, step(vec2(width), blur));
	return max(seen.x, seen.y);
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float reach = clamp(1.0 - length(at.xz - dent.xy) / dent.w, 0.0, 1.0);
	pull = reach * reach * step(0.05, abs(dent.z));
	VERTEX.y -= dent.z * reach * reach;
	at.y -= dent.z * reach * reach;
}

void fragment() {
	// Turned a little, so the ropes do not run dead straight along the way you roll.
	vec2 p = mat2(vec2(0.924, 0.383), vec2(-0.383, 0.924)) * at.xz;
	float fine = rope(p, cord_step, cord_width);
	float heavy = rope(p, carrier_step, carrier_width);
	ALBEDO = mix(mix(cord.rgb, carrier.rgb, heavy), flash.rgb, pull * 0.45);
	ROUGHNESS = 0.92;
	SPECULAR = 0.1;
	ALPHA = clamp(max(fine * 0.92, heavy), 0.0, 1.0);
}
