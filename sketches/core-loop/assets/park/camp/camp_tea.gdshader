shader_type spatial;

// Tea in a cup: rings run over it when something shakes the table.
uniform vec3 tea : source_color = vec3(0.16, 0.055, 0.018);
uniform float shaken = 0.0;
uniform float since = 0.0;

varying vec3 at;

void vertex() {
	at = VERTEX;
}

void fragment() {
	float out_m = length(at.xz);
	vec2 way = at.xz / max(out_m, 1e-4);
	// Rings from the wall inward and back out, about nine millimetres from crest to crest.
	float slope = sin(out_m * 700.0 + since * 58.0) + 0.7 * sin(out_m * 520.0 - since * 47.0 + 1.3);
	vec3 normal = normalize(vec3(-way.x * slope * 0.26 * shaken, 1.0, -way.y * slope * 0.26 * shaken));
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(normal, 0.0)).xyz);
	ALBEDO = tea * mix(1.0, 0.55, smoothstep(0.030, 0.044, out_m));
	ROUGHNESS = 0.06;
	SPECULAR = 0.6;
}
