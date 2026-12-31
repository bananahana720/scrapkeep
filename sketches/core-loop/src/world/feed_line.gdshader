shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// A round armoured cable with small lamp windows, and the iron clamps that hold it. UV.x is the way from the engine in metres,
// UV.y goes round it from 0 to 1, with 0.5 on the side that faces away from what it lies on. UV2.x says what a face is:
// 0 cable, 1 strand of the torn end, 2 clamp, 3 clamp that comes loose, 4 the same clamp hanging loose, 5 spark.
// COLOR.r is 1 on the ground and 0 on a wall. CUSTOM0.xyz is how far the point drops once the dark has passed CUSTOM0.w metres.
uniform vec3 jacket : source_color;
uniform vec3 iron : source_color;
uniform vec3 lamp : source_color;
uniform float glow = 1.0;
uniform float run_mps = 14.0;
// Everything nearer to the engine than this has no power, and the cable is torn off at `torn_m`.
uniform float dark_m = -1.0;
uniform float torn_m = 0.0;
// From 0 to 1 while the last sparks fly at the far end.
uniform float spark = 0.0;

varying flat float kind;

const float SPACING = 2.5;
const float PULSE = 20.0;
const float SURGE = 7.0;
const float DROP_OVER = 20.0;
// The drawn skin of a canal stands a few centimetres over the ground at its creases and would cover so flat a cable. Moved this far
// toward the eye, the cable stays where it is in the picture and wins against the skin.
const float PULL_M = 0.3;

void vertex() {
	kind = UV2.x;
	if (kind > 4.5) {
		// A spark flies off along its own way and falls.
		VERTEX += CUSTOM0.xyz * spark + vec3(0.0, -3.0, 0.0) * spark * spark;
	} else {
		VERTEX += CUSTOM0.xyz * smoothstep(0.0, DROP_OVER, dark_m - CUSTOM0.w);
	}
	vec3 to_eye = CAMERA_POSITION_WORLD - (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float far = length(to_eye);
	VERTEX += to_eye / max(far, 0.01) * min(PULL_M, far * 0.1) * COLOR.r;
}

void fragment() {
	bool torn = dark_m >= 0.0;
	bool passed = dark_m > UV.x;
	if (kind > 4.5) {
		if (spark <= 0.0 || spark >= 1.0) { discard; }
		ALBEDO = vec3(0.0);
		EMISSION = mix(vec3(1.0), lamp, 0.4) * 2.0 * (1.0 - spark);
	} else if (kind > 1.5) {
		if ((kind > 2.5 && kind < 3.5 && passed) || (kind > 3.5 && !passed) || (torn && UV.x < torn_m)) { discard; }
		ALBEDO = iron;
		ROUGHNESS = 0.6;
		METALLIC = 0.5;
	} else {
		if (kind > 0.5 ? !torn : (torn && UV.x < torn_m)) { discard; }
		float cable = step(kind, 0.5);
		float at = floor(UV.x / SPACING) * SPACING + SPACING * 0.5;
		float round_to = abs(UV.y - 0.5);
		vec2 off = vec2((UV.x - at) / 0.17, round_to / 0.1);
		float edge = length(off);
		float soft = max(fwidth(edge), 0.04);
		float glass = (1.0 - smoothstep(1.0 - soft, 1.0 + soft, edge)) * cable;
		float rim = (1.0 - smoothstep(1.4 - soft, 1.4 + soft, edge)) * cable - glass;
		// The armour is wound round the cable. Light inside shows in the seams of the winding.
		float wound = fract(UV.x * 5.0 + UV.y);
		float fine = 1.0 - smoothstep(0.15, 0.5, fwidth(UV.x * 5.0));
		float seam = mix(0.2, smoothstep(0.30, 0.42, abs(wound - 0.5)), fine);
		float live = torn ? step(dark_m, at) : 1.0;
		float pulse = pow(0.5 + 0.5 * cos((UV.x - TIME * run_mps) / PULSE * TAU), 8.0) * step(0.01, run_mps);
		// The last of the power runs ahead of the dark.
		float ahead = UV.x - dark_m;
		float surge = torn ? step(0.0, ahead) * (1.0 - smoothstep(0.0, SURGE, ahead)) * cable : 0.0;
		ALBEDO = mix(mix(jacket * mix(1.15, 0.45, seam), iron, rim), vec3(dot(lamp, vec3(0.3, 0.6, 0.1)) * 0.05), glass);
		EMISSION = lamp * glow * (glass * live * (0.55 + 0.6 * pulse) + seam * cable * live * pulse * 0.5 + (seam + glass) * surge * 1.6);
		// Dead, the cable has lost its shine.
		ROUGHNESS = mix(mix(0.42, 0.75, (torn && passed) ? 1.0 : 0.0) + seam * 0.2, 0.2, glass);
		SPECULAR = 0.55;
	}
}
