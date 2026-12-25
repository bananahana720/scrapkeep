shader_type spatial;
render_mode cull_disabled, diffuse_burley, shadows_disabled;

// A flat armoured cable with lamps set in it. UV.x is the way from the engine in metres, UV.y goes across it from 0 to 1.
// UV2.x is 1 on the loose strands of the torn end, which show only once it is torn.
uniform vec3 jacket : source_color;
uniform vec3 lamp : source_color;
uniform float glow = 1.5;
uniform float run_mps = 14.0;
// Everything nearer to the engine than this has no power, and the cable is torn off at `torn_m`.
uniform float dark_m = -1.0;
uniform float torn_m = 0.0;

const float SPACING = 2.5;
const float PULSE = 20.0;
const float SURGE = 7.0;
// The drawn skin of a canal stands a few centimetres over the ground at its creases and would cover so flat a cable. Moved this far
// toward the eye, the cable stays where it is in the picture and wins against the skin.
const float PULL_M = 0.3;

void vertex() {
	vec3 to_eye = CAMERA_POSITION_WORLD - (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float far = length(to_eye);
	VERTEX += to_eye / max(far, 0.01) * min(PULL_M, far * 0.1);
}

void fragment() {
	bool torn = dark_m >= 0.0;
	if (UV2.x > 0.5 ? !torn : (torn && UV.x < torn_m)) { discard; }
	float at = floor(UV.x / SPACING) * SPACING + SPACING * 0.5;
	float along = abs(UV.x - at);
	float across = abs(UV.y - 0.5);
	float soft = max(fwidth(UV.x), 0.02);
	float glass = (1.0 - smoothstep(0.42 - soft, 0.42 + soft, along)) * (1.0 - smoothstep(0.17, 0.23, across)) * step(UV2.x, 0.5);
	float ribs = 0.88 + 0.12 * sin(UV.x * 52.0) * (1.0 - smoothstep(0.03, 0.12, fwidth(UV.x)));
	float live = torn ? step(dark_m, at) : 1.0;
	float pulse = pow(0.5 + 0.5 * cos((at - TIME * run_mps) / PULSE * TAU), 6.0) * step(0.01, run_mps);
	// The last of the power runs ahead of the dark, and there the whole cable glows.
	float ahead = UV.x - dark_m;
	float surge = torn ? step(0.0, ahead) * (1.0 - smoothstep(0.0, SURGE, ahead)) * step(UV2.x, 0.5) : 0.0;
	ALBEDO = mix(jacket * ribs, vec3(dot(lamp, vec3(0.3, 0.6, 0.1)) * 0.07), glass);
	EMISSION = lamp * glow * (glass * live * (0.45 + 0.75 * pulse) + 2.2 * surge);
	ROUGHNESS = mix(0.85, 0.35, glass);
	SPECULAR = 0.3;
}
